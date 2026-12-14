# SUSFS and Clang Dependency Status

Investigation date: 2026-12-14
Repository HEAD at start of this configuration update:
`b601a8cea3008b361656ea9ee3143a4a37292e7c`

Clang (`clang-r596125`) is promoted to `verified` on 2026-12-14 using the
official AOSP prebuilt project commit, binary SHA-256 digests, and an x86_64
verification run. SUSFS remains `blocked` as a production pin, but a validated
candidate (official `gki-android13-5.15` commit with a rebased patch for
5.15.227) is recorded under `susfs.candidate`. Temporary kernel and SukiSU
checkouts were used only for patch applicability checks; no kernel compilation
or flashing was performed. `build_enabled` remains `false`.

## SUSFS

### Confirmed SukiSU builtin requirements

The approved SukiSU-Nova source is `builtin-new` commit
`5a3ec4145059ed2c4f22c70a16a28a616e104c33`:

- [`kernel/Kconfig` at the pinned commit](https://github.com/SukiSU-Nova/SukiSU-Nova/blob/5a3ec4145059ed2c4f22c70a16a28a616e104c33/kernel/Kconfig)
  defines `KSU_SUSFS`, requires `KSU=y` and ARM64, and exposes
  `KSU_SUSFS_INLINE_HOOK` as the SUSFS hook backend.
- [`kernel/Makefile` at the pinned commit](https://github.com/SukiSU-Nova/SukiSU-Nova/blob/5a3ec4145059ed2c4f22c70a16a28a616e104c33/kernel/Makefile)
  checks for `fs/susfs.c` and `include/linux/susfs.h`; it warns that enabling
  `CONFIG_KSU_SUSFS` without SUSFS source will fail the build.
- The Kconfig help lists patch hook sites including `fs/exec.c`,
  `fs/namei.c`, `fs/stat.c`, `fs/read_write.c`, `kernel/reboot.c`,
  `kernel/sys.c`, and `drivers/input/input.c`.

These are integration requirements, not proof that a particular patch is
compatible with the locked Linux `5.15.227` tree.

### Official patch source and candidate integration (2026-12-14)

The declared upstream is
[`simonpunk/susfs4ksu` on GitLab](https://gitlab.com/simonpunk/susfs4ksu).
Earlier on 2026-12-14 its host was not resolvable; a retry later the same day
reached the official GitLab API and repository. Third-party mirrors were not
needed and none were used.

Resolved state (GitLab project id 56471372, public, default branch `master`):

- Target branch: `gki-android13-5.15`
- Branch head commit: `c3ab23fd300e98c7a6a35549043ce19fed93bc47`
  - date: 2026-12-13T16:24:32+08:00, author: simonpunk
  - title: "kernel & KernelSU: Sync with upstrea and update symbol list"
  - parent: `5ce1171a03e2a165515e119222ad8f22f6d3046b`
- `SUSFS_VERSION` in `kernel_patches/include/linux/susfs.h`: `v2.4.0`
- Official files and SHA-256:
  - `kernel_patches/50_add_susfs_in_gki-android13-5.15.patch`:
    `9064f384079044997d118fc35afd90209d75bd50aef3a865b1133bd5414bf15c`
  - `kernel_patches/KernelSU/10_enable_susfs_for_ksu.patch`:
    `c46d1f433d2faad127be0c2fe69c8ad902dbac612db47f5690ab955c83358336`
  - `kernel_patches/fs/susfs.c`:
    `660cba571005b52645801769e34b464745d1fbb15f32d3d06769f3b573715806`
  - `kernel_patches/include/linux/susfs.h`:
    `763a502a37c3ffa3807ba2cab46af31807b8bd87cccb86d12e552d0532a96573`
  - `kernel_patches/include/linux/susfs_def.h`:
    `e8a1cee4b41bcdce43998ae337e60fca9888b2f8bea47074fe3b3377220794d8`

The official integration is two-sided:
1. Kernel side: copy the three susfs source files into `fs/` and
   `include/linux/`, then apply the kernel patch (28 files, 270 hunks).
2. KernelSU side: apply `10_enable_susfs_for_ksu.patch` to upstream
   `tiann/KernelSU`. This patch does **not** apply to SukiSU-Nova
   `builtin-new`: its paths (`kernel/Kbuild`, `kernel/core/init.c`,
   `kernel/hook/setuid_hook.h`, ...) do not exist in SukiSU-Nova. SukiSU-Nova
   `builtin-new` already contains its own SUSFS support
   (`kernel/extension/susfs_extension.c`, `#include <linux/susfs.h>` in
   `kernel/kernel_includes.h`, `KSU_SUSFS`/`KSU_SUSFS_INLINE_HOOK` in
   `kernel/Kconfig`), and all `susfs_*` symbols it references exist in SUSFS
   v2.4.0. So no KernelSU-side patch is required for this project.

Applicability check of the official kernel patch against the locked kernel
`5d280e265c5e2f65ada832b386952b5f38d02c92`:

```text
$ git apply --check 50_add_susfs_in_gki-android13-5.15.patch
error: patch failed: fs/namespace.c:1082
error: patch failed: fs/stat.c:119
```

`patch -p1 --dry-run --fuzz=0` details: `fs/namespace.c` Hunk #8 FAILED at
1289 (1/10); `fs/stat.c` Hunk #2 FAILED at 134 and Hunk #5 FAILED at 240
(2/5). The remaining 26 files apply (some with line offsets). The three
failures are context-only mismatches:

- `fs/namespace.c` clone_mnt: LineageOS clears
  `(MNT_WRITE_HOLD|MNT_MARKED|MNT_INTERNAL|MNT_UMOUNT)` instead of
  `(MNT_WRITE_HOLD|MNT_MARKED|MNT_INTERNAL)`.
- `fs/stat.c` vfs_getattr_nosec: LineageOS has `IS_VERITY()` and
  `STATX_ATTR_VERITY` context.
- `fs/stat.c` vfs_statx: LineageOS has `if (error) goto out_path;` after
  `vfs_getattr(...)`.

The candidate keeps all LineageOS code and inserts the SUSFS blocks at the
matching anchors. The rebased patch, with the three official SUSFS files
bundled as new files, is at
`patches/susfs/50_add_susfs_in_gki-android13-5.15-lineage-5.15.227.patch`
(SHA-256
`8052f3f14398fed50bf81e526eb66e38c3aec45c8e5aef33fd9ae9e53b396e03`; 31 files,
+5796/-5). On a pristine checkout of the locked kernel it passes
`git apply --check`, `git apply`, and `patch -p1 --dry-run --fuzz=0 --reverse`
with 0 failures. Full evidence:
[`docs/validation/susfs-candidate-integration.log`](validation/susfs-candidate-integration.log).

The production dependency remains `blocked`: `susfs.status`,
`susfs.official_repository_reference`, `susfs.patch_commit`, `susfs.patch_path`,
`susfs.patch_sha256`, `susfs.validated_kernel`, and `susfs.validation_log` stay
unset/null until a promotion review. The validated candidate is stored in
`susfs.candidate` and is validation-only. No SUSFS content was fabricated or
vendored outside the official upstream.

## Clang

### Selected version and LineageOS build path

- The LineageOS `lineage-24.0` manifest commit is
  `8f999e214b9134cad51f34ff78ac62cb9c1db8a1`; it declares AOSP's Clang
  prebuilt project at `prebuilts/clang/host/linux-x86`, remote `aosp`, revision
  `refs/tags/android-17.0.0_r1`
  ([manifest source](https://github.com/LineageOS/android/blob/8f999e214b9134cad51f34ff78ac62cb9c1db8a1/default.xml#L875)).
- The LineageOS Soong commit is
  `e25cd8c9937ec7a739a209a310986064d4785dce`; `cc/config/global.go` sets the
  fallback `ClangDefaultVersion` to `clang-r584948`. Soong resolves this with
  `ReleaseBuildClangVersion`, so the fallback alone does not determine the
  selected version
  ([source](https://github.com/LineageOS/android_build_soong/blob/e25cd8c9937ec7a739a209a310986064d4785dce/cc/config/global.go#L432-L438)).
- The inspected `LineageOS/android_vendor_lineage` commit is
  `be774b63454706df377dffaeaa2f55a06a4ecb72`. Its `vars/aosp_target_release`
  selects `cp2a`; `release/flag_values/cp2a/RELEASE_BUILD_CLANG_VERSION.textproto`
  sets `clang-r596125`. `build/envsetup.sh` exports the result of
  `tools/get_clang_version.py` as `LLVM_AOSP_PREBUILTS_VERSION`.
- The Ace 3 board selects source `kernel/oneplus/sm8550` and does not set
  `TARGET_KERNEL_CLANG_VERSION`. The `FULL_KERNEL_BUILD` path in
  `vendor/lineage/build/tasks/kernel.mk` calls kernel Make directly.
  `config/BoardConfigKernel.mk` uses the release-selected
  `LLVM_AOSP_PREBUILTS_VERSION`; its expected tool directory is
  `prebuilts/clang/host/linux-x86/clang-r596125`. The kernel Make invocation
  prepends that directory's `bin` to `PATH` and calls `clang`.
- Therefore the configured target for the official LineageOS device-build
  path is `clang-r596125`, with expected binary path
  `clang-r596125/bin/clang` relative to the AOSP Clang project checkout.
  `clang-r584948` is retained only as Soong's fallback default.
- In the exact locked kernel commit
  `5d280e265c5e2f65ada832b386952b5f38d02c92`,
  [`build.config.constants`](https://github.com/LineageOS/android_kernel_oneplus_sm8550/blob/5d280e265c5e2f65ada832b386952b5f38d02c92/build.config.constants#L1-L2)
  sets `BRANCH=android13-5.15` and `CLANG_VERSION=r450784e`.
  [`build.config.common`](https://github.com/LineageOS/android_kernel_oneplus_sm8550/blob/5d280e265c5e2f65ada832b386952b5f38d02c92/build.config.common#L1-L8)
  forms `CLANG_PREBUILT_BIN` from that value. This is a separate Qualcomm
  `build.config` route, not the ordinary LineageOS `FULL_KERNEL_BUILD`
  Make entrypoint. The pinned kernel tree contains no `build.sh`. The optional
  `build_kernel()` helper uses a nested manifest and `build_<device>.sh`; its
  applicability to this project and that script's external Clang override
  behavior remain unverified.

### Verified official toolchain evidence

The official project URL from the manifest is
[`platform/prebuilts/clang/host/linux-x86`](https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86).
On 2026-12-14 the Gitiles endpoint was reached and resolved:

```text
$ git ls-remote https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86 refs/tags/android-17.0.0_r1
e7a1fa9e953f2d3ffba29f1436e9124977df813c	refs/tags/android-17.0.0_r1
$ git rev-parse 'android-17.0.0_r1^{commit}'
29182889399818f97baa65ea238c80e8117981eb
$ git rev-parse HEAD:clang-r596125
95fa94380c2c7cc6632328f2bd9c39a8fdad9d31
```

- Tag object: `e7a1fa9e953f2d3ffba29f1436e9124977df813c`.
- Peeled commit: `29182889399818f97baa65ea238c80e8117981eb`
  (`Android Build Coastguard Worker`, 2026-04-29, merge of cherry-picks into
  `26Q2-release`).
- `clang-r596125` subtree: `95fa94380c2c7cc6632328f2bd9c39a8fdad9d31`.
- `clang-r596125/AndroidVersion.txt`: `22.0.2` / `based on r596125`.
- `clang-r596125/BUILD_INFO`: `bid` `15071444`, branch
  `git_llvm-r596125-release`.
- `clang-r596125/bin/clang` is the AOSP compiler wrapper (Go), git blob
  `f7f58e29c7c1e891d69f7507b9c3502b642867dd`, SHA-256
  `b50deb7c48633d03c02b15b6508d79768027e80422265d7a4a7f2f13d2f01d97`.
  It executes `clang-real`, which is a symlink to `clang-22`.
- `clang-r596125/bin/clang-22` is the compiler payload, git blob
  `2229bf19967f636a422e959c7d7b989edda748bf`, SHA-256
  `28774967e08984bbe8a54a07a4b40af0160881a2f777fa780fe3afa33c0775c8`.

Runtime verification ran in GitHub Actions
`.github/workflows/verify-clang.yml` (`workflow_dispatch`, `ubuntu-24.04`,
`x86_64`), run
[49337240432](https://github.com/qwc2009/OnePlus-Ace3-LineageOS24-SukiSU-SUSFS/actions/runs/49337240432).
The runner downloaded the two Gitiles blobs, checked both SHA-256 digests and
recorded the version output:

```text
Android (15071444, +pgo, +bolt, +lto, +mlgo, based on r596125) clang version 22.0.2 (https://android.googlesource.com/toolchain/llvm-project de03d430485c884861198b25459851f429cbdbad)
Target: x86_64-unknown-linux-gnu
Thread model: posix
InstalledDir: /tmp/tc
```

The full log is stored at
[`docs/validation/clang-r596125-verification.log`](validation/clang-r596125-verification.log).
The `llvm-project` revision in the version string matches the
`toolchain/llvm-project` revision recorded in `BUILD_INFO`. The local
environment is `aarch64`, so the `x86_64` clang binary cannot be executed
locally; the CI runner provides the `x86_64` execution environment.

The full subtree archive URL is
`https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86/+archive/refs/tags/android-17.0.0_r1/clang-r596125.tar.gz`.
That endpoint sends a chunked response without `Content-Length` and rejects
byte-range requests, so the pinned reproducibility path uses per-file Gitiles
blobs with SHA-256 verification instead of resumable archive download.

## Lock and script behavior

`locks/dependencies.json` records the Clang target as `clang-r596125` with
`status: verified`, the pinned `source_commit`, the `clang-r596125` subtree,
the `bin/clang` and `bin/clang-22` SHA-256 digests, the verified version and
output pattern, and the validation log path. SUSFS remains a formal project
target with `status: blocked`; its validated candidate is recorded in
`susfs.candidate` (official commit `c3ab23fd...`, candidate patch path and
SHA-256, `ksu_side_mode: builtin`, rebased hunk list, validation log).
`scripts/verify_dependencies.sh` validates the LineageOS release selection and
refuses incomplete verified pins. The formal build gate remains
`build_enabled=false` because SUSFS is still blocked.

`scripts/integrate_susfs.sh` now handles the two-sided integration explicitly:
in candidate mode it applies the repository-local rebased patch (after SHA-256
verification) to the kernel checkout, verifies the required `fs/susfs.c`,
`include/linux/susfs.h`, and `include/linux/susfs_def.h` exist, and handles the
SukiSU side by `ksu_side_mode`:
- `builtin`: verifies the SukiSU-Nova checkout has the builtin SUSFS support
  (`kernel/extension/susfs_extension.c`, `linux/susfs.h` include, `KSU_SUSFS`
  Kconfig) and applies no KernelSU patch;
- `patch`: applies a repository-local KSU patch after SHA-256 verification.
It still writes the required config fragment and refuses to touch a kernel
checkout not at the locked commit.

`scripts/prepare_kernel_sources.sh` exits before source operations while the
build gate is false. Once dependencies are verified and the gate is explicitly
enabled, it fetches locked revisions outside the repository, validates the
compiler digest/version, applies SUSFS through the dedicated helper, and
integrates the pinned builtin SukiSU source. It does not configure a final
`.config`, compile, package, or flash.

ShellCheck and actionlint were unavailable in the current environment. Shell
syntax, JSON, dependency preflight, and Git whitespace checks are run
separately. SUSFS verification is limited to patch applicability checks on
temporary checkouts; no kernel compilation or flashing is claimed. The Clang
runtime check is limited to the recorded `clang --version` run above.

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
