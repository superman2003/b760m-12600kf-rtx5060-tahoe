// SPDX-License-Identifier: MIT
package main

import (
	"crypto/sha256"
	"crypto/tls"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"
)

type Package struct {
	Name   string
	Bytes  int64
	SHA256 string
	URLs   []string
	Group  string
}
type Record struct {
	Path     string
	Archive  string
	Member   string
	Inner    string
	SHA256   string
	Profiles string
	Mode     string
}

func digest(b []byte) string { sum := sha256.Sum256(b); return hex.EncodeToString(sum[:]) }
func hashFile(n string) (string, error) {
	f, err := os.Open(n)
	if err != nil {
		return "", err
	}
	defer f.Close()
	h := sha256.New()
	if _, err = io.Copy(h, f); err != nil {
		return "", err
	}
	return hex.EncodeToString(h.Sum(nil)), nil
}
func validHash(s string) bool { d, e := hex.DecodeString(s); return e == nil && len(d) == 32 }
func regular(n string) (int64, bool) {
	i, e := os.Lstat(n)
	if e != nil || !i.Mode().IsRegular() {
		return 0, false
	}
	return i.Size(), true
}
func validateFile(n string, p Package) bool {
	size, ok := regular(n)
	if !ok || size != p.Bytes {
		return false
	}
	h, e := hashFile(n)
	return e == nil && h == p.SHA256
}
func inputs() (packages []Package, files []Record, err error) {
	read := func(n string, obj any) error {
		v, e := resources.ReadFile(n)
		if e != nil {
			return e
		}
		return json.Unmarshal(v, obj)
	}
	if err = read("assets/sources.json", &packages); err != nil {
		return
	}
	if err = read("assets/files.json", &files); err != nil {
		return
	}
	known := map[string]bool{}
	for _, p := range packages {
		if !simple(p.Name) || p.Bytes <= 0 || p.Bytes > 2<<30 || len(p.URLs) == 0 || known[p.Name] || !validHash(p.SHA256) || (p.Group != "base" && p.Group != "source" && p.Group != "firmware") {
			err = fmt.Errorf("invalid source: %s", p.Name)
			return
		}
		for _, raw := range p.URLs {
			u, e := url.Parse(raw)
			if e != nil || u.Scheme != "https" || u.User != nil || u.Hostname() == "" {
				err = fmt.Errorf("non-HTTPS or invalid URL for %s", p.Name)
				return
			}
		}
		known[p.Name] = true
	}
	for _, f := range files {
		if !safeRel(f.Path) || !validHash(f.SHA256) || (!known[f.Archive] && f.Mode != "embed") {
			err = fmt.Errorf("invalid entry %s", f.Path)
			return
		}
	}
	return
}
func makeClient(local bool) *http.Client {
	t := http.DefaultTransport.(*http.Transport).Clone()
	t.TLSClientConfig = &tls.Config{MinVersion: tls.VersionTLS12}
	t.ResponseHeaderTimeout = 55 * time.Second
	if local {
		p, _ := url.Parse("http://127.0.0.1:7890")
		t.Proxy = http.ProxyURL(p)
	}
	return &http.Client{Transport: t, Timeout: 20 * time.Minute, CheckRedirect: func(r *http.Request, via []*http.Request) error {
		if r.URL.Scheme != "https" || r.URL.User != nil || len(via) > 7 {
			return fmt.Errorf("unsafe redirect")
		}
		return nil
	}}
}
func getOnce(c *http.Client, p Package, raw, tmp string) error {
	offset, ok := regular(tmp)
	if !ok {
		if _, e := os.Lstat(tmp); !os.IsNotExist(e) {
			return fmt.Errorf("unsafe partial file")
		}
	}
	if offset >= p.Bytes {
		offset = 0
	}
	req, err := http.NewRequest(http.MethodGet, raw, nil)
	if err != nil {
		return err
	}
	req.Header.Set("User-Agent", "B760M-Tahoe-Kit/"+version)
	req.Header.Set("Accept-Encoding", "identity")
	if offset > 0 {
		req.Header.Set("Range", fmt.Sprintf("bytes=%d-", offset))
	}
	res, err := c.Do(req)
	if err != nil {
		return fmt.Errorf("connection or TLS error: %s", req.URL.Hostname())
	}
	defer res.Body.Close()
	switch res.StatusCode {
	case http.StatusOK:
		offset = 0
	case http.StatusPartialContent:
		var a, b, n int64
		count, e := fmt.Sscanf(res.Header.Get("Content-Range"), "bytes %d-%d/%d", &a, &b, &n)
		if e != nil || count != 3 || a != offset || b != p.Bytes-1 || n != p.Bytes {
			return fmt.Errorf("invalid resume range")
		}
	default:
		return fmt.Errorf("HTTP %d from %s", res.StatusCode, req.URL.Hostname())
	}
	if res.ContentLength >= 0 && res.ContentLength != p.Bytes-offset {
		return fmt.Errorf("unexpected response size")
	}
	mode := os.O_CREATE | os.O_WRONLY
	if offset == 0 {
		mode |= os.O_TRUNC
	} else {
		mode |= os.O_APPEND
	}
	f, e := os.OpenFile(tmp, mode, 0600)
	if e != nil {
		return e
	}
	n, er := io.Copy(f, io.LimitReader(res.Body, p.Bytes-offset+1))
	ec := f.Close()
	if er != nil || ec != nil || n+offset != p.Bytes {
		return fmt.Errorf("transfer incomplete (%d/%d)", offset+n, p.Bytes)
	}
	if !validateFile(tmp, p) {
		return fmt.Errorf("SHA-256 mismatch")
	}
	return nil
}
func fetch(c *http.Client, dir string, p Package, offline bool) error {
	out := filepath.Join(dir, p.Name)
	if validateFile(out, p) {
		fmt.Println("  OK  " + p.Name)
		return nil
	}
	if _, err := os.Lstat(out); !os.IsNotExist(err) {
		return fmt.Errorf("%s already exists with unexpected hash or type; move it out of Cache and retry", p.Name)
	}
	if offline {
		return fmt.Errorf("offline cache missing %s", p.Name)
	}
	tmp := out + ".part"
	if validateFile(tmp, p) {
		return os.Rename(tmp, out)
	}
	fmt.Printf("  GET %-51s %6.1f MiB\n", p.Name, float64(p.Bytes)/(1<<20))
	var last error
	for i := 0; i < 3; i++ {
		if i > 0 {
			time.Sleep(time.Duration(i) * time.Second)
		}
		for _, raw := range p.URLs {
			if last = getOnce(c, p, raw, tmp); last == nil {
				if _, e := os.Lstat(out); !os.IsNotExist(e) {
					return fmt.Errorf("cache path changed")
				}
				if e := os.Rename(tmp, out); e != nil {
					return e
				}
				fmt.Println("  SHA256 OK  " + p.Name)
				return nil
			}
		}
	}
	return fmt.Errorf("%s: %w; get the original from %s", p.Name, last, p.URLs[0])
}
func fetchAll(ps []Package, cfg Options) error {
	if err := os.MkdirAll(cfg.cache, 0700); err != nil {
		return err
	}
	cl := makeClient(cfg.proxy)
	defer cl.CloseIdleConnections()
	jobs := make(chan Package, len(ps))
	issues := make(chan error, len(ps))
	var group sync.WaitGroup
	for _, p := range ps {
		if !cfg.full && p.Group != "base" {
			continue
		}
		jobs <- p
	}
	close(jobs)
	for i := 0; i < 4; i++ {
		group.Add(1)
		go func() {
			defer group.Done()
			for p := range jobs {
				if e := fetch(cl, cfg.cache, p, cfg.offline); e != nil {
					issues <- e
				}
			}
		}()
	}
	group.Wait()
	close(issues)
	var problems []string
	for issue := range issues {
		problems = append(problems, issue.Error())
	}
	if len(problems) > 0 {
		return fmt.Errorf("未生成输出。已验证缓存可复用。\n%s", strings.Join(problems, "\n"))
	}
	return nil
}
