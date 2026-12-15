package main

import (
	_ "embed"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"strings"
)

//go:embed domains.json
var defaultsJSON []byte
var sitesFile = "/Library/StudyGate/websites.json"

type Sites map[string]string

func defaults() Sites {
	var lists map[string][]string
	if e := json.Unmarshal(defaultsJSON, &lists); e != nil {
		panic(e)
	}
	s := Sites{}
	for group, names := range lists {
		for _, name := range names {
			s[name] = group
		}
	}
	return s
}
func loadSites() (Sites, error) {
	b, e := os.ReadFile(sitesFile)
	if errors.Is(e, os.ErrNotExist) {
		return defaults(), nil
	}
	if e != nil {
		return nil, e
	}
	var s Sites
	if e = json.Unmarshal(b, &s); e != nil || s == nil {
		return nil, errors.New("invalid website settings")
	}
	return s, nil
}
func editSite(s Sites, old, name, group string) error {
	if old != "-" && (!valid(old) || s[old] == "") {
		return errors.New("site not found")
	}
	if group == "Remove" && old == "-" {
		return errors.New("select a site")
	}
	if group != "Remove" && group != "Math" && group != "Practice" && group != "CS" {
		return errors.New("invalid group")
	}
	if !valid(name) {
		return errors.New("invalid hostname")
	}
	if old != name && s[name] != "" {
		return errors.New("site already listed")
	}
	if (old == "polimi.it" && (name != old || group != "Math")) || (name == "www.polimi.it" && group != "Math" && group != "Remove") {
		return errors.New("Polimi is required for the startup check")
	}
	delete(s, old)
	if group != "Remove" {
		s[name] = group
	}
	return nil
}
func saveSite(old, name, group string) error {
	if os.Geteuid() != 0 {
		return errors.New("administrator required")
	}
	s, e := loadSites()
	if e != nil {
		return e
	}
	if e = editSite(s, old, name, group); e != nil {
		return e
	}
	return saveJSON(sitesFile, s)
}
func saveJSON(path string, value any) error {
	b, e := json.Marshal(value)
	if e != nil {
		return e
	}
	tmp, e := os.CreateTemp(filepath.Dir(path), ".study-")
	if e != nil {
		return e
	}
	defer os.Remove(tmp.Name())
	defer tmp.Close()
	if _, e = tmp.Write(b); e != nil {
		return e
	}
	if e = tmp.Chmod(0644); e != nil {
		return e
	}
	if e = tmp.Close(); e != nil {
		return e
	}
	return os.Rename(tmp.Name(), path)
}
func (s Sites) match(host string) string {
	for {
		if group, ok := s[host]; ok {
			return group
		}
		_, suffix, found := strings.Cut(host, ".")
		if !found {
			return ""
		}
		host = suffix
	}
}
