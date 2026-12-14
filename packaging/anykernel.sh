### AnyKernel3 Ramdisk Mod Script
## OnePlus Ace 3 (astonc / PJE110) - LineageOS 24 kernel package
## Target image layout (verified from LineageOS device configuration):
##   boot header v4, BOARD_USES_GENERIC_KERNEL_IMAGE=true,
##   BOARD_INCLUDE_DTB_IN_BOOTIMG=true; kernel Image lives in boot.
##   init_boot holds the generic ramdisk, vendor_boot holds vendor ramdisk
##   and vendor modules. This package replaces only the kernel Image inside
##   boot and leaves init_boot, vendor_boot, and dtbo untouched.
### AnyKernel setup
# global properties
properties() { '
kernel.string=OnePlus Ace 3 LineageOS24 SukiSU-Nova + SUSFS v2.4.0 (Linux 5.15.227)
do.devicecheck=1
do.modules=0
do.systemless=0
do.cleanup=1
do.cleanuponabort=0
device.name1=astonc
device.name2=OP5CF9L1
device.name3=
device.name4=
device.name5=
supported.versions=
supported.patchlevels=
supported.vendorpatchlevels=
'; } # end properties
### AnyKernel install
## boot files attributes
boot_attributes() {
set_perm_recursive 0 0 755 644 $RAMDISK/*;
set_perm_recursive 0 0 750 750 $RAMDISK/init* $RAMDISK/sbin;
} # end attributes
# boot shell variables
BLOCK=/dev/block/by-name/boot;
IS_SLOT_DEVICE=1;
RAMDISK_COMPRESSION=auto;
PATCH_VBMETA_FLAG=auto;
# import functions/variables and setup patching - see for reference (DO NOT REMOVE)
. tools/ak3-core.sh;
# boot install: split/flash only, skipping ramdisk unpack/repack because this
# device uses init_boot for the generic ramdisk (boot header v4)
split_boot;
flash_boot;
## end boot install