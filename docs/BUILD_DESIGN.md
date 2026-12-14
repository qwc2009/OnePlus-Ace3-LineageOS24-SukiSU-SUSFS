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
specific commits into an ephemeral work directory and verifies the checked-out
HEAD before integration. The default work directory is under the runner
temporary directory or `/tmp`, outside the repository checkout.

## Workflow phases

`.github/workflows/build-kernel.yml` separates `dependency-preflight` from a
`formal-kernel-build` job. The preflight requires explicit `yes`, verifies
locked Commit SHAs, and currently requires `build_enabled=false`. The formal
build job is explicitly disabled with a constant-false condition; it does not
compile or package anything.

`scripts/verify_dependencies.sh` validates immutable commit objects and
cross-checks the production pin in both lock files. It does not require either
upstream branch HEAD to remain at the recorded SHA; branch movement belongs to
the upstream watcher and cannot invalidate a fixed build lock.
The configured Clang target is `clang-r596125`, selected by the LineageOS
`cp2a` release flag for the standard device kernel Make path. Its AOSP project
Commit SHA and binary SHA-256 are still pending, so the Clang dependency remains
blocked. The kernel's `r450784e` belongs to the separate Qualcomm build-config
path and is not substituted into the LineageOS Make path.

## Source-preparation script

`scripts/prepare_kernel_sources.sh` is a guarded source-preparation procedure,
not a build script. It remains blocked while `build_enabled=false` or either
SUSFS/Clang lock is unverified. When explicitly enabled after review, it is
designed to:

1. Fetch kernel, device, common, devicetrees, modules, SukiSU-Nova, SUSFS,
   Clang, and AnyKernel3 at exact locked commits into an external work directory.
2. Verify checked-out commits and the locked SUSFS patch and Clang binary
   digests.
3. Apply the pinned SUSFS patch through `scripts/integrate_susfs.sh`, emit a
   SUSFS config fragment in the external work directory, add the pinned builtin
   SukiSU kernel source through the established `drivers/kernelsu`
   integration, and write a source-preparation evidence report.

It does not configure the final kernel, compile `Image` or modules, package a
ZIP, or flash a device. These build and packaging stages remain a framework
only; no formal build executor is enabled. `scripts/integrate_susfs.sh` also
fails closed when no authenticated patch pin or candidate is present. A
candidate can be applied only to an external checkout in validation-only mode;
it cannot change the production pin or enable the formal build.

## Current boundary

`locks/dependencies.json` still sets `build_enabled=false`. The workflow runs
dependency preflight only. No kernel compilation, module build, AnyKernel
packaging, or device flashing has been run.
