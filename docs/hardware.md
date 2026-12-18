# 参考机与兼容性

本文列出配置所依据的公开规格。相同型号仍可能有不同的 BIOS、USB 路径、板载网卡和音频连线。请以自己的实际设备为准。

| 部件 | 参考值 | 说明 |
|---|---|---|
| 主板 | 精粤 JGINYUE B760M GAMING WIFI V1.0 | AMI B760VDK01，固件日期 2025-01-16 |
| CPU | Intel Core i5-12600KF | 10 核 16 线程，6P + 4E，无可用核显 |
| 内存 | 七彩虹 16 GiB × 2，DDR4-3200 | 共 32 GiB |
| GPU | NVIDIA GeForce RTX 5060，8 GB 级 | PCI 10DE:2D05，NullMoth 3.4.1 |
| 显示 | 2560 × 1440，180 Hz | Windows 的实际显示模式。未宣称 macOS 同样达到 180 Hz |
| 声卡 | Realtek ALC897 | HDA 10EC:0897。参考机后置线路输出有过成功记录，其他接口请逐项测试 |
| 有线 | Realtek PCIe GbE | PCI 10EC:8168，RealtekRTL8111 2.4.2 |
| 无线 | Intel Wi-Fi 6 AX201 160MHz | PCI 8086:7A70，子系统 8086:0070 |
| 蓝牙 | Intel Wireless Bluetooth | USB 8087:0026 |
| 存储 | macOS 所在 NVMe 约 512 GB，APFS 容器约 128 GiB | Windows 的引导位于另一块物理磁盘。容量与盘号不写入模板 |
| 目标系统 | macOS Tahoe 26.7.4（25G429） | Darwin 25.6.0，x86_64。配置使用 MacPro7,1 机型定义 |
| 引导 | OpenCore 1.0.9 DEBUG | 6d8490d，配套 ocvalidate。调试版可生成设备信息日志，勿公开原始日志 |
| 生成链 | 1401 v3.4.1，NullMoth NVIDIA 3.4.1 | 配套 NVIDIA 620.70.06 固件来源包 |
| 传感器 | VirtualSMC、SMCProcessor、SMCSuperIO | 三者均使用 NullMoth 1.3.9-nm29 构建，不混用普通 1.3.9 |

## 三套无线方案

| 路径 | 启用的无线组合 | 使用方式与验证范围 |
|---|---|---|
| 01-HeliPort | itlwm 2.3.0、IntelBTPatcher、IntelBluetoothFirmware、BlueToolFixup | 上一套可启动的参考配置。无线通过 HeliPort 1.5.0 管理，macOS 记录为 Ethernet |
| 02-Native-WiFi | ForbiddenItlwm 0.7.0-beta.4，保留 01 蓝牙组合 | 仅试用原生菜单，未启用实验性蓝牙增强 |
| 03-AX201-25G429-PR176 | ForbiddenItlwm 与 BTLEAdvFixup 均使用 PR #176 本机构建，保留 IntelBluetoothFirmware、BlueToolFixup | 参考机已启动 macOS，曾出现 [Wi-Fi 打开后列表全空](wifi-recovery.md)。连接稳定性、双向隔空投送、隔空播放和睡眠唤醒仍需分别验证 |

02 和 03 都保留旧驱动文件，但只启用一套 Intel 无线驱动。03 中 IntelBTPatcher 已停用。实验版蓝牙插件与该补丁不能同时加载。03 的两个实验性扩展最小和最大内核版本都限制为 25.6.0。相同的 macOS 版本号可能有不同构建号，升级前请重新确认。

## 哪些地方必须自己核对

- **ACPI**　六张 SSDT 与此 BIOS 导出的设备命名有关。请核对 LPCB、CPU、SMBus、USB、RTC 等路径。与其他主板的固件表混用存在开机失败风险。
- **USB**　本配置使用 USBToolBox 与 UTBDefault。需要按实际主板映射 USB，特别要确认内置蓝牙所在端口。没有发布针对其他主板的通用映射。
- **声音**　驱动包内有 NMXAudio。参考配置里的 NMHDA 条目保持停用；不能据此断言音频所有端口可用。使用 1401 的音频功能前备份当前状态。
- **显示**　显卡加速涉及 macOS 系统卷上的配套软件。只复制 EFI 不会安装 Metal 驱动。官方更新可能改变兼容性。请参照 [3.4.1 原版说明](https://github.com/nullmoth/nvidia-macos-driver/blob/v3.4.1/README.md)。
- **双系统**　保留独立的 Windows Boot Manager 入口。切换系统前后核实本地时间、联网和蓝牙。生成器不会修改系统时间、时区、硬件时钟、网络栈、引导次序或固件。

本机记录仅说明这一台参考机的材料来源和实测范围。请勿把它当成同型号机器的兼容保证。
