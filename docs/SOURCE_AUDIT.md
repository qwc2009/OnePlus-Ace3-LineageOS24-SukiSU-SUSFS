# Source Audit

Audit date: 2026-12-14

The detailed dependency provenance attempts and raw network failures are
recorded in [DEPENDENCY_INVESTIGATION.md](DEPENDENCY_INVESTIGATION.md).

## Status

The source audit is in progress. This records verified source revisions and
configuration evidence; it is not a completed dependency lock or a build
validation report. No kernel changes, build, boot image, AnyKernel ZIP, or device
flash have been performed.

## Verified LineageOS sources

The `lineage-24.0` branch heads were queried from GitHub:

| Source | Branch | Commit |
| --- | --- | --- |
| `LineageOS/android_kernel_oneplus_sm8550` | `lineage-24.0` | `5d280e265c5e2f65ada832b386952b5f38d02c92` |
| `LineageOS/android_device_oneplus_astonc` | `lineage-24.0` | `9b66d5b8e22339329064ad14007b86ac62747cc9` |
| `LineageOS/android_device_oneplus_sm8550-common` | `lineage-24.0` | `874a7347bf9259b8cef85a159d803806ece48379` |
| `LineageOS/android_kernel_oneplus_sm8550-devicetrees` | `lineage-24.0` | `52c8ba59b1451707d0c9d666887d8ed7bea51a0a` |
| `LineageOS/android_kernel_oneplus_sm8550-modules` | `lineage-24.0` | `9c16bd242fa00a4508c98908160602a314f20f0d` |

The kernel `Makefile` at the audited kernel revision declares Linux `5.15.227`.
The separate devicetrees repository is required: `oplus/Makefile` selects the
Aston overlays when `CONFIG_ASTON_DTB=y`, and `qcom/Makefile` gates OPlus DTBs
with `CONFIG_OPLUS_DEVICE_DTBS`. The Ace 3 device and common `BoardConfig.mk`
files set these flags. The astonc overlay sources include `aston-23801` and
`aston-23861` DTBOs.

The common device configuration also lists external kernel modules and
module-load lists. These sources must not be dropped to make a build pass.
Kernel config fragments are taken directly from the official common
`BoardConfig.mk`:

1. `gki_defconfig`
2. `vendor/kalama_GKI.config`
3. `vendor/oplus/kalama_GKI.config`
4. `vendor/debugfs.config`

The official device configuration adds `CONFIG_ASTON_DTB=y`; the common
configuration adds `CONFIG_OPLUS_DEVICE_DTBS=y`. The debugfs fragment disables
`CONFIG_DEBUG_FS`. No source configuration has been changed.

## Build output boundaries

- **Kernel `Image`:** the arm64 kernel binary only. This does not prove that
  external modules or device DTBs have been built.
- **External modules and DTB/DTBO:** the common device configuration requires
  the separate modules and devicetrees repositories, the device module lists,
  and the Aston-specific overlay selection. These must be built and retained
  independently of the `Image` result.
- **Full device kernel build:** the Qualcomm `build.config.msm.kalama` enables
  vendor DLKM and init-boot image work and consumes the Kalama build configs.
  This is distinct from a standalone `make Image` build.
- **`boot.img`:** the Android device build configuration uses a v4 boot header,
  a generic kernel image, and includes DTB data in boot. Packaging still needs
  the matching ramdisk/build context; an `Image` alone is not a usable
  `boot.img`.

No output in any of these categories has been built in this session.

## SukiSU-Nova audit

The requested fixed kernel source is
`SukiSU-Nova/SukiSU-Nova:builtin-new` at
`5a3ec4145059ed2c4f22c70a16a28a616e104c33`.

Branch/commit verification:

- `builtin-new` currently resolves to
  `5a3ec4145059ed2c4f22c70a16a28a616e104c33`.
- That commit is recorded as the production builtin source.
- `builtin` currently resolves to
  `4bec532dd447e2852aa8932afa768255350c103a`.
- That commit is the upstream tracking baseline only.
- Both commits have no matching successful GitHub Actions runs in the queried
  API results.
- The branches are diverged; commit
  `5a3ec...` should not be replaced or inferred from `builtin` simply because
  the tracked branch advanced.

The two SHAs have distinct source trees and must not be mixed. The approved
production integration continues to use only the pinned `builtin-new` commit.

The separately monitored official `builtin` branch currently points to
`4bec532dd447e2852aa8932afa768255350c103a`. Neither that branch nor
`builtin-new` has successful Actions runs or commit checks recorded. Both
branches contain kernel integration sources but not the Android manager app
source.

The current official `main` head is
`1439545f12bffe0263690ba862139b70ee5f20cf`. The latest successful relevant
Actions run found during the audit is Build Manager run
[43712713571](https://github.com/SukiSU-Nova/SukiSU-Nova/actions/runs/43712713571),
on `main` commit
`ffb4837561e5a9d723b77199b130adf864da1b9d`. The run succeeded for manager,
userspace, and LKM jobs (including Android 13/14 5.15 LKM jobs); it does not
validate the `builtin` or `builtin-new` kernel integration. The workflow source
at that commit is `build-manager.yml`; its successful `push` run executes the
manager and LKM matrix and uses the workflow's non-release defaults. It does
not build the requested builtin kernel. The v3.0.0 manager release tag points
to source commit `c60f21b9e00e35e898f8d21e0612465b76b9beec`; this release source
and artifact are distinct from the latest successful CI run above.

`builtin-new/kernel/Kconfig` declares `CONFIG_KSU` and `CONFIG_KSU_SUSFS`; the
SUSFS option requires `KSU=y` and the inline hook backend. Its help text
explicitly requires the separate `susfs4ksu` kernel patch. Merely adding the
SukiSU source or config symbols is insufficient.

The official v3.0.0 manager release APK was downloaded and verified with
`apksigner`. Its SHA-256 is
`1202adb835a64d8b3df703da7884a2966f8728c131cffb29fb5f48d31d81ac85`, and its
signing certificate SHA-256 is
`947ae944f3de4ed4c21a7e4f7953ecf351bfa2b36239da37a34111ad29993eef`. This
matches the package and `KSU_EXPECTED_HASH` in the pinned `builtin-new` kernel
Makefile. This confirms the manager-signature check, not runtime kernel/manager
behavior or source-level API compatibility.

## Build and image evidence

The LineageOS common `BoardConfig.mk` sets:

- Boot header version 4 and kernel image name `Image`.
- `BOARD_USES_GENERIC_KERNEL_IMAGE := true`.
- DTB inclusion in the boot image and DTBO image generation.
- `boot`, `dtbo`, `init_boot`, and `vendor_boot` in the A/B OTA partition list.
- Board-configured sizes of 201326592 bytes for boot and vendor_boot, and
  8388608 bytes for init_boot.
- A separate `TARGET_KERNEL_EXT_MODULES` list and module load/block lists.

These are source-level build settings, not on-device partition inspection.
They do not justify writing `vendor_boot`, `init_boot`, `dtbo`, or any other
partition from an installer. A device-specific backup, recovery, and write
target still require validation. There has been no device-side check.

## Other dependency references

| Dependency | Exact reference | Evidence |
| --- | --- | --- |
| Official AnyKernel3 | `osm0sis/AnyKernel3` `master` at `41f04bdb4ee30a44e429c2c1131d5e8bb32b15f1` | Queried branch head |
| LineageOS manifest | `LineageOS/android` `lineage-24.0` at `8f999e214b9134cad51f34ff78ac62cb9c1db8a1` | Manifest lists AOSP Clang prebuilt |
| LineageOS build/Soong | `LineageOS/android_build_soong` at `e25cd8c9937ec7a739a209a310986064d4785dce` | Fallback `ClangDefaultVersion` is `clang-r584948`; release flags may override it |
| LineageOS vendor build | `LineageOS/android_vendor_lineage` at `be774b63454706df377dffaeaa2f55a06a4ecb72` | `cp2a` release flag selects `clang-r596125`; the device kernel Make path uses this version |
| SUSFS candidate | `simonpunk/susfs4ksu` `gki-android13-5.15` at `c3ab23fd300e98c7a6a35549043ce19fed93bc47` (v2.4.0) | Kernel patch rebased for 5.15.227; candidate patch SHA-256 `8052f3f14398fed50bf81e526eb66e38c3aec45c8e5aef33fd9ae9e53b396e03`; applies cleanly; not promoted |
| AOSP Clang prebuilt | `platform/prebuilts/clang/host/linux-x86` tag `android-17.0.0_r1` at `29182889399818f97baa65ea238c80e8117981eb` (`clang-r596125` subtree `95fa94380c2c7cc6632328f2bd9c39a8fdad9d31`) | `bin/clang` SHA-256 `b50deb7c48633d03c02b15b6508d79768027e80422265d7a4a7f2f13d2f01d97`; `clang --version` verified in run 49337240432 |
| `actions/checkout` | `11d5960a326750d5838078e36cf38b85af677262` | Pinned in the upstream watcher |
| `actions/upload-artifact` | `ea165f8d65b6e75b540449e92b4886f43607fa02` | Pinned in the upstream watcher |

The pinned Hummer project is not a build dependency; it is only a reference for
workflow and packaging patterns.

## Unresolved gates

1. **SUSFS source pin (candidate validated, not promoted):** the official
   `simonpunk/susfs4ksu` GitLab branch `gki-android13-5.15` (commit
   `c3ab23fd300e98c7a6a35549043ce19fed93bc47`, SUSFS v2.4.0) was resolved on
   2026-12-14. The official kernel patch fails on kernel 5.15.227 at 3 hunks
   (fs/namespace.c #8, fs/stat.c #2 and #5) due to LineageOS context
   differences; a rebased candidate patch
   (`patches/susfs/50_add_susfs_in_gki-android13-5.15-lineage-5.15.227.patch`,
   SHA-256 `8052f3f14398fed50bf81e526eb66e38c3aec45c8e5aef33fd9ae9e53b396e03`)
   applies cleanly to the locked kernel. SukiSU-Nova `builtin-new` already has
   builtin SUSFS support, and the official KernelSU patch does not apply to its
   source layout. The candidate is recorded in `susfs.candidate`; the
   production pin remains `blocked` pending promotion review and build
   evidence.
2. **Compiler pin (resolved):** the standard LineageOS device kernel Make
   path resolves the `cp2a` release flag to `clang-r596125`; `clang-r584948`
   is the Soong fallback, not the selected release version. The locked
   kernel's `build.config.constants` still names `r450784e`, but that is for a
   separate Qualcomm `build.config` path and is not sourced by the normal
   `FULL_KERNEL_BUILD` Make invocation. The AOSP project commit
   `29182889399818f97baa65ea238c80e8117981eb` (tag `android-17.0.0_r1`),
   subtree `95fa94380c2c7cc6632328f2bd9c39a8fdad9d31`, `bin/clang` SHA-256
   `b50deb7c48633d03c02b15b6508d79768027e80422265d7a4a7f2f13d2f01d97`,
   and `clang --version` output are now verified and recorded in
   [validation/clang-r596125-verification.log](validation/clang-r596125-verification.log).
   The Clang dependency is `verified`.
3. **Manager runtime compatibility:** the official manager certificate matches
   the kernel's expected certificate, but the pinned kernel-only branch has no
   manager source or successful upstream CI. Runtime API compatibility still
   needs an isolated build/test.
4. **Device install target:** the ROM config establishes intended image
   composition, but actual partition naming/slot behavior and restore procedure
   have not been checked on a PJE110 device.
5. **Candidate build automation:** the upstream watcher records and isolates
   candidate commits without changing the production pin. The dependency
   verifier now checks fixed Commit objects rather than comparing them with
   moving branch heads. The formal build job remains disabled until the missing
   compiler and SUSFS pins are verified and a reviewed build executor exists.

Do not enable SUSFS, publish a claimed successful integrated build, or produce
an installer until the relevant gates have passing build evidence.

## Final promotion update (2026-12-14)
- SUSFS `status` promoted from `blocked` to `verified`: the validated rebased
  kernel patch (`patches/susfs/50_add_susfs_in_gki-android13-5.15-lineage-5.15.227.patch`,
  SHA-256 `8052f3f14398fed50bf81e526eb66e38c3aec45c8e5aef33fd9ae9e53b396e03`)
  derived from official commit `c3ab23fd300e98c7a6a35549043ce19fed93bc47` is
  now the production pin. SukiSU-Nova side uses `builtin` mode; the official
  KernelSU-side patch is not applied.
- `build_enabled` is now `true`; both SUSFS and Clang locks are `verified`.
- `kernel_build` build profile records the Ace 3 defconfig set, additional
  make flags, arm64/LLVM toolchain parameters, Image target, boot header v4
  layout, partition sizes and boot-only AnyKernel3 scope from the LineageOS
  device repositories.
- Build pipeline scripts added: `scripts/fetch_clang.sh`,
  `scripts/merge_kernel_config.sh`, `scripts/build_kernel.sh`,
  `scripts/package_anykernel3.sh`, and `packaging/anykernel.sh`.
- `.github/workflows/build-kernel.yml` now runs a real formal build job on
  manual dispatch (`confirm_build=BUILD`): source preparation -> SukiSU/SUSFS
  integration -> final `.config` merge -> `Image` compile -> AnyKernel3 ZIP ->
  artifact upload, with failure diagnostics retained.
- No formal kernel compilation, AnyKernel3 packaging run, or device flashing
  has been executed yet.
