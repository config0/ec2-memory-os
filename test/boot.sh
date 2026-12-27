#!/bin/sh
# Boots disk.raw in QEMU as the only disk, the way an EC2 instance boots the AMI.
#   1. With no /grub-disk marker: GRUB loads the memory OS. It must reach multi-user.target from
#      RAM and get a DHCP address, and systemd-timesyncd must ask 169.254.169.123 for the time.
#   2. With /grub-disk1 or /grub-disk2 and both /disk1 and /disk2 populated: GRUB loads that disk's
#      stage 1 kernel and initramfs and must pass the right command line, including per-disk options.
# usage: test/boot.sh [dir with disk.raw]     QEMU_MEM=<MB of RAM>, default 2048
set -eu
disk=${1:-out}/disk.raw
work=$(mktemp -d)
trap 'rm -r "$work"' EXIT
log=$work/serial.log
kvm=""
[ -w /dev/kvm ] && kvm="-enable-kvm -cpu host"

boot() {  # boot <disk> <log>: start QEMU with the serial console in <log>. Disk writes are discarded.
  : > "$2"
  # shellcheck disable=SC2086
  qemu-system-x86_64 $kvm -m "${QEMU_MEM:-2048}" -display none -no-reboot -snapshot -serial "file:$2" \
    -drive "file=$1,if=none,id=d0,format=raw" -device nvme,drive=d0,serial=disk0 \
    -netdev user,id=n0 -device virtio-net-pci,netdev=n0 &
  qemu=$!
}

expect() {  # expect <name> <log> <pattern>...: wait until every pattern is in the log
  name=$1 log=$2
  shift 2
  for _ in $(seq 300); do
    found=1
    for p in "$@"; do grep -q -- "$p" "$log" || found=0; done
    [ "$found" = 1 ] && break
    grep -q 'Kernel panic' "$log" && break
    kill -0 "$qemu" 2>/dev/null || break
    sleep 2
  done
  kill "$qemu" 2>/dev/null || true
  wait "$qemu" 2>/dev/null || true
  if [ "$found" != 1 ]; then
    cat "$log"
    echo "FAIL: $name" >&2
    exit 1
  fi
}

# Check the kernel's own command line, since GRUB also prints paths on the console.
common="console=ttyS0 kho=off selinux=0 systemd.journald.forward_to_console=1 systemd.tty.term.console=dumb"
check_cmdline() {
  if ! sed -n 's/^.*Command line: BOOT_IMAGE=//p' "$log" | tr -d '\r' | grep -Fxq "$1"; then
    cat "$log"
    echo "FAIL: expected kernel command line BOOT_IMAGE=$1" >&2
    exit 1
  fi
  echo "PASS: $name"
}

boot "$disk" "$log"
# QEMU cannot reach 169.254.169.123, so timesyncd says it timed out. On EC2 it says it contacted it.
expect "GRUB boots the memory OS with DHCP and a time request" "$log" \
  'Reached target multi-user.target' 'DHCPv4 address' 'systemd-timesyncd.* 169\.254\.169\.123:123'
check_cmdline "/stage0-vmlinuz $common"

# The stage 0 files stand in for both pairs. Populate both directories on each
# copy so that loading the wrong kernel or options cannot pass unnoticed.
for n in 1 2; do
  printf 'set kernel_options="eib.test=disk%sonly"\n' "$n" > "$work/options$n"
done
: > "$work/marker"
for n in 1 2; do
  copy=$work/disk.raw
  cp --sparse=always "$disk" "$copy"
  debugfs -w "$copy?offset=1048576" -f - >/dev/null <<CMDS
write $work/options1 /disk1/options.cfg
write $work/options2 /disk2/options.cfg
ln /stage0-vmlinuz /disk1/stage1-vmlinuz
ln /stage0-initrd.img /disk1/stage1-initrd.img
ln /stage0-vmlinuz /disk2/stage1-vmlinuz
ln /stage0-initrd.img /disk2/stage1-initrd.img
write $work/marker /grub-disk$n
CMDS
  boot "$copy" "$log"
  expect "GRUB boots stage 1 of disk $n" "$log" 'Reached target multi-user.target'
  check_cmdline "/disk$n/stage1-vmlinuz $common rd.systemd.unit=multi-user.target eib.disk=$n eib.test=disk${n}only"
done
