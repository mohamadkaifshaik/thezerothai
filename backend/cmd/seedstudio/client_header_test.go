package main

import (
	"os"
	"regexp"
	"strings"
	"testing"
)

// Seed Studio speaks to the API as the web app of today, so its level is the app's kClientLevel: a lower one would lose
// messaging once a CLIENT_FLOOR_* is raised.
func TestCurrentClientHeader_IsTheAppsLevel(t *testing.T) {
	src, err := os.ReadFile("../../../app/lib/core/app_build.dart")
	if err != nil {
		t.Fatal(err)
	}
	m := regexp.MustCompile(`(?m)^const int kClientLevel = (\d+);$`).FindSubmatch(src)
	if m == nil {
		t.Fatal("kClientLevel not found in app_build.dart")
	}
	want := "web/" + string(m[1])
	if currentClientHeader != want {
		t.Errorf("currentClientHeader = %q, the app sends %q", currentClientHeader, want)
	}
	for env, p := range DefaultProfiles() {
		if p.ClientHeader != want {
			t.Errorf("%s profile sends %q, want %q", env, p.ClientHeader, want)
		}
	}
	js, err := os.ReadFile("web/app.js")
	if err != nil {
		t.Fatal(err)
	}
	if n := strings.Count(string(js), `|| "`+want+`"`); n != 2 {
		t.Errorf("web/app.js falls back to %q %d times, want 2", want, n)
	}
}
