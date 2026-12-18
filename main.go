// SPDX-License-Identifier: MIT
// Local-only builder for the documented Intel reference machine.
package main

import (
	"bufio"
	"bytes"
	"embed"
	"flag"
	"fmt"
	"io/fs"
	"os"
	"path/filepath"
	"runtime"
	"sort"
	"strings"
	"time"
)

//go:embed assets/acpi/*.aml assets/profiles/*.template.plist assets/files.json assets/sources.json extras licenses
var resources embed.FS

const version = "1.0.0"

var ids = map[string]string{"1": "01-HeliPort", "2": "02-Native-WiFi", "3": "03-AX201-25G429-PR176"}

type Options struct {
	cache, output, reuse, verify              string
	full, offline, proxy, accept, interactive bool
}

func copyAssets(dir string) error {
	for _, name := range []string{"licenses", "extras"} {
		err := fs.WalkDir(resources, name, func(path string, d fs.DirEntry, e error) error {
			if e != nil {
				return e
			}
			if d.IsDir() {
				return nil
			}
			b, e := resources.ReadFile(path)
			if e != nil {
				return e
			}
			dst := strings.TrimPrefix(path, "extras/")
			return save(dir, dst, b, execut(path))
		})
		if err != nil {
			return err
		}
	}
	return nil
}
func writeConfigs(root string, id identity) error {
	for _, code := range []string{"1", "2", "3"} {
		data, e := render(code, id)
		if e != nil {
			return e
		}
		path := "Profiles/" + ids[code] + "/EFI/OC/config.plist"
		if e = save(root, path, data, false); e != nil {
			return e
		}
	}
	return nil
}
func verifyOutput(root string, files []Record) error {
	var previous identity
	suffixName := "tools/ocvalidate" + suffix()
	var validatorSha string
	for _, r := range files {
		if r.Path == suffixName {
			validatorSha = r.SHA256
		}
	}
	validator := filepath.Join(root, "Tools", filepath.Base(suffixName))
	if h, e := hashFile(validator); e != nil || h != validatorSha {
		return fmt.Errorf("ocvalidate 不匹配，请在生成时的操作系统验证")
	}
	for _, code := range []string{"1", "2", "3"} {
		name := ids[code]
		folder := filepath.Join(root, "Profiles", name)
		p := filepath.Join(folder, "EFI", "OC", "config.plist")
		id, e := userIdentity(p)
		if e != nil {
			return e
		}
		if code != "1" && previous != id {
			return fmt.Errorf("不同方案使用了不同的身份")
		}
		previous = id
		cfg, e := render(code, id)
		if e != nil {
			return e
		}
		expected := map[string]string{"EFI/OC/config.plist": digest(cfg)}
		for _, r := range files {
			if strings.Contains(r.Profiles, code) {
				if _, dup := expected[r.Path]; dup {
					return fmt.Errorf("duplicate file")
				}
				expected[r.Path] = r.SHA256
			}
		}
		count := 0
		e = filepath.WalkDir(filepath.Join(folder, "EFI"), func(path string, info fs.DirEntry, err error) error {
			if err != nil {
				return err
			}
			if info.IsDir() {
				return nil
			}
			rel, err := filepath.Rel(folder, path)
			if err != nil {
				return err
			}
			rel = filepath.ToSlash(rel)
			if !info.Type().IsRegular() {
				return fmt.Errorf("unexpected file type: %s", rel)
			}
			val, err := hashFile(path)
			if err != nil {
				return err
			}
			if expected[rel] != val {
				return fmt.Errorf("文件已变化或未登记: %s", rel)
			}
			count++
			return nil
		})
		if e != nil {
			return e
		}
		if count != len(expected) || count != map[string]int{"1": 116, "2": 118, "3": 120}[code] {
			return fmt.Errorf("%s 文件不完整 (%d/%d)", name, count, len(expected))
		}
		msg, e := runTool(validator, p)
		if e != nil || !bytes.Contains(msg, []byte("No issues found")) {
			return fmt.Errorf("%s ocvalidate 失败，检查文件路径、执行权限和系统兼容性", name)
		}
		fmt.Printf("  PASS  %s  %d 文件，SHA-256 + ocvalidate 1.0.9\n", name, count)
	}
	return nil
}
func createReport(dir string) error {
	var lines []string
	e := filepath.WalkDir(dir, func(p string, info fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if info.IsDir() {
			return nil
		}
		rel, err := filepath.Rel(dir, p)
		if err != nil {
			return err
		}
		h, err := hashFile(p)
		if err != nil {
			return err
		}
		lines = append(lines, h+"  "+filepath.ToSlash(rel))
		return nil
	})
	if e != nil {
		return e
	}
	sort.Strings(lines)
	return save(dir, "SHA256SUMS.txt", []byte(strings.Join(lines, "\n")+"\n"), false)
}
func ask(r *bufio.Reader, msg string) string {
	fmt.Print(msg)
	s, _ := r.ReadString('\n')
	return strings.ToLower(strings.TrimSpace(s))
}
func main() {
	var opts Options
	flag.StringVar(&opts.output, "out", "", "新建的输出目录，不覆盖旧目录")
	flag.StringVar(&opts.cache, "cache", "Cache", "校验过的上游组件缓存")
	flag.StringVar(&opts.reuse, "reuse", "", "仅沿用自己已有的 MacPro7,1 XML config.plist 身份")
	flag.StringVar(&opts.verify, "verify", "", "本机离线复核已生成的套件目录")
	flag.BoolVar(&opts.full, "full", false, "额外获取 NVIDIA 固件来源包、上游源码和构建依赖")
	flag.BoolVar(&opts.offline, "offline", false, "只用指定缓存，缺少组件即停止")
	flag.BoolVar(&opts.proxy, "proxy7890", false, "仅本次连接 HTTP 代理 127.0.0.1:7890")
	flag.BoolVar(&opts.accept, "accept", false, "确认已阅读许可、平台限制和引导风险")
	flag.BoolVar(&opts.interactive, "interactive", false, "交互式选择")
	flag.Parse()
	if flag.NArg() != 0 {
		fmt.Fprintln(os.Stderr, "未知参数，使用 -help 查看")
		os.Exit(2)
	}
	if !opts.interactive && len(os.Args) == 1 {
		opts.interactive = true
	}
	user := bufio.NewReader(os.Stdin)
	err := build(opts, user)
	if err != nil {
		fmt.Fprintln(os.Stderr, "停止：", err)
	}
	if opts.interactive {
		ask(user, "按回车退出。")
	}
	if err != nil {
		os.Exit(1)
	}
}
func build(c Options, r *bufio.Reader) error {
	fmt.Println("B760M Tahoe Kit " + version + "   •   12600KF / RTX 5060 / AX201   •   " + runtime.GOOS + " " + runtime.GOARCH)
	if !hostOK() {
		return fmt.Errorf("仅支持 64 位 Intel/AMD 电脑上的 Windows、Intel macOS 或 Linux")
	}
	pkgs, files, e := inputs()
	if e != nil {
		return e
	}
	if c.verify != "" {
		p, e := filepath.Abs(c.verify)
		if e != nil {
			return e
		}
		return verifyOutput(p, files)
	}
	fmt.Println("只在新文件夹生成配置。不会操作磁盘分区、EFI、启动顺序、时钟或网卡。")
	fmt.Println("非商业参考配置。原机使用调试引导、较低的系统保护设置和未签名扩展，仅限知情测试。")
	fmt.Println("macOS 授权限 Apple 品牌电脑。请阅读 LICENSE、THIRD_PARTY.md 与平台限制后再操作。")
	if c.interactive {
		switch ask(r, "1 完整版（约 876 MiB）  2 基础版（约 313 MiB）  0 取消  [1] ") {
		case "1", "":
			c.full = true
		case "2":
			c.full = false
		default:
			return fmt.Errorf("用户取消")
		}
		switch ask(r, "1 环境默认网络  2 本机 7890 代理  3 离线缓存  [1] ") {
		case "1", "":
		case "2":
			c.proxy = true
		case "3":
			c.offline = true
		default:
			return fmt.Errorf("网络选项无效")
		}
		if c.reuse == "" {
			fmt.Print("已有同机型本机配置可拖入 XML config.plist，回车新建身份：")
			value, _ := r.ReadString('\n')
			c.reuse = strings.Trim(strings.TrimSpace(value), "\"'")
		}
		c.accept = ask(r, "确认符合相关许可且理解风险，输入 YES 开始：") == "yes"
	}
	if !c.accept {
		return fmt.Errorf("未确认条款，未下载或生成文件")
	}
	if c.output == "" {
		c.output = "Output-" + time.Now().Format("20060102-150405")
	}
	if c.cache, e = filepath.Abs(c.cache); e != nil {
		return e
	}
	if c.output, e = filepath.Abs(c.output); e != nil {
		return e
	}
	if _, e = os.Lstat(c.output); !os.IsNotExist(e) {
		return fmt.Errorf("输出位置已存在或不可访问。请另选空路径")
	}
	if c.cache == c.output || strings.HasPrefix(c.cache, c.output+string(os.PathSeparator)) {
		return fmt.Errorf("缓存目录和输出目录必须分开")
	}
	if strings.EqualFold(filepath.Base(c.output), "EFI") {
		return fmt.Errorf("请勿直接指定 EFI，需使用新的套件目录")
	}
	var id identity
	if c.reuse != "" {
		id, e = userIdentity(c.reuse)
		if e != nil {
			return e
		}
	}
	selected := []Package{}
	for _, p := range pkgs {
		if c.full || p.Group == "base" {
			selected = append(selected, p)
		}
	}
	fmt.Println("1/4  获取并校验上游组件")
	if e = fetchAll(selected, c); e != nil {
		return e
	}
	parent := filepath.Dir(c.output)
	if e = os.MkdirAll(parent, 0700); e != nil {
		return e
	}
	stage, e := os.MkdirTemp(parent, ".b760m-")
	if e != nil {
		return e
	}
	done := false
	defer func() {
		if !done && filepath.Dir(stage) == parent && strings.HasPrefix(filepath.Base(stage), ".b760m-") {
			if f, e := os.Lstat(stage); e == nil && f.IsDir() && f.Mode()&os.ModeSymlink == 0 {
				_ = os.RemoveAll(stage)
			}
		}
	}()
	fmt.Println("2/4  提取组件并生成三个独立 EFI")
	if e = materialize(stage, c.cache, files, selected); e != nil {
		return e
	}
	if e = copyAssets(stage); e != nil {
		return e
	}
	if c.reuse == "" {
		id, e = makeIdentity(filepath.Join(stage, "Tools"))
		if e != nil {
			return e
		}
	}
	if e = writeConfigs(stage, id); e != nil {
		return e
	}
	fmt.Println("3/4  复核文件内容与 OpenCore 配置")
	if e = verifyOutput(stage, files); e != nil {
		return e
	}
	if c.full {
		for _, p := range selected {
			if p.Group == "source" || p.Name == "AX201-25G429-PR176-source-and-kexts.zip" {
				if e = copyChecked(filepath.Join(c.cache, p.Name), filepath.Join(stage, "Sources", p.Name), p); e != nil {
					return e
				}
			}
		}
	}
	fmt.Println("4/4  生成本机私有校验清单")
	if e = createReport(stage); e != nil {
		return e
	}
	if _, e = os.Lstat(c.output); !os.IsNotExist(e) {
		return fmt.Errorf("输出目录已被占用")
	}
	if e = os.Rename(stage, c.output); e != nil {
		return e
	}
	done = true
	fmt.Println("完成。请先读输出目录的 START-HERE.txt。不要上传带有本机标识的 Output 目录。")
	fmt.Println(c.output)
	return nil
}
