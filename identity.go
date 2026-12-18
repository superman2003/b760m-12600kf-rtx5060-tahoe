// SPDX-License-Identifier: MIT
package main

import (
	"bytes"
	"crypto/rand"
	"encoding/base64"
	"encoding/xml"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"runtime"
	"strings"
)

type identity struct{ Serial, Board, UUID, ROM string }

func (i identity) valid() bool {
	mac, e := base64.StdEncoding.DecodeString(i.ROM)
	return e == nil && len(mac) == 6 && mac[0]&1 == 0 && !bytes.Equal(mac, make([]byte, 6)) && i.ROM != "TkVXUjBN" &&
		regexp.MustCompile("^[A-Z0-9]{12}$").MatchString(i.Serial) && regexp.MustCompile("^[A-Z0-9]{17}$").MatchString(i.Board) &&
		regexp.MustCompile("(?i)^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$").MatchString(i.UUID) && strings.Trim(i.UUID, "0-") != ""
}

// The input is read locally. Only the four Generic fields of an existing MacPro7,1 are reused.
func parseIdentity(b []byte) (identity, error) {
	var id identity
	dec := xml.NewDecoder(bytes.NewReader(b))
	keys := []string{}
	key := ""
	fields := map[string]string{}
	fail := func() (identity, error) {
		return identity{}, fmt.Errorf("需要自己的 MacPro7,1 XML config.plist，且四个标识必须齐全")
	}
	for {
		token, err := dec.Token()
		if err == io.EOF {
			break
		}
		if err != nil {
			return fail()
		}
		switch t := token.(type) {
		case xml.StartElement:
			switch t.Name.Local {
			case "dict", "array":
				if len(keys) >= 64 {
					return fail()
				}
				keys = append(keys, key)
				key = ""
			case "key":
				if dec.DecodeElement(&key, &t) != nil {
					return fail()
				}
			case "string", "data":
				var s string
				if dec.DecodeElement(&s, &t) != nil {
					return fail()
				}
				if len(keys) == 3 && keys[0] == "" && keys[1] == "PlatformInfo" && keys[2] == "Generic" {
					if _, ok := fields[key]; ok {
						return fail()
					}
					fields[key] = strings.Join(strings.Fields(s), "")
				}
				key = ""
			default:
				key = ""
			}
		case xml.EndElement:
			if t.Name.Local == "dict" || t.Name.Local == "array" {
				if len(keys) == 0 {
					return fail()
				}
				keys = keys[:len(keys)-1]
				key = ""
			}
		}
	}
	id = identity{fields["SystemSerialNumber"], fields["MLB"], fields["SystemUUID"], fields["ROM"]}
	if fields["SystemProductName"] != "MacPro7,1" || !id.valid() {
		return fail()
	}
	return id, nil
}
func userIdentity(path string) (identity, error) {
	n, ok := regular(path)
	if !ok || n > 4<<20 {
		return identity{}, fmt.Errorf("身份配置必须为小于 4 MiB 的普通 XML 文件")
	}
	b, e := os.ReadFile(path)
	if e != nil {
		return identity{}, e
	}
	return parseIdentity(b)
}
func suffix() string {
	if runtime.GOOS == "windows" {
		return ".exe"
	}
	if runtime.GOOS == "linux" {
		return ".linux"
	}
	return ""
}
func runTool(path string, args ...string) ([]byte, error) {
	c := exec.Command(path, args...)
	c.Dir = filepath.Dir(path)
	c.Stderr = io.Discard
	return c.Output()
}
func makeIdentity(tools string) (identity, error) {
	raw, e := runTool(filepath.Join(tools, "macserial"+suffix()), "-g", "-m", "MacPro7,1", "-n", "1")
	if e != nil {
		return identity{}, fmt.Errorf("macserial 未成功运行。请确认主机平台，或提供自己的 -reuse 配置")
	}
	re := regexp.MustCompile("(?m)^([A-Z0-9]{12})[ \\t]*[|][ \\t]*([A-Z0-9]{17})[ \\t\\r]*$")
	m := re.FindSubmatch(raw)
	if len(m) != 3 {
		return identity{}, fmt.Errorf("macserial 未返回可用的机型标识")
	}
	buf := make([]byte, 22)
	if _, e = rand.Read(buf); e != nil {
		return identity{}, e
	}
	buf[6] = (buf[6] & 15) | 64
	buf[8] = (buf[8] & 63) | 128
	buf[16] = (buf[16] & 0xfc) | 2
	id := identity{string(m[1]), string(m[2]), fmt.Sprintf("%X-%X-%X-%X-%X", buf[:4], buf[4:6], buf[6:8], buf[8:10], buf[10:16]), base64.StdEncoding.EncodeToString(buf[16:])}
	if !id.valid() {
		return identity{}, fmt.Errorf("生成标识失败")
	}
	return id, nil
}
func render(profile string, id identity) ([]byte, error) {
	if !id.valid() {
		return nil, fmt.Errorf("invalid local identity")
	}
	b, e := resources.ReadFile("assets/profiles/0" + profile + ".template.plist")
	if e != nil {
		return nil, e
	}
	for marker, value := range map[string]string{"BOARD-ID-GENERATE": id.Board, "UUID-REQUIRES-LOCAL-GENERATION": id.UUID, "SERIAL-REQUIRES-LOCAL-GENERATION": id.Serial, "TkVXUjBN": id.ROM} {
		if bytes.Count(b, []byte(marker)) != 1 {
			return nil, fmt.Errorf("invalid template")
		}
		b = bytes.Replace(b, []byte(marker), []byte(value), 1)
	}
	readback, e := parseIdentity(b)
	if e != nil || id != readback {
		return nil, fmt.Errorf("标识读回失败")
	}
	return b, nil
}
