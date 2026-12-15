package main

import (
	"bufio"
	"bytes"
	"crypto/tls"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"os"
	"regexp"
	"strings"
	"time"
)

var state = "/Library/StudyGate/grants.json"

var groups = map[string]string{
	"Math":     "polimi.it polimi365-my.sharepoint.com login.microsoftonline.com msftauth.net msftauthimages.net duo.com www.google.com accounts.google.com scholar.google.com drive.google.com docs.google.com fonts.googleapis.com fonts.gstatic.com www.gstatic.com ssl.gstatic.com accounts.gstatic.com lh3.googleusercontent.com chatgpt.com openai.com oaistatic.com oaiusercontent.com challenges.cloudflare.com gemini.google.com generativelanguage.googleapis.com claude.ai anthropic.com wolframalpha.com desmos.com geogebra.org overleaf.com arxiv.org en.wikipedia.org it.wikipedia.org upload.wikimedia.org",
	"CS":       "stackoverflow.com stackexchange.com sstatic.net github.com githubassets.com githubusercontent.com docs.python.org developer.mozilla.org cppreference.com docs.oracle.com go.dev doc.rust-lang.org",
	"Practice": "codeforces.com codeforces.org leetcode.com atcoder.jp"}

type Grants map[string]int64

func read() Grants {
	b, _ := os.ReadFile(state)
	g := Grants{}
	if json.Unmarshal(b, &g) != nil || g == nil {
		return Grants{}
	}
	return g
}

var domain = regexp.MustCompile(`^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$`)

func valid(h string) bool { return len(h) <= 253 && domain.MatchString(h) }
func allowed(h string, g Grants, now int64) (bool, int64) {
	if !valid(h) {
		return false, 0
	}
	for name, list := range groups {
		for _, d := range strings.Fields(list) {
			if h == d || strings.HasSuffix(h, "."+d) {
				if name == "Math" {
					return true, 0
				}
				end := max(g[name], g[h])
				return end > now, end
			}
		}
	}
	return g[h] > now, g[h]
}
func change(key string) error {
	if os.Geteuid() != 0 {
		return errors.New("administrator required")
	}
	now := time.Now().Unix()
	g := read()
	for k, t := range g {
		if t <= now || key == "Reset" {
			delete(g, k)
		}
	}
	if key != "Reset" {
		if key != "CS" && key != "Practice" && !valid(key) {
			return errors.New("invalid domain")
		}
		g[key] = now + 7200
	}
	b, _ := json.Marshal(g)
	tmp, err := os.CreateTemp("/Library/StudyGate", "grant")
	if err != nil {
		return err
	}
	defer os.Remove(tmp.Name())
	if _, err = tmp.Write(b); err != nil {
		return err
	}
	if err = tmp.Chmod(0644); err != nil {
		return err
	}
	if err = tmp.Close(); err != nil {
		return err
	}
	return os.Rename(tmp.Name(), state)
}

type peek struct {
	net.Conn
	r io.Reader
}

func (p peek) Read(b []byte) (int, error)  { return p.r.Read(b) }
func (p peek) Write(b []byte) (int, error) { return len(b), nil }
func hello(c net.Conn, r *bufio.Reader, h string) ([]byte, bool) {
	var b bytes.Buffer
	ok := false
	s := tls.Server(peek{c, io.TeeReader(io.LimitReader(r, 65536), &b)}, &tls.Config{GetConfigForClient: func(x *tls.ClientHelloInfo) (*tls.Config, error) {
		ok = strings.EqualFold(x.ServerName, h)
		return nil, errors.New("inspection complete")
	}})
	s.Handshake()
	return b.Bytes(), ok
}
func serve(w http.ResponseWriter, r *http.Request) {
	host, port, e := net.SplitHostPort(r.Host)
	host = strings.ToLower(host)
	ok, until := allowed(host, read(), time.Now().Unix())
	if e != nil || port != "443" || r.Method != "CONNECT" || !ok {
		http.Error(w, "StudyGate blocked", 403)
		return
	}
	c, buf, e := w.(http.Hijacker).Hijack()
	if e != nil {
		return
	}
	defer c.Close()
	c.SetDeadline(time.Now().Add(12 * time.Second))
	fmt.Fprint(c, "HTTP/1.1 200 Connection Established\r\n\r\n")
	first, ok := hello(c, buf.Reader, host)
	if !ok {
		return
	}
	ips, e := net.LookupIP(host)
	if e != nil {
		return
	}
	var up net.Conn
	for _, ip := range ips {
		if !ip.IsGlobalUnicast() || ip.IsPrivate() || ip.IsLoopback() {
			continue
		}
		up, e = net.DialTimeout("tcp", net.JoinHostPort(ip.String(), "443"), 5*time.Second)
		if e == nil {
			break
		}
	}
	if up == nil {
		return
	}
	defer up.Close()
	end := time.Now().Add(12 * time.Hour)
	if until != 0 {
		end = time.Unix(until, 0)
		if time.Now().After(end) {
			return
		}
		done := make(chan struct{})
		defer close(done)
		go func() {
			tick := time.NewTicker(time.Second)
			defer tick.Stop()
			for {
				select {
				case <-done:
					return
				case <-tick.C:
					if yes, _ := allowed(host, read(), time.Now().Unix()); !yes {
						c.Close()
						up.Close()
						return
					}
				}
			}
		}()
	}
	c.SetDeadline(end)
	up.SetDeadline(end)
	if _, e = up.Write(first); e != nil {
		return
	}
	go func() { io.Copy(up, buf.Reader); up.Close() }()
	io.Copy(c, up)
}
func main() {
	if len(os.Args) == 3 && os.Args[1] == "grant" {
		if err := change(os.Args[2]); err != nil {
			panic(err)
		}
		return
	}
	if len(os.Args) != 2 || os.Args[1] != "serve" {
		panic("use serve or grant")
	}
	s := http.Server{Addr: "127.0.0.1:18742", Handler: http.HandlerFunc(serve), ReadHeaderTimeout: 5 * time.Second, MaxHeaderBytes: 8192}
	panic(s.ListenAndServe())
}
