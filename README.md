# OnePlus Ace 3: LineageOS 24 / SukiSU-Nova / SUSFS Kernel
This repository contains the reproducible build pipeline for a OnePlus Ace 3
(PJE110, `astonc`) kernel based on LineageOS 24.0 SM8550 sources, with
SukiSU-Nova `builtin-new` and SUSFS v2.4.0 integrated.
## Locked dependencies
- Kernel: `LineageOS/android_kernel_oneplus_sm8550` `lineage-24.0` at
  `5d280e265c5e2f65ada832b386952b5f38d02c92` (Linux 5.15.227).
- Device: `LineageOS/android_device_oneplus_astonc` at
  `9b66d5b8e22339329064ad14007b86ac62747cc9`; common device sources at
  `874a7347bf9259b8cef85a159d803806ece48379`.
- SukiSU-Nova: `builtin-new` at `5a3ec4145059ed2c4f22c70a16a28a616e104c33`
  (LKM disabled; built-in SUSFS support used without the upstream KernelSU patch).
- SUSFS: official `simonpunk/susfs4ksu` commit
  `c3ab23fd300e98c7a6a35549043ce19fed93bc47` (v2.4.0, `gki-android13-5.15`),
  validated rebased kernel patch for 5.15.227 at
  `patches/susfs/50_add_susfs_in_gki-android13-5.15-lineage-5.15.227.patch`
  (SHA-256 `8052f3f14398fed50bf81e526eb66e38c3aec45c8e5aef33fd9ae9e53b396e03`).
- Clang: `clang-r596125` from AOSP prebuilts commit
  `29182889399818f97baa65ea238c80e8117981eb`, driver SHA-256
  `b50deb7c48633d03c02b15b6508d79768027e80422265d7a4a7f2f13d2f01d97`.
- AnyKernel3: `osm0sis/AnyKernel3` at
  `41f04bdb4ee30a44e429c2c1131d5e8bb32b15f1`.
## Build pipeline
`.github/workflows/build-kernel.yml` is manually dispatched with
`confirm_build=BUILD`. It runs dependency preflight, prepares pinned sources in
an ephemeral runner directory, applies SukiSU and SUSFS, merges the LineageOS
defconfig fragments plus the SUSFS/SukiSU fragment into the final `.config`,
compiles the arm64 `Image`, packages an AnyKernel3 ZIP targeting the `boot`
partition only, and uploads the ZIP, kernel Image, `.config`, logs, dependency
metadata and `SHA256SUMS`. Failures retain diagnostic logs.
The formal build has not been executed in this repository yet; do not flash any
artifact before the first successful workflow run and device-side validation.
- [Source audit and verified upstream revisions](docs/SOURCE_AUDIT.md)
- [SUSFS and Clang dependency investigation](docs/DEPENDENCY_INVESTIGATION.md)
- [SukiSU-Nova upstream tracking and promotion](docs/UPSTREAM_TRACKING.md)
- [Formal build workflow design](docs/BUILD_DESIGN.md)
The scheduled [SukiSU-Nova upstream watcher](.github/workflows/sukisu-upstream-watch.yml)
records official `builtin` updates and opens isolated candidate branches. It
does not promote a candidate or change the production pin.
