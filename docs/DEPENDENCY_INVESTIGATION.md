# SUSFS and Clang Dependency Status

Investigation date: 2026-12-14
Repository HEAD at start of this configuration update:
`b601a8cea3008b361656ea9ee3143a4a37292e7c`

Neither dependency is promoted to `verified`. No kernel tree was cloned, no
patch was applied, no compiler binary was downloaded, and no compilation or
flashing was performed. `build_enabled` remains `false`.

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

### Official toolchain access and pending evidence

The official project URL from the manifest is
[`platform/prebuilts/clang/host/linux-x86`](https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86).
The official AOSP remote was unreachable:

```text
$ git ls-remote https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86 refs/tags/android-17.0.0_r1
fatal: unable to access 'https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86/': Could not resolve host: android.googlesource.com
```

A fresh check on 2026-12-14 returned the same DNS failure. The manifest tag
is a ref name, not the requested project Commit SHA. No SHA was inferred from
the tag name, no third-party mirror was treated as official, and no prebuilt
binary was obtained. The target version and expected path are recorded, but
the official project Commit SHA, binary SHA-256, and Ubuntu `clang --version`
output remain pending. The Clang dependency remains `blocked`.

## Lock and script behavior

`locks/dependencies.json` records the Clang target as `clang-r596125`, leaves
its unverified source Commit and binary SHA-256 as `null`, and keeps
`candidate_version` separate. SUSFS is a formal project target but currently
has neither a production patch pin nor candidate. `scripts/verify_dependencies.sh`
validates the LineageOS release selection and refuses incomplete verified pins.
The formal build gate remains `build_enabled=false`.

`scripts/prepare_kernel_sources.sh` exits before source operations while the
build gate is false. Once dependencies are verified and the gate is explicitly
enabled, it fetches locked revisions outside the repository, validates the
compiler digest/version, applies SUSFS through the dedicated helper, and
integrates the pinned builtin SukiSU source. It does not configure a final
`.config`, compile, package, or flash.

ShellCheck and actionlint were unavailable in the current environment. Shell
syntax, JSON, dependency preflight, and Git whitespace checks are run
separately. No actual patch or toolchain runtime test is claimed.
