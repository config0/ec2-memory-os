# ec2-memory-os

The memory OS runs Ubuntu 26.04 from RAM on x86 Nitro instances. The Dockerfile builds the base OS and a separate packing tool. `slim.sh` reduces the size of the initramfs. Preserve networking, time sync, SSM and the storage drivers needed at boot.

`pack.sh` builds the kernel, initramfs and disk 0. The boot filesystem has the label `BOOT_CTRL`. The packer leaves `/disk1` and `/disk2` empty. The memory OS in `ec2-install-boot` later installs each stage 1 there.

GRUB reads local files only. `/grub-disk1` selects disk 1 first, then `/grub-disk2` selects disk 2. With neither marker GRUB starts the memory OS. Each selected directory supplies its own `options.cfg`, kernel and initramfs. Keep `kho=off` in the common kernel options so a machine with 2 GB of RAM can boot. Stage 1 reads S3 and honors hold.

`test/boot.sh` boots all three selections and reads the kernel command line. The memory OS files stand in for both stage 1 pairs in the test. For a change affecting the installer, use `task local-images` to build the OS and pack images locally. Follow the boot test skill in `ec2-install-boot` and verify the installer against both local images. Coordinate changes to the two repositories with the owner.
