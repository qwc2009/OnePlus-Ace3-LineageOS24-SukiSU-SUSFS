# Formal Build Workflow Design

The repository does not contain complete kernel sources. A future build uses
ephemeral work directories and fixed Commit SHAs from
`locks/dependencies.json`.

## Source acquisition

1. `LineageOS/android_kernel_oneplus_sm8550` at `lineage-24.0` commit
   `5d280e265c5e2f65ada832b386952b5f38d02c92`.
2. Astonc and common device repositories at their pinned commits.
3. Separate devicetrees and external-modules repositories at their pinned
   commits.
4. `SukiSU-Nova/SukiSU-Nova` at the production `builtin-new` commit
   `5a3ec4145059ed2c4f22c70a16a28a616e104c33`.
5. The verified SUSFS patch and exact Clang prebuilt, only after their separate
   `blocked` gates become `verified`.
6. Official AnyKernel3 at
   `41f04bdb4ee30a44e429c2c1131d5e8bb32b15f1`.

The preparation script does not copy complete source trees into Git. It clones
specific commits into an ignored ephemeral work directory and verifies the
checked-out HEAD before integration.

## Build phases

The future workflow will have separate jobs or named steps:

1. **Preflight:** verify all lock SHAs, branch containment, SUSFS patch SHA,
   Clang binary digest, and that no source lock is floating.
2. **SukiSU builtin integration:** run the pinned repository's integration setup
   using `builtin-new` and ensure `CONFIG_KSU=y` is selected.
3. **SUSFS integration:** apply only the verified official Linux 5.15 patch,
   resolve conflicts explicitly, and configure `CONFIG_KSU_SUSFS` plus
   `CONFIG_KSU_SUSFS_INLINE_HOOK`.
4. **Image build:** preserve the official
   `gki_defconfig`, `vendor/kalama_GKI.config`,
   `vendor/oplus/kalama_GKI.config`, and `vendor/debugfs.config`.
5. **DTB and external modules:** use the pinned devicetrees/modules repositories
   and retain Aston-specific DTBs/DTBO and required module outputs.
6. **Output validation:** inspect final `.config`, kernel objects, strings,
   module metadata, and image format; preserve full logs.
7. **Packaging:** create an astonc-only AnyKernel3 archive, checksums,
   recovery guidance, and original-kernel backup hooks. This design does not
   authorize partition writes.
8. **Artifact publication:** upload `Image`, ZIP, `.config`, checksums, logs,
   and dependency evidence.

## Current boundary

`locks/dependencies.json` sets `build_enabled=false`. `.github/workflows/build-kernel.yml`
is a source-preflight workflow only. It accepts manual confirmation but cannot
start a kernel build until the lock is changed through review and the SUSFS/
Clang gates are verified. `scripts/prepare_kernel_sources.sh` also exits before
source checkout while `build_enabled=false`.
