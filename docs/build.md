# 构建和校验

## 目录与数据流

- `assets/sources.json` 锁定 27 个依赖的 URL、字节长度和 SHA-256。base 用于所有方案，firmware 与 source 由完整版额外获取。
- `assets/files.json` 记录每个输出的相对路径、取自哪份压缩包、嵌套条目、散列和适用方案。比如 1401 原始包内还有 tar.gz 和 Mac ZIP。只读取清单指定的条目。
- `assets/acpi/` 是已核验的 6 张 AML。`acpi-source/` 是从本机表还原的可读 ASL。使用 1401 3.4.1 中 iASL 20260408 编译，逐个得到相同的表与校验和。其他 BIOS 请按实际 ACPI 重做。
- `assets/profiles/` 只有不可直接使用的模板。模板身份标记在本机替换成新的序列号、主板序列号、ROM 和 UUID，或沿用你自己的同机型标识。
- `upstream/` 是 5 个 Git 子模块。GitHub 默认的 Source code ZIP 不会展开它们。可用 `git submodule update --init --recursive` 拉取。按发布版锁定的构建流程不依赖本地子模块。
- `extras/` 是输出附带的说明、无线检测、[Wi-Fi 恢复](wifi-recovery.md)与内存工具。生成器不会执行它们。发行 ZIP 中也直接提供两份无线脚本。

## 构建生成器

使用 Go 1.23+。发布环境使用 Go 1.25.6，启用 `-trimpath`，禁用 CGO 和 VCS 本地路径写入。

```sh
go test -count=1 .
go vet .
python3 tests/wifi_test.py
CGO_ENABLED=0 go build -trimpath -buildvcs=false -ldflags="-s -w -buildid=" -o tahoe-kit .
```

无线构建包继续使用 1.0.0 时锁定的下载地址和散列。1.1.0 也附带了相同的 `AX201-25G429-PR176-source-and-kexts.zip`，可手动放进 Cache，文件名不要修改。普通启动仅在交互确认后下载。程序不运行驱动、1401、macOS 安装器或其他系统安装脚本。它会运行与目标 OpenCore 包一起提供、按散列核验的本机 macserial 和 ocvalidate。

## 重打发行包

```sh
python3 tools/build_release.py --wireless /path/to/AX201-25G429-PR176-source-and-kexts.zip --out dist
```

重打包需要 Python 3.9+ 与 Go。脚本跨平台构建三份 x86_64 程序，并带上无线附件、说明和许可。无需本机真实 EFI 或身份。自行构建的第三方扩展若有一个字节发生变化，均需重新审核并更新锁定值。不要直接删除 SHA-256 检查。03 扩展的开发版本见 [构建说明](wireless-source.md)。

## 从 ASL 复核六张表

在 Windows 上完成一次构建后，解压 `Tools/1401-Windows-3.4.1.zip`。使用其中 `1401/engine/app/upstream/OpCore-Simplify/Scripts/iasl.exe`，在仓库根目录执行以下命令。请把第一行改成自己的实际路径。

```powershell
$compiler = '.\1401\engine\app\upstream\OpCore-Simplify\Scripts\iasl.exe'
$lab = Join-Path $env:TEMP ('acpi-check-' + [guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory -Path $lab)
foreach ($source in Get-ChildItem -LiteralPath 'acpi-source' -Filter '*.dsl') {
    $out = Join-Path $lab $source.BaseName
    & $compiler -p $out $source.FullName
    if ($LASTEXITCODE -ne 0) { throw $source.Name }
    $ref = Join-Path 'assets/acpi' ($source.BaseName + '.aml')
    if ((Get-FileHash ($out + '.aml')).Hash -ne (Get-FileHash $ref).Hash) { throw $source.Name }
}
```

## 发布前验证

1. 启用空缓存构建，再用同一缓存 `-offline` 构建第二个新目录。按模板核验每套 EFI 的散列与 ocvalidate 结果。
2. 同一批的三份身份必须一致。没有传入 `-reuse` 的两次独立构建应有不同身份。不要在终端回显这些值。
3. 用 `-verify` 检查原始输出，再在临时副本里改动一个文件，验证失败分支。不要对正在使用的 EFI 做破坏性测试。
4. 仓库根目录的 `go test .` 覆盖断点续传、错误缓存、越界路径、模板读回与避免覆盖。公开工作流以手动触发方式验证生成器，不写入测试主机的启动分区。
5. `python3 tests/wifi_test.py` 使用 Bash 与模拟的 macOS 命令在临时目录中运行 46 个场景，覆盖已联网跳过、中断恢复、位置切换和报告隐私。Windows 可使用 Git Bash 与 `python -X utf8 tests/wifi_test.py`。这些测试无法验证实际无线信号和固件。

网络只使用 HTTPS 和系统证书校验。默认遵循 HTTP(S) 代理环境变量，`-proxy7890` 临时优先使用回环地址。标准下载重试时复用已校验文件，服务器未返回可靠的范围响应时重新请求完整文件。为保证机器状态可复查，任何匹配失败的成品缓存都要先移走再重新获取。
