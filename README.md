OnePlus Ace 3 · LineageOS 24 · SukiSU-Nova · SUSFS

A community kernel build project for the OnePlus Ace 3 (PJE110 / astonc) running LineageOS 24.

This project aims to provide a Linux 5.15.227 kernel with SukiSU-Nova ("builtin-new") and SUSFS v2.4.0, packaged as an AnyKernel3 ZIP for the target device.

«Build status: The first formal GitHub Actions build has been triggered. Check the "latest Actions run" (../../actions/runs/49418633267) for the current result. A successful CI build does not mean the kernel has been validated on a physical device.»

Features

- SukiSU-Nova root integration using built-in mode.
- SUSFS v2.4.0 kernel integration.
- Linux 5.15.227 kernel based on LineageOS SM8550 sources.
- Pinned dependencies for reproducible builds.
- Automated GitHub Actions build pipeline.
- AnyKernel3 ZIP packaging targeting the "boot" partition.
- Build artifacts, configuration, logs, dependency metadata and checksums.

Device and compatibility

Item| Target
Device| OnePlus Ace 3
Model| PJE110
Codename| "astonc"
ROM| LineageOS 24
Kernel| Linux 5.15.227
Architecture| arm64
Root implementation| SukiSU-Nova "builtin-new"
Root mode| Built-in
SUSFS| v2.4.0
Installer| AnyKernel3 ZIP
Target partition| "boot"

Compatibility is limited to the specified device and ROM.

Do not assume compatibility with the OnePlus Ace 3 Pro, other OnePlus devices, or other ROMs.

Build status and downloads

- "GitHub Actions" (../../actions) — View all workflow runs.
- "Formal kernel build" (../../actions/runs/49418633267) — View the first formal build.
- "Workflow definition" (.github/workflows/build-kernel.yml) — View the build workflow.

Build artifacts will be available in the "Artifacts" section after a successful workflow run.

Expected outputs include:

- AnyKernel3 flashable ZIP.
- Kernel "Image".
- Final kernel ".config".
- Build logs.
- Dependency metadata.
- "SHA256SUMS" checksum file.

A successful CI build only confirms that the build workflow completed. It does not guarantee successful boot, stability, or full device functionality.

Installation

Do not flash an unsuccessful, incomplete, or unverified build.

Before installing:

1. Confirm that the workflow completed successfully.
2. Download the artifact from the corresponding successful Actions run.
3. Verify the SHA-256 checksum.
4. Confirm that the package targets OnePlus Ace 3 PJE110 / astonc running LineageOS 24.
5. Back up important data and prepare a recovery method.

The first successful build must still undergo physical-device testing before it can be considered validated.

Flashing modified kernels carries risks, including boot failure and data loss. Install at your own risk.

Reproducible build

The formal build workflow is defined in ""build-kernel.yml"" (.github/workflows/build-kernel.yml).

It is manually triggered and requires the confirmation input:

"confirm_build=BUILD"

The workflow performs the following steps:

1. Checks out the project and validates locked dependencies.
2. Retrieves pinned kernel, device, SukiSU-Nova, SUSFS, Clang and AnyKernel3 sources.
3. Applies SukiSU-Nova and SUSFS integration.
4. Merges the required configuration fragments into the final ".config".
5. Compiles the arm64 kernel "Image".
6. Packages the kernel into an AnyKernel3 ZIP targeting "boot".
7. Generates build metadata and SHA-256 checksums.
8. Uploads build artifacts and diagnostic logs.

All production dependencies are pinned to specific revisions. Upstream updates are handled deliberately rather than automatically replacing production dependencies.

Locked dependencies

Component| Pinned revision / version
Kernel| "LineageOS/android_kernel_oneplus_sm8550"
Kernel branch| "lineage-24.0"
Kernel commit| "5d280e265c5e2f65ada832b386952b5f38d02c92"
Device tree| "LineageOS/android_device_oneplus_astonc"
Device commit| "9b66d5b8e22339329064ad14007b86ac62747cc9"
Common device sources| "874a7347bf9259b8cef85a159d803806ece48379"
SukiSU-Nova| "builtin-new"
SukiSU commit| "5a3ec4145059ed2c4f22c70a16a28a616e104c33"
SUSFS upstream| "simonpunk/susfs4ksu"
SUSFS version| "v2.4.0"
SUSFS commit| "c3ab23fd300e98c7a6a35549043ce19fed93bc47"
Clang| "clang-r596125"
Clang source commit| "29182889399818f97baa65ea238c80e8117981eb"
AnyKernel3| "osm0sis/AnyKernel3"
AnyKernel3 commit| "41f04bdb4ee30a44e429c2c1131d5e8bb32b15f1"

SukiSU-Nova and SUSFS integration

This project uses SukiSU-Nova "builtin-new" in built-in mode.

LKM mode is not part of the target configuration.

SukiSU-Nova provides built-in SUSFS support interfaces, while the Linux kernel still requires the corresponding SUSFS kernel implementation.

The project therefore maintains a separate SUSFS v2.4.0 kernel patch adapted to Linux 5.15.227:

""50_add_susfs_in_gki-android13-5.15-lineage-5.15.227.patch"" (patches/susfs/50_add_susfs_in_gki-android13-5.15-lineage-5.15.227.patch)

The upstream KernelSU SUSFS integration patch is not applied on top of SukiSU-Nova.

Project documentation

- "Source audit and verified upstream revisions" (docs/SOURCE_AUDIT.md)
- "SUSFS and Clang dependency investigation" (docs/DEPENDENCY_INVESTIGATION.md)
- "SukiSU-Nova upstream tracking and promotion" (docs/UPSTREAM_TRACKING.md)
- "Formal build workflow design" (docs/BUILD_DESIGN.md)

These documents contain the source verification, dependency decisions, upstream tracking rules and build workflow design.

Upstream tracking

The scheduled "SukiSU-Nova upstream watcher" (.github/workflows/sukisu-upstream-watch.yml) tracks official upstream "builtin" updates.

It records candidate changes in isolated branches and does not automatically replace the production SukiSU-Nova revision.

Production dependency updates require deliberate review and promotion.

Disclaimer

This is an experimental, community-maintained project.

It is not an official OnePlus, LineageOS or SukiSU-Nova release.

Kernel modification and flashing may cause boot failure, data loss or device damage. Always verify the target device, back up important data and prepare a recovery method before installation.

Use this project at your own risk.
