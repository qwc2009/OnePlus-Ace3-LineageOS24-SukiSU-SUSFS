# Formal Build Workflow Design
The repository does not contain kernel sources. The build uses ephemeral work
directories and fixed Commit SHAs from `locks/dependencies.json`.
## Locked inputs
1. `LineageOS/android_kernel_oneplus_sm8550` at `lineage-24.0` commit
   `5d280e265c5e2f65ada832b386952b5f38d02c92` (Linux 5.15.227).
2. Astonc and common device repositories at
   `9b66d5b8e22339329064ad14007b86ac62747cc9` and
   `874a7347bf9259b8cef85a159d803806ece48379`.
3. Separate devicetrees and external-modules repositories at
   `52c8ba59b1451707d0c9d666887d8ed7bea51a0a` and
   `9c16bd242fa00a4508c98908160602a314f20f0d`.
4. `SukiSU-Nova/SukiSU-Nova` at
   `5a3ec4145059ed2c4f22c70a16a28a616e104c33` (`builtin-new`, LKM disabled).
5. SUSFS v2.4.0 at official commit
   `c3ab23fd300e98c7a6a35549043ce19fed93bc47`, using the validated rebased
   kernel patch `patches/susfs/50_add_susfs_in_gki-android13-5.15-lineage-5.15.227.patch`
   (SHA-256 `8052f3f14398fed50bf81e526eb66e38c3aec45c8e5aef33fd9ae9e53b396e03`).
   SukiSU-Nova already implements SUSFS inline-hook support; the upstream
   KernelSU-side patch is intentionally not applied.
6. `clang-r596125` from AOSP `prebuilts/clang/host/linux-x86` at commit
   `29182889399818f97baa65ea238c80e8117981eb`, fetched from the pinned archive
   URL and verified against the lock digests.
7. Official AnyKernel3 at
   `41f04bdb4ee30a44e429c2c1131d5e8bb32b15f1`.
No source tree is copied into Git. `scripts/prepare_kernel_sources.sh` clones
locked commits into a work directory outside the repository checkout, lays out
`kernel/oneplus/sm8550`, `sm8550-devicetrees`, `sm8550-modules` so the kernel
`arch/arm64/boot/dts/vendor` symlink resolves, links SukiSU-Nova into
`drivers/kernelsu`, applies the SUSFS patch and emits `susfs.config`.
## Workflow phases
`.github/workflows/build-kernel.yml` is manually dispatched with
`confirm_build=BUILD`:
1. `dependency-preflight`: validates the dependency lock with
   `scripts/verify_dependencies.sh`, including locked commit objects and
   repository patch SHA-256 values.
2. `formal-kernel-build`:
   - installs Ubuntu kernel build dependencies;
   - runs `scripts/prepare_kernel_sources.sh`;
   - runs `scripts/merge_kernel_config.sh` to build the final `.config` from
     `gki_defconfig`, `vendor/kalama_GKI.config`,
     `vendor/oplus/kalama_GKI.config`, `vendor/debugfs.config`, and
     `susfs.config`, verifying `CONFIG_KSU=y`, `CONFIG_KSU_SUSFS=y`,
     `CONFIG_KSU_SUSFS_INLINE_HOOK=y`, `CONFIG_ARM64=y`,
     `CONFIG_CC_IS_CLANG=y`;
   - runs `scripts/setup_build_swap.sh` to add an 8 GiB swap file when runner
     disk/RAM permits, logging memory, swap and disk status;
   - runs `scripts/build_kernel.sh` with `ARCH=arm64`, `LLVM=1`, `CC=clang`,
     `LD=ld.lld`, `CLANG_TRIPLE=aarch64-linux-gnu-`,
     `CONFIG_OPLUS_DEVICE_DTBS=y`, `CONFIG_ASTON_DTB=y`, fixed `-j2`
     parallelism, and a background resource monitor sampling memory/swap/disk
     every 10 seconds; builds the genuine `arch/arm64/boot/Image`, records the
     active LTO config, and checks its format and SukiSU/SUSFS symbols;
   - runs `scripts/package_anykernel3.sh` to produce the AnyKernel3 ZIP,
     per-file SHA-256 sums, and `SHA256SUMS`;
   - uploads the ZIP, kernel Image, `.config`, System.map, logs, resource
     monitor logs, dependency metadata and SHA-256 evidence on success, or
     diagnostics on failure.
Preflight success is not build success: the separate `formal-kernel-build` job
must complete for an artifact to exist.
## CI memory optimization
Run `49418633267` was terminated with exit code 143 during the `LTO vmlinux.o`
stage after source preparation, SukiSU/SUSFS integration, and config merge had
succeeded. The build now uses a fixed `-j2` instead of `$(nproc)`, creates an
opportunistic 8 GiB swap file before compilation, records an LTO config and
runner resource snapshot in `resource-preflight.log` / `build-plan.json`, and
samples memory, swap, disk and top RSS processes every 10 seconds into
`resource-monitor.log`. All logs are retained in both success artifacts and
failure diagnostics. No kernel source, SukiSU/SUSFS version, dependency lock,
or kernel functional configuration is changed by this optimization.

## ThinLTO / cache / swap follow-up

Three consecutive runs (`49418633267`, `49423452101`, `49456639341`) were
terminated with exit code 143 about 2.5–3 minutes after `LTO vmlinux.o` began,
with the configuration still on `CONFIG_LTO_CLANG_FULL=y`. Follow-up changes:

- `scripts/merge_kernel_config.sh` now applies the Action-Build FAST_BUILD LTO
  override after the SUSFS fragment merge: `scripts/config --file .config
  -e LTO_CLANG -e LTO_CLANG_THIN -d LTO_CLANG_NONE -d LTO_CLANG_FULL` followed
  by `olddefconfig`, and fails if `CONFIG_LTO_CLANG_THIN=y` is missing or
  `CONFIG_LTO_CLANG_FULL=y` remains set.
- `scripts/setup_build_swap.sh` now tops up an already-active `/swapfile`
  (3 GiB on the GitHub-hosted runner) with a supplementary
  `/swapfile-ace3-build` so total swap reaches the requested 8 GiB instead of
  skipping.
- `.github/workflows/build-kernel.yml` restores and saves the ccache and
  ThinLTO caches with `actions/cache` (pinned `v4.3.0`), and the failure
  diagnostic upload runs with `if: always()`.
## Ace 3 partition policy
Verified from the LineageOS device configuration and `init/fstab.default`:
- `BOARD_BOOT_HEADER_VERSION=4`, `BOARD_USES_GENERIC_KERNEL_IMAGE=true`,
  `BOARD_INCLUDE_DTB_IN_BOOTIMG=true`, `BOARD_KERNEL_IMAGE_NAME=Image`.
- Partitions present: `/dev/block/by-name/boot` (201326592 bytes),
  `/dev/block/by-name/init_boot` (8388608 bytes),
  `/dev/block/by-name/vendor_boot` (201326592 bytes),
  `/dev/block/by-name/dtbo` (25165824 bytes), A/B slotselect.
The kernel `Image` resides in `boot`. `init_boot` carries the generic ramdisk
and `vendor_boot` carries vendor ramdisk/modules. The AnyKernel3 package
(`packaging/anykernel.sh`) targets `boot` only via `split_boot`/`flash_boot`,
preserves the existing DTB in `boot`, and intentionally does not touch
`init_boot`, `vendor_boot`, or `dtbo`.
## Current boundary
`locks/dependencies.json` sets `build_enabled=true` with verified SUSFS and
Clang locks. No formal kernel compilation, AnyKernel3 packaging run, or device
flashing has been executed in this repository yet; the first manual workflow run
will produce the initial build evidence.