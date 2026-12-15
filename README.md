# OnePlus Ace 3: LineageOS 24 / SukiSU-Nova / SUSFS Kernel

[简体中文](README_CN.md)

This repository contains the reproducible build pipeline for a OnePlus Ace 3
(PJE110, `astonc`) kernel based on LineageOS 24.0 SM8550 sources, with
SukiSU-Nova `builtin-new` and SUSFS v2.4.0 integrated.

The project provides an automated GitHub Actions workflow for building a
custom arm64 kernel and packaging it into an AnyKernel3 flashable ZIP.

The build environment uses pinned upstream source revisions and dependency
verification to improve reproducibility and simplify future maintenance.

### Project features

- Linux kernel 5.15.227 based on LineageOS 24.0 sources.
- SukiSU-Nova `builtin-new` integration.
- SUSFS v2.4.0 integration.
- Optional KPM build configuration.
- Standard and KPM-enabled build variants.
- Automated GitHub Actions compilation and packaging.
- Pinned source revisions and dependency preflight checks.
- AnyKernel3 packaging targeting the `boot` partition.
- Build logs, configuration files, dependency metadata and SHA-256 checksums.

### Project status

- [x] Kernel source and dependencies pinned.
- [x] SukiSU-Nova integration.
- [x] SUSFS v2.4.0 integration.
- [x] Automated kernel compilation.
- [x] AnyKernel3 packaging.
- [x] Standard build completed successfully.
- [x] KPM-enabled build completed successfully.
- [x] v2.4.0 release published.

Latest release:

[v2.4.0-5.15.227](https://github.com/qwc2009/OnePlus-Ace3-LineageOS24-SukiSU-SUSFS/releases/tag/v2.4.0-5.15.227)

### Locked dependencies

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

All major build dependencies are pinned to specific revisions to reduce
unexpected changes from upstream repositories.

### Build pipeline

`.github/workflows/build-kernel.yml` is manually dispatched with
`confirm_build=BUILD`. The optional `enable_kpm` input selects between the
Standard build and the KPM-enabled build.

It runs dependency preflight, prepares pinned sources in
an ephemeral runner directory, applies SukiSU and SUSFS, merges the LineageOS
defconfig fragments plus the SUSFS/SukiSU fragment into the final `.config`,
compiles the arm64 `Image`, packages an AnyKernel3 ZIP targeting the `boot`
partition only, and uploads the ZIP, kernel Image, `.config`, logs, dependency
metadata and `SHA256SUMS`. Failures retain diagnostic logs.

The formal build pipeline has completed successfully. Both Standard and
KPM-enabled AnyKernel3 packages are available in the v2.4.0 release.

#### Build configuration

| Input | Value | Description |
|---|---|---|
| `confirm_build` | `BUILD` | Required manual build confirmation |
| `enable_kpm` | `false` | Standard build |
| `enable_kpm` | `true` | KPM-enabled build |

The KPM option enables `CONFIG_KPM=y` during compilation and produces a
separate package. KPM-enabled builds require independent device-side
compatibility verification.

#### Manual build instructions

1. Open the repository's Actions tab.
2. Select the `OnePlus Ace 3 kernel build` workflow.
3. Click **Run workflow**.
4. Enter `BUILD` in the confirmation field.
5. Select the desired KPM option.
6. Start the workflow.
7. Download the generated artifacts after successful completion.

### Releases

Prebuilt packages are published through GitHub Releases.

Latest release:

[v2.4.0-5.15.227](https://github.com/qwc2009/OnePlus-Ace3-LineageOS24-SukiSU-SUSFS/releases/tag/v2.4.0-5.15.227)

Available variants:

- **Standard:** SukiSU-Nova + SUSFS.
- **KPM:** SukiSU-Nova + SUSFS + KPM build option.

Release packages:

- `5.15.227-LineageOS24-SukiSU-Nova-SUSFS-v2.4.0-AnyKernel3.zip`
- `5.15.227-LineageOS24-SukiSU-Nova-KPM-SUSFS-v2.4.0-AnyKernel3.zip`

### Flashing information

- Target device: OnePlus Ace 3 (PJE110, `astonc`).
- Target partition: `boot` only.
- `init_boot`, `vendor_boot` and `dtbo` are not modified by the packaging process.

Before flashing:

- Verify the device model and installed ROM.
- Back up important data and the original boot image.
- Confirm that the selected package matches the intended build variant.
- Keep a recovery method available.

Successful CI compilation and packaging do not guarantee compatibility
with every device configuration. KPM compatibility also requires separate
device-side validation.

Flashing a custom kernel involves risk. Proceed at your own responsibility.

### Project documentation

- [Source audit and verified upstream revisions](docs/SOURCE_AUDIT.md)
- [SUSFS and Clang dependency investigation](docs/DEPENDENCY_INVESTIGATION.md)
- [SukiSU-Nova upstream tracking and promotion](docs/UPSTREAM_TRACKING.md)
- [Formal build workflow design](docs/BUILD_DESIGN.md)

The scheduled [SukiSU-Nova upstream watcher](.github/workflows/sukisu-upstream-watch.yml)
records official `builtin` updates and opens isolated candidate branches. It
does not promote a candidate or change the production pin.

### Disclaimer

This project is provided for development and educational purposes.
Kernel modifications may affect device stability, security and compatibility.
Always understand the risks before flashing.

### Maintainer

Maintained by [qwc2009](https://github.com/qwc2009).

Repository:

https://github.com/qwc2009/OnePlus-Ace3-LineageOS24-SukiSU-SUSFS
