# 使用、校验与回退

## 1. 选择入口

下载 [Releases](https://github.com/superman2003/b760m-12600kf-rtx5060-tahoe/releases/latest) 中的 `B760M-Tahoe-Kit-1.1.0.zip`，解压到有写权限的新文件夹，建议预留 3 GiB。请不要直接在压缩包预览窗口中启动。

已装 03 并遇到 Wi-Fi 搜不到网络时，可直接使用压缩包内的 `extras/WiFi.command`。参阅[离线恢复和撤销步骤](wifi-recovery.md)，无需运行生成器。若已生成 Output，两支无线脚本也在该输出目录的顶层。

| 当前系统 | 启动方式 |
|---|---|
| Windows x64 | 双击 `Start-Windows.cmd`，或从终端运行 `.\tahoe-kit.exe -interactive` |
| Intel Mac | 在终端切换到解压目录，运行 `./tahoe-kit-mac -interactive` |
| Linux x86_64 | 在解压目录运行 `./tahoe-kit-linux -interactive` |

生成器由本项目编译，没有厂商证书签名或 Apple 公证。如果系统阻止运行，请自行审阅源码后从源码构建。不要关闭系统防护。预编译包只面向 x86_64，物理目标为文档所列参考硬件。

## 2. 首次生成

1. 选择 **1 完整版** 或 **2 基础版**。两者均含三个 EFI、1401 Windows 端、1401 Mac 端、3.4.1 驱动包、HeliPort、配套检测工具及内存工具。完整版增加 NVIDIA 固件来源包及固定的源码和构建依赖。
2. 选择 **1 默认网络**，或在本机已有相应 HTTP 代理时选择 **2 本机 7890**。选 **3 离线** 时只检查解压目录下的 Cache。全部文件约 876 MiB，基础版约 313 MiB，其中约 32 MiB 的无线源码与扩展包已随发行版提供。可复用同名且散列正确的文件。
3. 首次使用在身份提示处按回车。已有配置时可输入自己机器的 `MacPro7,1` XML `config.plist` 路径。只读四个标识字段，不导入旧驱动、参数、账户或密码。路径包含空格时可用引号包住。不要使用他人标识。
4. 阅读授权和风险后输入 `YES`。等待全部三行 PASS。若失败请先看最后一个错误，不要复制半成品。目标目录存在时不会覆盖。再次生成时如需保持身份，传入上次自己的配置。
5. 核对 `Output-日期-时间` 下的 `START-HERE.txt` 与 `Profiles`。优先试 01。三套配置不能混合。请勿公开任何 Output 目录。

## 3. 命令行

Windows PowerShell 的批处理示例，使用前请先读第三方许可。

```powershell
.\tahoe-kit.exe -full -proxy7890 -accept -out '.\My-First-Build'
.\tahoe-kit.exe -verify '.\My-First-Build'
.\tahoe-kit.exe -offline -full -accept -reuse '.\My-First-Build\Profiles\01-HeliPort\EFI\OC\config.plist' -out '.\My-Second-Build'
```

macOS 和 Linux 分别使用 `./tahoe-kit-mac`、`./tahoe-kit-linux`，参数相同。`-cache` 可以指定已有缓存目录；`-accept` 表示已阅读并接受适用的许可和测试风险。不要在身份参数里填写账号、密码或序列号。

`-verify` 从锁定清单重新检查所有 EFI 文件、三套身份和每套的配置模板，再调用已核对的同平台 ocvalidate。请在生成时的系统上验证。对生成后的手动修改会报告差异。若想核验整个输出，在输出目录用 `shasum -a 256 -c SHA256SUMS.txt` 或 `sha256sum -c SHA256SUMS.txt`。这份清单只用于自己本地保存的原始输出。

## 4. 独立试用与回退

先保存原机 EFI 到另一处可访问的磁盘，并验证原系统可独立启动。建议使用独立的、已有空白 FAT32 分区的测试介质。不要覆盖现有 EFI。将选中方案里的整个 EFI 文件夹放到测试介质根目录。路径应直接是 `EFI/BOOT/BOOTx64.efi`。通过主板的一次性启动菜单选择测试介质，保留原启动顺序。若测试失败，关机、移除测试介质，从原引导启动。

如果当前机器没有独立可用的恢复入口，请只做离线生成与验证。没有提供写入内置 EFI 的通用脚本。不同机器的分区布局和 GUID 不同。不要照搬网上的盘号，勿格式化存有数据的分区。原机专用的 Windows 分区写入与回退脚本未纳入发布。

测试 01 时准备 HeliPort。测试 02 或 03 时退出 HeliPort，但保留应用以便回退。测试 03 建议使用有线键鼠，并准备备用网络。请先看 [无线源码与版本说明](wireless-source.md)。确认 Wi-Fi、声音和蓝牙工作后，测试两端各收发一张图片、手机投到 Mac、Mac 投到电视以及睡眠唤醒。可用以下命令测试，不会自动发文件、发起投屏或更改系统配置。

```sh
/bin/sh Check-03.command --offline
/bin/sh Check-03.command --network
```

`--network` 额外通过无线接口请求苹果连通性页面，短时观察局域网 AirPlay 广播。不输出密码、账号、设备名或地址。通过检测不能替代真实双向传输。

## 5. 常见问题

| 情况 | 处理 |
|---|---|
| 03 能打开 Wi-Fi 但网络列表为空 | 退出 HeliPort，先检查[无线接口、扫描计数及网络位置](wifi-recovery.md)。原配置正常时无需操作 |
| 代理不可用 | 取消 7890 选项，或确认本地 HTTP 代理端口。该参数仅对生成器这次进程有效 |
| 下载超时 | 在同一缓存目录重试；服务器允许范围请求时从已有 `.part` 接着传 |
| 缓存散列不符合 | 将有问题的文件移出 Cache，按 [sources.json](../assets/sources.json) 的发行地址与校验值重取。勿关闭校验 |
| GitHub 自动源码压缩包发生变化 | 使用清单记录的原始字节，或等待维护者核实更新。内容名相同没有校验意义 |
| 没有系统安装盘 | 本仓库不包含 macOS 安装器、恢复镜像或 Apple 系统文件。请按自己的合法授权处理 |
| 想使用 1401 图形界面 | 解压 `Tools/1401-Windows-3.4.1.zip` 后阅读上游说明。若使用其制盘功能，目标设备可能被清空 |
| 更新显卡驱动后出现异常 | 原 EFI 不能卸载已装的系统级软件。按 [同版本驱动文档](https://github.com/nullmoth/nvidia-macos-driver/blob/v3.4.1/README.md) 做恢复 |
| 关心内存 | 进入 `Tahoe-Memory-Lab`，用 `/bin/bash start.command --once` 做只读采样，再读该目录的说明 |
