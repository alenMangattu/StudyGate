package main

import (
	"bufio"
	"crypto/tls"
	"net"
	"net/http"
	"net/http/httptest"
	"os"
	"testing"
	"time"
)

func TestRules(t *testing.T) {
	for _, c := range []struct {
		h    string
		g    Grants
		want bool
	}{
		{"webeep.polimi.it", nil, true}, {"chatgpt.com", nil, true}, {"gemini.google.com", nil, true}, {"www.google.com", nil, true}, {"youtube.com", nil, false}, {"polimi.it.evil.org", nil, false}, {"evilpolimi.it", nil, false}, {"127.0.0.1", nil, false}, {"stackoverflow.com", nil, false}, {"stackoverflow.com", Grants{"CS": 101}, true}, {"codeforces.com", Grants{"CS": 101}, false}, {"codeforces.com", Grants{"Practice": 101}, true}, {"codeforces.com", Grants{"Practice": 100}, false}, {"other.edu", Grants{"other.edu": 101}, true}, {"other.edu", Grants{"other.edu": 99}, false}} {
		if ok, _ := allowed(c.h, c.g, 100); ok != c.want {
			t.Error(c.h)
		}
	}
}
func TestSNI(t *testing.T) {
	for _, h := range []string{"www.google.com", "youtube.com"} {
		a, b := net.Pipe()
		a.SetDeadline(time.Now().Add(time.Second))
		go tls.Client(b, &tls.Config{ServerName: h}).Handshake()
		_, ok := hello(a, bufio.NewReader(a), "www.google.com")
		a.Close()
		b.Close()
		if ok != (h == "www.google.com") {
			t.Fatal(h)
		}
	}
}
func TestDeny(t *testing.T) {
	for _, h := range []string{"youtube.com:443", "www.google.com:80", "localhost:443"} {
		w := httptest.NewRecorder()
		serve(w, httptest.NewRequest(http.MethodConnect, h, nil))
		if w.Code != 403 {
			t.Fatal(h)
		}
	}
}
func TestFreshApproval(t *testing.T) {
	if os.Geteuid() == 0 {
		t.Skip("requires standard user")
	}
	if change("Practice") == nil {
		t.Fatal("unprivileged approval")
	}
	if ok, _ := allowed("codeforces.com", Grants{"codeforces.com": 101}, 100); !ok {
		t.Fatal("exact grant")
	}
}
