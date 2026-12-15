# OnePlus Ace 3: LineageOS 24 / SukiSU-Nova / SUSFS Kernel

[English](#english) | [简体中文](#简体中文)

---

## English

[简体中文](#简体中文)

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

---

## 简体中文

[返回 English](#english)

本项目是面向一加 Ace 3（PJE110 / astonc）的第三方内核构建项目。

项目基于 LineageOS 24.0 的 SM8550 内核源码，集成 SukiSU-Nova
`builtin-new` 和 SUSFS v2.4.0，使用 GitHub Actions 实现自动化编译，
并通过 AnyKernel3 打包为可刷入 ZIP。

项目采用固定版本的上游源码和依赖，以提高构建过程的可重复性，
并方便后续维护和更新。

### 项目特性

- 基于 Linux 5.15.227 内核。
- 基于 LineageOS 24.0 内核源码。
- 集成 SukiSU-Nova `builtin-new`。
- 集成 SUSFS v2.4.0。
- 支持可选 KPM 编译配置。
- 提供 Standard 和 KPM 两种构建版本。
- 使用 GitHub Actions 自动化编译。
- 使用固定版本的上游源码和依赖。
- 使用 AnyKernel3 打包为刷入 ZIP。
- 自动保留构建日志、配置文件、依赖信息和 SHA-256 校验文件。

### 项目状态

- [x] 内核源码及依赖版本锁定。
- [x] SukiSU-Nova 集成。
- [x] SUSFS v2.4.0 集成。
- [x] GitHub Actions 自动构建流程。
- [x] AnyKernel3 打包。
- [x] Standard 版本构建成功。
- [x] KPM 版本构建成功。
- [x] v2.4.0 正式发布。

最新版本：

[v2.4.0-5.15.227](https://github.com/qwc2009/OnePlus-Ace3-LineageOS24-SukiSU-SUSFS/releases/tag/v2.4.0-5.15.227)

### 构建版本

| 版本 | 说明 |
|---|---|
| Standard | SukiSU-Nova + SUSFS |
| KPM | SukiSU-Nova + SUSFS + KPM 编译选项 |

Standard 版本不启用 KPM 编译选项。

KPM 版本在编译时启用 `CONFIG_KPM=y`，并生成独立的 AnyKernel3 安装包。

注意：KPM 版本成功编译并不代表已经完成设备端兼容性验证。

### 如何下载

前往 GitHub Releases 页面：

[下载内核 Releases](https://github.com/qwc2009/OnePlus-Ace3-LineageOS24-SukiSU-SUSFS/releases)

选择需要的版本：

- Standard：适合不需要 KPM 编译选项的用户。
- KPM：启用了 KPM 编译选项，需要自行确认设备端兼容性。

下载前请检查版本名称和对应的 ZIP 文件。

### 如何自行构建

本项目通过 GitHub Actions 手动触发正式构建。

操作步骤：

1. 打开 GitHub 仓库。
2. 进入 Actions 页面。
3. 选择 `OnePlus Ace 3 kernel build` 工作流。
4. 点击 Run workflow。
5. 在 `confirm_build` 中输入 `BUILD`。
6. 根据需求选择 `enable_kpm`。
7. 启动构建并等待完成。
8. 在构建结果中下载生成的文件。

构建参数：

| 参数 | 设置 | 说明 |
|---|---|---|
| `confirm_build` | `BUILD` | 正式构建确认 |
| `enable_kpm` | `false` | Standard 版本 |
| `enable_kpm` | `true` | KPM 版本 |

构建完成后，工作流会上传 ZIP、内核 Image、`.config`、
构建日志、依赖元数据和 `SHA256SUMS`。

### 依赖与源码

项目使用固定版本的上游依赖：

- 内核源码：LineageOS SM8550。
- 设备源码：LineageOS astonc。
- Root 方案：SukiSU-Nova `builtin-new`。
- 文件系统隐藏方案：SUSFS v2.4.0。
- 编译工具链：Clang `clang-r596125`。
- 安装包框架：AnyKernel3。

具体 Commit 和 SHA-256 信息请查看上方英文部分的 Locked dependencies。

### 刷入说明

目标设备：

- OnePlus Ace 3。
- 型号：PJE110。
- 设备代号：`astonc`。

安装包针对 `boot` 分区。

打包流程不会修改：

- `init_boot`
- `vendor_boot`
- `dtbo`

刷入前请注意：

1. 确认设备型号为一加 Ace 3 PJE110。
2. 确认当前 ROM 与内核目标环境匹配。
3. 提前备份重要数据。
4. 备份原始 boot 镜像，确保能够恢复。
5. 确认下载的是正确的 Standard 或 KPM 版本。
6. 准备好必要的救砖和恢复方案。

CI 构建成功不代表所有设备配置都已经通过实际测试。
KPM 版本尤其需要单独验证设备端兼容性。

刷入第三方内核存在风险，请自行评估并承担相关责任。

### 项目文档

项目还提供了源码审计、依赖调查、上游版本跟踪和构建流程设计文档。

英文部分保留了原始文档入口，可以直接通过对应链接查看详细资料。

### 免责声明

本项目仅供学习、研究和开发使用。

修改内核、Root 方案和文件系统相关功能可能影响系统稳定性、
安全性及设备兼容性。

请在充分了解风险后再进行操作。

### 项目维护者

维护者：[qwc2009](https://github.com/qwc2009)

项目仓库：

https://github.com/qwc2009/OnePlus-Ace3-LineageOS24-SukiSU-SUSFS

[返回 English](#english)
