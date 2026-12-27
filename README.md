# ec2-memory-os

The memory OS is a small Ubuntu 26.04 that runs entirely from RAM on a Nitro EC2 instance.
It has the AWS kernel, systemd, systemd-networkd with DHCP, the AWS SSM agent, and systemd-timesyncd, which takes the time from the Amazon Time Sync Service at `169.254.169.123`.

It is built from a Dockerfile, so it exists in three forms:

- an OCI image, `config0/ec2-memory-os` on Docker Hub, public. Add a layer on top of it for more behaviour.
- two boot files, `vmlinuz` and `initrd.img`. `initrd.img` holds the whole root filesystem.
- `disk.raw`, a 2 GB disk image of disk 0 with this OS as stage 0, ready to become an AMI.

The tags `disk` and `<commit>-disk` of `config0/ec2-memory-os` are an image that holds only `vmlinuz`, `initrd.img` and `disk.raw`.

An image built on top of it makes its own boot files with `config0/ec2-memory-os:pack`:

```
FROM docker.io/config0/ec2-memory-os AS os
RUN ...

FROM docker.io/config0/ec2-memory-os:pack AS packed
RUN --mount=type=bind,from=os,target=/os pack /os /out
```

## What it leaves out

At every boot GRUB reads all of `initrd.img` through the BIOS, and the kernel unpacks it into RAM. So `slim.sh` takes out what
a memory OS on EC2 never uses: the drivers for graphics, video capture, wireless, USB, input devices, sensors and flash chips,
those for the network cards and SCSI adapters of other vendors, the archive of the kernel headers, CPU microcode, which the
host loads, and the hardware names of udev. `initrd.img` is then about 130 MB and not 226 MB.

Every package stays, so `apt` works as usual. All modules for NVMe, software RAID, device mapper, iSCSI, filesystems, network
protocols, ENA and EFA stay too, and the build fails if one that a repair needs is gone. The drivers that are taken out are in
the Ubuntu package `linux-modules-<kernel version>`.

## How GRUB selects an OS

A fresh `disk.raw` boots the memory OS (stage 0). [pack.sh](pack.sh) creates disk 0 with GRUB for BIOS boot
and one ext4 partition labelled `BOOT_CTRL`. The partition contains `/stage0-vmlinuz`, `/stage0-initrd.img`
and two empty directories, `/disk1/` and `/disk2/`.

[ec2-install-boot](https://github.com/config0/ec2-install-boot) adds the installer to the memory OS.
It installs each operating system on a separate volume labelled `DISK1` or `DISK2`. The operator attaches
the second OS volume when needed. The installer puts both stage 1 kernels and initramfs files on disk 0,
so stage 1 can still read S3 and return to the memory OS if the installed OS is damaged.

At boot, [grub/grub.cfg](grub/grub.cfg) reads the markers on disk 0 in order.

```text
Disk 0
├─ /grub-disk1    Load /disk1/stage1-vmlinuz and /disk1/stage1-initrd.img with eib.disk=1
├─ /grub-disk2    Load /disk2/stage1-vmlinuz and /disk2/stage1-initrd.img with eib.disk=2
└─ Neither        Load /stage0-vmlinuz and /stage0-initrd.img
```

The memory OS and stage 1 select a disk by creating its marker and removing the other.
They remove both markers to return to the memory OS. Disk 1 wins if both markers exist.

For each OS disk, the memory OS writes `transition` and `image` alongside the stage 1 files.
It writes `options.cfg` at installation and refreshes it when it selects that disk. GRUB reads the
selected disk’s file, for example `set kernel_options="isolcpus=2-7"`, and adds the options to
the stage 1 command line. After switch root the installed OS keeps that kernel and its options.

- `kho=off` prevents the Ubuntu 26.04 AWS kernel from reserving 1.2 GB of a 2 GB machine for
  kexec handover, which would leave too little RAM to unpack the initramfs.
- `selinux=0` lets the installed OS use files from an OCI image without SELinux labels.
- `systemd.tty.term.console=dumb` keeps terminal controls out of the serial log.
  `systemd.journald.forward_to_console=1` sends the journal there.
- `rd.systemd.unit=multi-user.target` starts the boot service in the stage 1 initramfs.

The machine needs 2 GB of RAM. The memory OS is about 320 MB unpacked, and its root filesystem is capped at half of RAM.

## Build and test

```sh
task build          # Write out/vmlinuz, out/initrd.img and out/disk.raw
task test           # Boot out/disk.raw three ways in QEMU with KVM
```

To test changes in both repositories together, run `task local-images` here before building
ec2-install-boot. It sets the local tags `config0/ec2-memory-os:latest` and `config0/ec2-memory-os:pack`.
It publishes nothing.

[test/boot.sh](test/boot.sh) first boots the fresh disk and checks that stage 0 reaches
`multi-user.target`, gets a DHCP address and requests time from `169.254.169.123`.
The next two boots use copies of the disk with a different marker on each. Both directories
contain stage 0 files standing in for stage 1, with distinct kernel options. The test checks
the kernel command line on all three boots. The installer repository tests the actual stage 1
images and the transition to the installed OS.

License: Apache License 2.0, see [LICENSE](LICENSE).
