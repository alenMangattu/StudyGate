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
	if change("Practice", 15) == nil {
		t.Fatal("unprivileged approval")
	}
	if ok, _ := allowed("codeforces.com", Grants{"codeforces.com": 101}, 100); !ok {
		t.Fatal("exact grant")
	}
}

func TestDurations(t *testing.T) {
	for _, m := range []int{-1, 0, 1, 15, 30, 120, 1440, 1441} {
		end, err := deadline(100, m)
		if m < 1 || m > 1440 {
			if err == nil {
				t.Fatal(m)
			}
			continue
		}
		if err != nil || end != 100+int64(m)*60 {
			t.Fatal(m)
		}
		for k, h := range map[string]string{"Practice": "codeforces.com", "CS": "stackoverflow.com", "example.org": "example.org"} {
			g := Grants{k: end}
			if ok, _ := allowed(h, g, end-1); !ok {
				t.Fatal("early expiry", m, k)
			}
			if ok, _ := allowed(h, g, end); ok {
				t.Fatal("late expiry", m, k)
			}
		}
	}
}
func TestMain(m *testing.M) {
	dir, err := os.MkdirTemp("", "study-tests")
	if err != nil {
		panic(err)
	}
	sitesFile = dir + "/websites.json"
	state = dir + "/grants.json"
	result := m.Run()
	os.RemoveAll(dir)
	os.Exit(result)
}
func TestSiteEdits(t *testing.T) {
	defer os.Remove(sitesFile)
	s := defaults()
	check := func(old, h, group string, ok bool) {
		t.Helper()
		if err := editSite(s, old, h, group); err != nil {
			t.Fatal(err)
		}
		if err := saveJSON(sitesFile, s); err != nil {
			t.Fatal(err)
		}
		if got, _ := allowed("sub."+h, nil, 100); got != ok {
			t.Fatal(h, group)
		}
	}
	check("-", "example.org", "Math", true)
	check("-", "quiz.example.org", "Practice", false)
	if ok, _ := allowed("quiz.example.org", Grants{"Practice": 200}, 100); !ok {
		t.Fatal("grant")
	}
	check("example.org", "example.net", "Math", true)
	if ok, _ := allowed("example.org", nil, 100); ok {
		t.Fatal("previous name")
	}
	check("example.net", "example.net", "Remove", false)
	for _, h := range []string{"github.com", "bad;rm", "127.0.0.1", "*.example.org", "http://example.org"} {
		if editSite(s, "-", h, "Math") == nil {
			t.Fatal(h)
		}
	}
	if editSite(s, "polimi.it", "polimi.it", "Remove") == nil {
		t.Fatal("health check")
	}
	if os.Geteuid() != 0 && saveSite("-", "abc.org", "Math") == nil {
		t.Fatal("unprivileged save")
	}
}
