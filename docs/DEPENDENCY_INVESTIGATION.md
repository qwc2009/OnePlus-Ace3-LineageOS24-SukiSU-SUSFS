# SUSFS and Clang Dependency Status

Investigation date: 2026-12-14
Repository HEAD at start of this configuration update:
`b601a8cea3008b361656ea9ee3143a4a37292e7c`

Clang (`clang-r596125`) is promoted to `verified` on 2026-12-14 using the
official AOSP prebuilt project commit, binary SHA-256 digests, and an x86_64
verification run. SUSFS remains `blocked`. No kernel tree was cloned, no SUSFS
patch was applied, and no kernel compilation or flashing was performed.
`build_enabled` remains `false`.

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

### Official patch source and blocking evidence

The declared upstream is
[`simonpunk/susfs4ksu` on GitLab](https://gitlab.com/simonpunk/susfs4ksu).
Access attempts against that official hostname failed:

```text
$ git ls-remote https://gitlab.com/simonpunk/susfs4ksu.git HEAD refs/heads/* refs/tags/*
fatal: unable to access 'https://gitlab.com/simonpunk/susfs4ksu.git/': Could not resolve host: gitlab.com

$ curl -I --connect-timeout 10 --resolve gitlab.com:443:172.65.251.78 https://gitlab.com/simonpunk/susfs4ksu
curl: (28) Failed to connect to gitlab.com port 443 after 10002 ms: Timeout was reached
```

A fresh reachability check on 2026-12-14 returned the same DNS error. No
official ref, patch commit, path, or bytes could be authenticated. Third-party
mirrors were not substituted.

The SUSFS dependency remains `blocked`: patch commit, path, digest, validated
kernel, and validation log are all unset. Consequently neither
`git apply --check` nor actual conflict/applicability analysis has been run
against kernel commit `5d280e265c5e2f65ada832b386952b5f38d02c92`.
`scripts/integrate_susfs.sh` provides a fail-closed framework for a future
authenticated candidate or verified production patch: it checks the official
repository URL, exact commit and SHA-256, runs `git apply --check`, applies the
patch to an external kernel checkout, checks the expected SUSFS files, and
writes the required configuration fragment. Candidate mode is validation-only
and does not promote the production lock. With the current `candidate: null`,
the helper exits before touching inputs. No SUSFS source, Kconfig, Makefile, or
patch content has been fabricated or vendored.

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
output pattern, and the validation log path. SUSFS is a formal project target
but currently has neither a production patch pin nor candidate.
`scripts/verify_dependencies.sh` validates the LineageOS release selection and
refuses incomplete verified pins. The formal build gate remains
`build_enabled=false` because SUSFS is still blocked.

`scripts/prepare_kernel_sources.sh` exits before source operations while the
build gate is false. Once dependencies are verified and the gate is explicitly
enabled, it fetches locked revisions outside the repository, validates the
compiler digest/version, applies SUSFS through the dedicated helper, and
integrates the pinned builtin SukiSU source. It does not configure a final
`.config`, compile, package, or flash.

ShellCheck and actionlint were unavailable in the current environment. Shell
syntax, JSON, dependency preflight, and Git whitespace checks are run
separately. No SUSFS patch or kernel compilation test is claimed; the Clang
runtime check is limited to the recorded `clang --version` run above.
