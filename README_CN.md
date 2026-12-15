# OnePlus Ace 3: LineageOS 24 / SukiSU-Nova / SUSFS Kernel

[English](README.md)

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
