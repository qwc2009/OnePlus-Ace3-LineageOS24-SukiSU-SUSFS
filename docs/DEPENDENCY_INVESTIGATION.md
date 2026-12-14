# SUSFS and Clang Dependency Investigation

Investigation date: 2026-12-14
Repository HEAD at start: `d970adeb0ac070b735f389969e6834b49a880956`

No dependency was promoted to `verified`. No kernel tree was cloned, no patch
was applied, no compiler binary was downloaded, and no compilation or flashing
was performed.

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

The web retrieval attempt also failed DNS resolution. No official ref, patch
commit, patch path, or patch bytes could therefore be authenticated. GitHub
search exposed third-party mirrors, but none was substituted for the official
upstream.

Because there is no authenticated patch file, neither `git apply --check` nor
actual application/conflict analysis was run against kernel commit
`5d280e265c5e2f65ada832b386952b5f38d02c92`. The touched-file applicability
check is also outstanding. The SUSFS lock remains `blocked` with patch commit,
path, digest, validated kernel, and validation log unset.

## AOSP Clang

### Confirmed LineageOS manifest and Soong settings

- LineageOS manifest branch `lineage-24.0` is at commit
  `8f999e214b9134cad51f34ff78ac62cb9c1db8a1`; its `default.xml` blob is
  `ae0c9ccab5b27ddbfb3ba87fccef0c2cad8960f6`
  ([manifest source](https://github.com/LineageOS/android/blob/8f999e214b9134cad51f34ff78ac62cb9c1db8a1/default.xml#L8-L17),
  [Clang project entry](https://github.com/LineageOS/android/blob/8f999e214b9134cad51f34ff78ac62cb9c1db8a1/default.xml#L875)).
- The manifest declares project path
  `prebuilts/clang/host/linux-x86`, remote `aosp`, and inherits the AOSP remote
  revision `refs/tags/android-17.0.0_r1`.
- The LineageOS Soong branch is at
  `e25cd8c9937ec7a739a209a310986064d4785dce`; `cc/config/global.go` sets the
  platform Soong default to `clang-r584948`
  ([source](https://github.com/LineageOS/android_build_soong/blob/e25cd8c9937ec7a739a209a310986064d4785dce/cc/config/global.go#L432-L438)).
- In the exact locked kernel commit
  `5d280e265c5e2f65ada832b386952b5f38d02c92`,
  [`build.config.constants`](https://github.com/LineageOS/android_kernel_oneplus_sm8550/blob/5d280e265c5e2f65ada832b386952b5f38d02c92/build.config.constants#L1-L2)
  sets `BRANCH=android13-5.15` and `CLANG_VERSION=r450784e`.
  [`build.config.common`](https://github.com/LineageOS/android_kernel_oneplus_sm8550/blob/5d280e265c5e2f65ada832b386952b5f38d02c92/build.config.common#L1-L8)
  forms `CLANG_PREBUILT_BIN` as
  `prebuilts/clang/host/linux-x86/clang-${CLANG_VERSION}/bin`.
- The pinned SM8550 common device `BoardConfig` did not show a
  `TARGET_KERNEL_CLANG_VERSION` override in the inspected kernel settings.

Thus `clang-r584948` is verified as the **Soong platform default**, but it is
not established as the compiler selected by the kernel's own build config.
The kernel build config names `r450784e`. This conflict must be resolved from
the actual intended kernel build invocation; the lock deliberately does not
silently choose one.

### Official toolchain access and missing evidence

The official project URL from the manifest is
[`platform/prebuilts/clang/host/linux-x86`](https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86).
The official AOSP remote was unreachable:

```text
$ git ls-remote https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86 refs/tags/android-17.0.0_r1
fatal: unable to access 'https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86/': Could not resolve host: android.googlesource.com
```

The Gitiles web retrieval attempt failed with
`WebFetchBlockedUrlError: failed to lookup address information`.

The official manifest's tag is a ref name, not the requested project commit
SHA. No commit SHA was inferred from the tag name, no third-party mirror was
used to claim official provenance, and no prebuilt binary was obtained.
Consequently, the exact project commit, resolved binary path, SHA-256, and
Ubuntu `clang --version` output remain unverified. The Clang lock remains
`blocked`.

## Lock and script behavior

`locks/dependencies.json` records confirmed source metadata while leaving
unconfirmed fields explicitly `null`. `scripts/verify_dependencies.sh` now
requires complete commit/path/digest/version/evidence fields before accepting
either dependency as `verified`; blocked dependencies must retain a reason and
must not contain partial patch or binary pins. The formal build gate remains
`build_enabled=false`.

`scripts/prepare_kernel_sources.sh` exits before source operations while the
build gate is false. Once reviewed dependencies are verified, it rechecks the
locks, fetches exact commits outside the repository, verifies patch/binary
digests and compiler version output, then applies the SUSFS patch and performs
the builtin source integration. It does not compile.

ShellCheck was not installed in the current environment. Shell syntax, JSON,
dependency preflight, and actionlint are checked separately; no actual patch or
toolchain runtime test can be claimed from this investigation.
