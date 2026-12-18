// SPDX-License-Identifier: MIT
package main

import (
	"archive/zip"
	"bytes"
	"encoding/base64"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"testing"
)

func exampleID() identity {
	return identity{strings.Repeat("Z", 12), strings.Repeat("X", 17), "F0000000-0000-4000-8000-000000000001", base64.StdEncoding.EncodeToString([]byte{2, 10, 9, 8, 7, 6})}
}
func TestTemplateRoundTrip(t *testing.T) {
	id := exampleID()
	for _, n := range []string{"1", "2", "3"} {
		b, e := render(n, id)
		if e != nil {
			t.Fatal(e)
		}
		if got, e := parseIdentity(b); e != nil || got != id {
			t.Fatalf("0%s mismatched", n)
		}
		bad := bytes.Replace(b, []byte("MacPro7,1"), []byte("Other"), 1)
		if _, e := parseIdentity(bad); e == nil {
			t.Fatal("other model accepted")
		}
		bad = bytes.Replace(b, []byte(id.Serial), []byte("<injected/>"), 1)
		if _, e := parseIdentity(bad); e == nil {
			t.Fatal("invalid identity accepted")
		}
		raw, e := resources.ReadFile("assets/profiles/0" + n + ".template.plist")
		if e != nil {
			t.Fatal(e)
		}
		if _, e := parseIdentity(raw); e == nil {
			t.Fatal("unfilled template accepted")
		}
	}
	if _, e := render("2", identity{}); e == nil {
		t.Fatal("empty identity accepted")
	}
}
func TestSourceLock(t *testing.T) {
	pkgs, records, e := inputs()
	if e != nil {
		t.Fatal(e)
	}
	if len(pkgs) != 27 {
		t.Fatal(len(pkgs))
	}
	counts := map[rune]int{}
	byPath := map[string]bool{}
	for _, v := range records {
		if strings.Contains(v.Path, "config.plist") || strings.Contains(v.Path, "._") {
			t.Fatal(v.Path)
		}
		for _, n := range v.Profiles {
			counts[n]++
			key := string(n) + "/" + strings.ToLower(v.Path)
			if byPath[key] {
				t.Fatal("duplicate " + key)
			}
			byPath[key] = true
		}
		if v.Mode == "embed" {
			d, e := resources.ReadFile(v.Member)
			if e != nil || digest(d) != v.SHA256 {
				t.Fatal(v.Path)
			}
			if !bytes.HasPrefix(d, []byte("SSDT")) {
				t.Fatal(v.Path)
			}
			var sum byte
			for _, x := range d {
				sum += x
			}
			if sum != 0 {
				t.Fatal("ACPI checksum", v.Path)
			}
		}
	}
	if counts['1'] != 115 || counts['2'] != 117 || counts['3'] != 119 {
		t.Fatal(counts)
	}
}
func TestRejectEscapes(t *testing.T) {
	for _, bad := range []string{"..", "../EFI", "/EFI", "a//b", "./bin", "a/../x", "C:/EFI", "foo\\bar", "a/.", ".", "/boot", "x. ", "name."} {
		if safeRel(bad) {
			t.Errorf("accepted %q", bad)
		}
	}
	root := t.TempDir()
	if save(root, "../bad", nil, false) == nil {
		t.Fatal("traversal")
	}
	if e := save(root, "ok/one", []byte("1"), false); e != nil {
		t.Fatal(e)
	}
	if save(root, "ok/one", []byte("2"), false) == nil {
		t.Fatal("overwritten")
	}
}
func TestStrictArchive(t *testing.T) {
	var b bytes.Buffer
	z := zip.NewWriter(&b)
	for _, k := range []string{"x", "x", "long", "safe"} {
		f, e := z.Create(k)
		if e != nil {
			t.Fatal(e)
		}
		fmt.Fprint(f, "content")
	}
	z.Close()
	r, e := zip.NewReader(bytes.NewReader(b.Bytes()), int64(b.Len()))
	if e != nil {
		t.Fatal(e)
	}
	for _, k := range []string{"missing", "../secret", "x"} {
		if _, e := unzip(r, k, 99); e == nil {
			t.Fatal(k)
		}
	}
	if _, e := unzip(r, "long", 2); e == nil {
		t.Fatal("size limit ignored")
	}
	if v, e := unzip(r, "safe", 7); e != nil || string(v) != "content" {
		t.Fatal(e)
	}
}
func TestCacheFailure(t *testing.T) {
	p := Package{Name: "test", Bytes: 5, SHA256: digest([]byte("right"))}
	path := t.TempDir()
	if fetch(nil, path, p, true) == nil {
		t.Fatal("offline missing")
	}
	dst := filepath.Join(path, "test")
	os.WriteFile(dst, []byte("wrong"), 0600)
	if fetch(nil, path, p, true) == nil {
		t.Fatal("wrong digest")
	}
	if b, _ := os.ReadFile(dst); string(b) != "wrong" {
		t.Fatal("destroyed user data")
	}
}
func TestResume(t *testing.T) {
	for _, policy := range []string{"range", "restart", "badRange", "badBytes"} {
		t.Run(policy, func(t *testing.T) {
			data := []byte("0123456789")
			p := Package{Name: "test", Bytes: int64(len(data)), SHA256: digest(data)}
			server := httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				if r.Header.Get("Range") != "bytes=4-" {
					t.Error("bad range")
				}
				switch policy {
				case "range":
					w.Header().Set("Content-Range", "bytes 4-9/10")
					w.WriteHeader(206)
					w.Write(data[4:])
				case "badRange":
					w.Header().Set("Content-Range", "bytes 5-9/10")
					w.WriteHeader(206)
					w.Write(data[5:])
				case "badBytes":
					w.Write([]byte("012345678x"))
				default:
					w.Write(data)
				}
			}))
			defer server.Close()
			dest := filepath.Join(t.TempDir(), "test.part")
			os.WriteFile(dest, data[:4], 0600)
			err := getOnce(server.Client(), p, server.URL, dest)
			if strings.HasPrefix(policy, "bad") {
				if err == nil {
					t.Fatal("bad input accepted")
				}
				return
			}
			if err != nil || !validateFile(dest, p) {
				t.Fatal("good input rejected", err)
			}
		})
	}
}
func TestDirectoryCannotBeOverwritten(t *testing.T) {
	if !hostOK() {
		t.Skip(runtime.GOARCH)
	}
	dir := t.TempDir()
	if e := build(Options{cache: dir, output: dir, accept: true, offline: true}, nil); e == nil {
		t.Fatal("existing path accepted")
	}
}
