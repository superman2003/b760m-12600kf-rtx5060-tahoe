// SPDX-License-Identifier: MIT
package main

import (
	"archive/tar"
	"archive/zip"
	"bytes"
	"compress/gzip"
	"fmt"
	"io"
	"io/fs"
	"os"
	"path/filepath"
	"runtime"
	"sort"
	"strings"
)

func simple(n string) bool { return safeRel(n) && !strings.Contains(n, "/") }
func safeRel(n string) bool {
	if !fs.ValidPath(n) || n == "." || strings.ContainsAny(n, "\\:\x00") || !filepath.IsLocal(n) {
		return false
	}
	for _, k := range strings.Split(n, "/") {
		if strings.HasSuffix(k, ".") || strings.HasSuffix(k, " ") {
			return false
		}
	}
	return true
}
func save(root, path string, b []byte, exec bool) error {
	if !safeRel(path) {
		return fmt.Errorf("invalid relative name %q", path)
	}
	dest := filepath.Join(root, filepath.FromSlash(path))
	if e := os.MkdirAll(filepath.Dir(dest), 0700); e != nil {
		return e
	}
	mode := os.FileMode(0600)
	if exec {
		mode = 0700
	}
	f, e := os.OpenFile(dest, os.O_CREATE|os.O_EXCL|os.O_WRONLY, mode)
	if e != nil {
		return e
	}
	_, e = f.Write(b)
	closeErr := f.Close()
	if e != nil {
		return e
	}
	return closeErr
}
func copyChecked(input, out string, p Package) error {
	if err := os.MkdirAll(filepath.Dir(out), 0700); err != nil {
		return err
	}
	in, e := os.Open(input)
	if e != nil {
		return e
	}
	defer in.Close()
	dst, e := os.OpenFile(out, os.O_CREATE|os.O_EXCL|os.O_WRONLY, 0600)
	if e != nil {
		return e
	}
	n, err := io.Copy(dst, io.LimitReader(in, p.Bytes+1))
	closeErr := dst.Close()
	if err != nil || closeErr != nil || n != p.Bytes || !validateFile(out, p) {
		return fmt.Errorf("copy verification failed: %s", p.Name)
	}
	return nil
}
func unzip(z *zip.Reader, name string, max int64) ([]byte, error) {
	if !safeRel(name) {
		return nil, fmt.Errorf("unsafe archive entry")
	}
	var source *zip.File
	for _, f := range z.File {
		if f.Name != name {
			continue
		}
		if source != nil || !f.Mode().IsRegular() || f.UncompressedSize64 > uint64(max) {
			return nil, fmt.Errorf("invalid or duplicate ZIP entry %s", name)
		}
		source = f
	}
	if source == nil {
		return nil, fmt.Errorf("missing file: %s", name)
	}
	r, e := source.Open()
	if e != nil {
		return nil, e
	}
	defer r.Close()
	b, e := io.ReadAll(io.LimitReader(r, max+1))
	if e != nil || int64(len(b)) > max {
		return nil, fmt.Errorf("bad ZIP member %s", name)
	}
	return b, nil
}
func extractTar(b []byte, needed map[string]bool) (map[string][]byte, error) {
	gz, e := gzip.NewReader(bytes.NewReader(b))
	if e != nil {
		return nil, e
	}
	defer gz.Close()
	t := tar.NewReader(io.LimitReader(gz, 2<<30))
	result := map[string][]byte{}
	for {
		h, e := t.Next()
		if e == io.EOF {
			break
		}
		if e != nil {
			return nil, e
		}
		if !needed[h.Name] {
			continue
		}
		if h.Typeflag != tar.TypeReg || h.Size < 0 || h.Size > 32<<20 || !safeRel(h.Name) || result[h.Name] != nil {
			return nil, fmt.Errorf("unexpected tar entry %s", h.Name)
		}
		content, e := io.ReadAll(t)
		if e != nil {
			return nil, e
		}
		result[h.Name] = content
	}
	if len(result) != len(needed) {
		return nil, fmt.Errorf("incomplete NVIDIA components")
	}
	return result, nil
}
func execut(path string) bool {
	return strings.HasPrefix(path, "tools/") || strings.HasSuffix(path, ".sh") || strings.HasSuffix(path, ".command") || strings.Contains(path, "/MacOS/")
}
func materialize(dir, cache string, files []Record, inputs []Package) error {
	packs := map[string]Package{}
	for _, p := range inputs {
		packs[p.Name] = p
	}
	bySrc := map[string][]Record{}
	locations := map[string]bool{}
	emit := func(f Record, b []byte) error {
		if digest(b) != f.SHA256 {
			return fmt.Errorf("component SHA-256 mismatch: %s", f.Path)
		}
		path := f.Path
		if f.Profiles == "" {
			if strings.HasPrefix(path, "tools/") {
				if path != "tools/ocvalidate"+suffix() && path != "tools/macserial"+suffix() {
					return nil
				}
				path = "Tools/" + filepath.Base(path)
			} else if !strings.HasPrefix(path, "NullMoth/") {
				return fmt.Errorf("unexpected auxiliary file")
			}
			return save(dir, path, b, execut(f.Path))
		}
		for _, v := range f.Profiles {
			profile := ids[string(v)]
			if profile == "" || !strings.HasPrefix(path, "EFI/") {
				return fmt.Errorf("invalid profile")
			}
			location := "Profiles/" + profile + "/" + path
			if locations[location] {
				return fmt.Errorf("duplicate %s", location)
			}
			locations[location] = true
			if e := save(dir, location, b, execut(path)); e != nil {
				return e
			}
		}
		return nil
	}
	for _, f := range files {
		if f.Mode == "embed" {
			b, e := resources.ReadFile(f.Member)
			if e != nil {
				return e
			}
			if e = emit(f, b); e != nil {
				return e
			}
		} else {
			bySrc[f.Archive] = append(bySrc[f.Archive], f)
		}
	}
	for src, items := range bySrc {
		input := filepath.Join(cache, src)
		if !validateFile(input, packs[src]) {
			return fmt.Errorf("source changed: %s", src)
		}
		e := func() error {
			zr, e := zip.OpenReader(input)
			if e != nil {
				return e
			}
			defer zr.Close()
			var nestedZip *zip.Reader
			var nestedTar map[string][]byte
			for _, f := range items {
				var data []byte
				switch f.Mode {
				case "zip":
					data, e = unzip(&zr.Reader, f.Member, 256<<20)
				case "innerzip":
					if nestedZip == nil {
						b, err := os.ReadFile(filepath.Join(dir, "NullMoth", filepath.Base(f.Member)))
						if err != nil {
							return err
						}
						nestedZip, err = zip.NewReader(bytes.NewReader(b), int64(len(b)))
						if err != nil {
							return err
						}
					}
					data, e = unzip(nestedZip, f.Inner, 32<<20)
				case "innertar":
					if nestedTar == nil {
						need := map[string]bool{}
						for _, q := range items {
							if q.Mode == "innertar" {
								need[q.Inner] = true
							}
						}
						b, err := os.ReadFile(filepath.Join(dir, "NullMoth", filepath.Base(f.Member)))
						if err != nil {
							return err
						}
						nestedTar, err = extractTar(b, need)
						if err != nil {
							return err
						}
					}
					data = nestedTar[f.Inner]
				default:
					return fmt.Errorf("unknown mode")
				}
				if e != nil {
					return fmt.Errorf("%s: %w", src, e)
				}
				if e = emit(f, data); e != nil {
					return e
				}
			}
			return nil
		}
		// Nested extractions use the already verified Mac package files.
		sort.SliceStable(items, func(i, j int) bool { return items[i].Mode == "zip" && items[j].Mode != "zip" })
		if err := e(); err != nil {
			return err
		}
	}
	for _, entry := range inputs {
		if entry.Group == "source" {
			continue
		}
		var dst string
		switch {
		case strings.HasPrefix(entry.Name, "1401-Windows-"):
			dst = "Tools/" + entry.Name
		case entry.Group == "firmware":
			dst = "NullMoth/" + entry.Name
		case entry.Name == "HeliPort.dmg":
			dst = "NullMoth/HeliPort-1.5.0.dmg"
		default:
			continue
		}
		if err := copyChecked(filepath.Join(cache, entry.Name), filepath.Join(dir, dst), entry); err != nil {
			return err
		}
	}
	return nil
}
func hostOK() bool {
	return runtime.GOARCH == "amd64" && (runtime.GOOS == "windows" || runtime.GOOS == "darwin" || runtime.GOOS == "linux")
}
