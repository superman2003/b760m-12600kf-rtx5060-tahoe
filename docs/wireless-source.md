# AX201 无线扩展的来源与重建

本项目的 03 使用在本机编译的两个 x86_64 扩展。它们基于 [ForbiddenItlwm PR 176](https://github.com/retropineaple/ForbiddenItlwm/pull/176) 的提交 [c40c92b3](https://github.com/retropineaple/ForbiddenItlwm/tree/c40c92b3bd3f4d0c8ff050259233b413d5ace6f6)。原有版本字段未更名，所以必须核对文件散列。不要拿普通 beta.4 替代 03。

| 对象 | 版本与范围 | 执行文件 SHA-256 |
|---|---|---|
| ForbiddenItlwm | 0.7.0-beta.4 + PR 176 | `87da0b4d560b4ff0549deb1a2281a22a218232d2f3eebc6fdf77d0fec806b18a` |
| BTLEAdvFixup | 0.9.13 + PR 176 | `c30a2dca4ccac192b9227502248419bffcfbf6067cdbb5fe8da9133ea6895b02` |

发行附件 `AX201-25G429-PR176-source-and-kexts.zip` 同时提供编译产物、对应提交的完整源码归档、编译脚本和许可。Wi-Fi 主体遵循 GPL-2.0，部分文件保留 ISC/BSD 通知。蓝牙插件遵循 GPL-3.0-only，Intel 固件有独立的二进制分发许可。不得将整包重新标为 MIT。

## 从源码构建

需要 Intel macOS 的 Apple 命令行开发工具、Python 3，以及本项目锁定的 [MacKernelSDK](https://github.com/acidanthera/MacKernelSDK/tree/3f750085caa17ec3a7880f11c11bf4f48cd6a164) 和 [Lilu 1.7.2 DEBUG 开发包](https://github.com/acidanthera/Lilu/releases/tag/1.7.2)。这些仅用于编译。运行时用的是 Lilu 1.7.3。参考机使用 Apple 命令行工具 26.6 和 Apple clang 21.0.0。不同工具链、绝对路径和时间戳均可能改变产物散列。

1. 解压附件的 `source/ForbiddenItlwm-c40c92b3bd3f4d0c8ff050259233b413d5ace6f6.zip`。也可从上方固定提交获取相同源码。
2. 在源码根目录放入 `MacKernelSDK`，在另一目录 `../headers` 中放置该 SDK 的副本及完整的 `Lilu.kext` DEBUG 版本。检查 Lilu 的 `Contents/Resources` 中确有 SDK 头文件。
3. 进入无线源码根目录运行上游脚本。完整参数以 `docs/INSTALL.md` 与 `tools/` 为准。

```sh
python3 tools/build.py --target tahoe --out build
python3 tools/build_btleadv.py --target tahoe --tree ../headers --out build/btleadv
```

重新编译仅供开发和验证。套件始终要求锁定的构建产物，未知版本不会自动混用。03 在配置中限定 Darwin 25.6.0，目标构建 25G429。两个扩展均为未签名的实验版本。已在参考机确认引导和驱动注入，遇到过[无线扫描失败](wifi-recovery.md)。连接稳定性、睡眠唤醒、隔空投送和隔空播放仍需分别验证。

Wi-Fi 扩展与旧 itlwm 互斥，BTLEAdvFixup 与 IntelBTPatcher 互斥。不要改变驱动组合来跳过构建检查。涉及 macOS 更新时，先用 01 恢复并确认可以正常启动，再按上游对应版本的说明操作。
