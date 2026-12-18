# B760M Tahoe Kit

精粤 B760M GAMING WIFI V1.0 · i5-12600KF · RTX 5060 · Intel AX201 · macOS Tahoe 26.7.4 (25G429)

把这台参考机的 1401、OpenCore、显卡与无线配置复现成三套可独立校验的 EFI。工具在本地生成新身份，保留原机的驱动版本和加载顺序。**当前参考机写入的是 03，首次试用请从 01 开始。**

**[下载完整工具包 1.1.0](https://github.com/superman2003/b760m-12600kf-rtx5060-tahoe/releases/download/v1.1.0/B760M-Tahoe-Kit-1.1.0.zip)** · [全部附件与校验值](https://github.com/superman2003/b760m-12600kf-rtx5060-tahoe/releases/latest) · [使用与回退](docs/guide.md) · [硬件清单](docs/hardware.md) · [English](docs/english.md)

**已装 03，Wi-Fi 能打开但列表全空？** 可以[单独下载 WiFi.command](https://github.com/superman2003/b760m-12600kf-rtx5060-tahoe/releases/download/v1.1.0/WiFi.command)，无需重装 EFI。进入 macOS 后按[离线恢复指南](docs/wifi-recovery.md)检查并重启一次无线电。1.1.0 的三套 EFI 和驱动与 1.0.0 相同。

> **先读风险。** 这是非商业硬件实验项目。配置继承参考机的 DEBUG 引导、降低的系统完整性与启动安全配置和未签名扩展。请勿在生产机或有敏感数据的机器上直接使用。Apple 的 [Tahoe 许可](https://www.apple.com/legal/sla/docs/macOSTahoe.pdf) 限制 macOS 在 Apple 品牌设备上使用。请先确认使用环境、设备和各组件的授权。项目不提供 macOS 安装镜像。

## 下载后怎么用

解压发行包，预留至少 3 GiB 空间。Windows x64 双击 **Start-Windows.cmd**。Intel Mac 和 Linux x64 可在解压目录运行 `./tahoe-kit-mac -interactive` 或 `./tahoe-kit-linux -interactive`。自编译程序未签名，系统若阻止运行，可改用下方的源码构建路径。

1. 选 **1 完整版**。需要本地代理时再选 **2**，仅当次使用 `127.0.0.1:7890`。没有代理就选默认网络。
2. 在身份提示处按回车生成本机新标识。已有自己的同机型配置，可指定原 XML 文件。三套输出共用同一身份。
3. 确认许可与风险后输入 `YES`。等待三次 PASS，打开新生成的 `Output-日期-时间/START-HERE.txt`。**勿公开生成的 Output 文件夹。**

完整版锁定约 876 MiB 依赖，基础版约 313 MiB。发行 ZIP 已内含约 32 MiB 的 03 无线二进制与对应源码。其余内容首次运行时从下表所列上游取得，已校验的文件可离线复用。生成器不会更改本机 EFI、分区、时钟、代理或启动顺序。1401 原厂软件和辅助脚本仅提取，均不自动运行。

| 套件内容 | 具体版本与位置 |
|---|---|
| 官方 1401 | Windows 3.4.1 及签名，Mac 3.4.1 配套工具。见 `Tools/` 和 `NullMoth/` |
| 引导与主板 | OpenCore 1.0.9 DEBUG，6 张 SSDT 及 [ASL 源码](acpi-source/)，VirtualSMC 1.3.9-nm29 |
| 显卡与音频 | NullMoth NVIDIA 3.4.1，内含 NMXAudio。完整版获取 NVIDIA 620.70.06 固件来源包 |
| 无线与蓝牙 | 三种配置和 [PR #176 构建说明](docs/wireless-source.md)，保留原始 01 组合用于回退 |
| 实测工具 | [只读无线检查](extras/Check-03.command)、[原生 Wi-Fi 恢复](extras/WiFi.command)、[Tahoe Memory Lab 1.2.0](extras/Tahoe-Memory-Lab/) 与 Windows 参照工具 |
| 开发资料 | 完整版的 `Sources/` 和下方固定源码子模块，含对应的无线构建脚本 |

## 选哪个 EFI

| 目录 | 无线方式 | 验证边界 |
|---|---|---|
| `Profiles/01-HeliPort` | itlwm 2.3.0 + HeliPort 1.5.0 | 参考机先前能启动的组合 |
| `Profiles/02-Native-WiFi` | 原生 Wi-Fi 菜单试用，保留原蓝牙组合 | 只作对照 |
| `Profiles/03-AX201-25G429-PR176` | 本机编译的 ForbiddenItlwm + BTLEAdvFixup | 参考机已启动，曾出现无线列表全空。长期稳定性、AirDrop 与 AirPlay 需分别验证 |

每次只用一套，不要叠加。已有自己的完整备份与独立启动路径后，先用单独测试介质。不要覆盖 Windows 引导。01 是参考机的基线配置，不能代替另一台机器原有的备份。请在更新系统前阅读 [兼容性说明](docs/hardware.md)。

### 复现检查

三套公开模板分别生成 116、118、120 个文件。已排除一份带有真实身份的历史 plist 和一个 macOS 旁文件。对照参考机原包，除四项新生成的身份值外，三套 plist 的其他字段逐项相同，所有保留的非配置文件均逐一核实 SHA-256。六张 SSDT 从 ASL 重编译后与原件一致。通过文件检查不代表通过启动或硬件功能测试。

## 源码与开发

```sh
git clone --recurse-submodules https://github.com/superman2003/b760m-12600kf-rtx5060-tahoe.git
cd b760m-12600kf-rtx5060-tahoe
go test .
go build -trimpath -buildvcs=false -o tahoe-kit .
./tahoe-kit -interactive
```

生成器只依赖 Go 标准库，使用 Go 1.23 或更新版本。Windows 构建时将输出名换成 `tahoe-kit.exe`。不需要看上游源码时，可用普通 clone，工具会独立获取所需依赖。固定项目见 [1401](upstream/1401)、[NVIDIA 驱动](upstream/nvidia-macos-driver)、[OpenCorePkg](upstream/OpenCorePkg)、[ForbiddenItlwm](upstream/ForbiddenItlwm) 与 [MacKernelSDK](upstream/MacKernelSDK)。

- [组件地址、版本和完整散列](assets/sources.json) · [EFI 逐文件映射](assets/files.json)
- [构建、校验和离线复现](docs/build.md) · [第三方许可与来源](THIRD_PARTY.md)
- [公开问题反馈](https://github.com/superman2003/b760m-12600kf-rtx5060-tahoe/issues) 请只提供机型、构建号、方案编号和已脱敏的错误描述。不要提交 EFI、硬件身份、设备路径、磁盘标识、个人应用数据或原始系统日志。

原创工具采用 MIT。1401 和显卡栈的部分源码采用 PolyForm Noncommercial。其他项目按各自条款提供，本套件不能整体按 MIT 商用。
