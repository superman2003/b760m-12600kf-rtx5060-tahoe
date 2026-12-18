# 许可、来源与发布边界

本仓库是社区维护的机型复现项目。项目作者没有得到 Apple、Intel、NVIDIA、NullMoth 或其他上游的产品背书。许可按组件划分。仓库根部的 [MIT 许可](LICENSE) 仅适用于本项目原创的构建器、测试和文档。第三方软件、固件、源码和引用的生成材料保留各自条款。

## 主要组件

| 内容 | 固定来源 | 条款与处理 |
|---|---|---|
| 1401 Windows / Mac 3.4.1 | [1401 源码](https://github.com/nullmoth/1401/tree/3742afa2d7e4cd07334dcb7f82641ed33e2d46f4) · [Windows 发行包](https://github.com/nullmoth/1401/releases/tag/v3.4.1) | [PolyForm Noncommercial 1.0.0](licenses/1401-LICENSE.txt)，保留 [NOTICE](licenses/1401-NOTICE.md)。由下载者在本地获取原始包，不得商业使用 |
| NullMoth NVIDIA 3.4.1 | [驱动源码](https://github.com/nullmoth/nvidia-macos-driver/tree/f2ca179bedcfb96eeff35aec2947648a434850c2) · [发行版](https://github.com/nullmoth/nvidia-macos-driver/releases/tag/v3.4.1) | 核心部分 [PolyForm Noncommercial](licenses/NullMoth-GPU-LICENSE.txt)，着色器转换器 LGPL-3.0-or-later，Mesa 修改部分 MIT，其他见驱动包 licenses 目录。使用 1401 官方原包内的配套驱动 |
| ACPI 与 OpenCore 配置 | 本机由 1401 / OpCore-Simplify 生成，身份字段已替换。ACPI 提供源码化的 ASL 与 AML | 保留 [OpCore-Simplify BSD-3-Clause](licenses/OpCore-Simplify-LICENSE.txt) 与 1401 来源说明。上游适用的非商业条款继续适用 |
| OpenCorePkg 1.0.9 DEBUG | [源码](https://github.com/acidanthera/OpenCorePkg/tree/6d8490d3236ad27d5b39063e0ebb55a79272d7a4) · [Dortania 构建](https://github.com/dortania/build-repo/releases/tag/OpenCorePkg-6d8490d) | [OpenCore 许可](licenses/OpenCore-LICENSE.txt)。本地下载该构建，使用其中的引导程序、macserial 和 ocvalidate |
| Wi-Fi 与蓝牙 03 | [PR #176 固定源码](https://github.com/retropineaple/ForbiddenItlwm/tree/c40c92b3bd3f4d0c8ff050259233b413d5ace6f6) | [Wi-Fi GPL-2.0](licenses/WiFi-GPL-2.0.txt)、[蓝牙 GPL-3.0-only](licenses/BTLEAdvFixup-GPL-3.0.txt)、ISC/BSD 通知及 [Intel 固件许可](licenses/Intel-firmware-LICENSE.txt)。提供完全对应的源码和构建脚本，见 [重建说明](docs/wireless-source.md) |
| 01 与 02 无线组件 | [itlwm 2.3.0](https://github.com/DexterSLamb/itlwm/releases/tag/v2.3.0) · [HeliPort](https://github.com/OpenIntelWireless/HeliPort/releases/tag/v1.5.0) · [ForbiddenItlwm](https://github.com/retropineaple/ForbiddenItlwm/releases/tag/v0.7.0-beta.4) | 原项目及固件各自许可，均从上游获取 |
| 其他引导资源及扩展 | [逐文件清单](assets/files.json) · [来源与 SHA-256](assets/sources.json) | 包括 OcBinaryData、Lilu、VirtualSMC、USBToolBox、IntelBluetoothFirmware 等。由用户按各自授权向源站获取，不能推定为 MIT |
| 内存工具 | [Tahoe Memory Lab v1.2.0](https://github.com/superman2003/tahoe-memory-lab/tree/c78fec46384996fd63b86e09393a121573e28fda) | [MIT](extras/Tahoe-Memory-Lab/LICENSE)，仅纳入版本控制下的公共运行文件、测试和文档 |

Required Notice: Copyright (c) 2026 NullMoth Systems (https://nullmothsystems.com)

## 对应源代码

无线附件中 `source/` 存放完整的上游固定提交，内含驱动、BTLEAdvFixup、固件、编译与验证脚本及原始许可。构建工具链版本见 [无线说明](docs/wireless-source.md)。SDK 头文件和 Lilu 调试包的上游地址与摘要列在清单中。若再次分发无线二进制，请连同该源码、所有必需说明和相应授权一起提供。固件按原许可保持原样。

本项目生成器使用 Go 标准库，二进制分发时附 [Go 许可](licenses/Go-LICENSE.txt)。可从 [Go 官方下载页面](https://go.dev/dl/) 获取相同版本编译器。Windows、macOS 与 Linux 的程序由同一源码构建。

## 不能随本仓库共享的内容

- Apple 的系统安装程序、恢复映像和用户设备上的系统文件不包含在本项目中。[macOS Tahoe 许可协议](https://www.apple.com/legal/sla/docs/macOSTahoe.pdf) 限定 Apple 品牌设备，且限制再分发。硬件对照和文件验证不提供系统使用许可。
- NVIDIA 的固件来源包由完整版从 NVIDIA 站点下载，需遵守其原条款。上游提供下载链接并不意味着授予任意再分发权。
- 下载者应先确认自有硬件、使用目的与各项许可相符。完整套件面向非商业实验。请勿将它制作成出售的镜像或预装服务。
- 个人序列号、主板序列号、ROM、UUID、Windows 分区 GUID、实际恢复包、安装日志和用户账号数据不属于发布内容。
