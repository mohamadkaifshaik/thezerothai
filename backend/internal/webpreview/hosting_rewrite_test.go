package webpreview

import (
	"encoding/json"
	"os"
	"regexp"
	"strings"
	"testing"
)

// Every leaderboard link the app shares must reach the API: Firebase Hosting answers a path no rewrite matches with the
// app shell, which has no preview. The scopes are the app's (app_router.dart) and rankings.ParseScope's.
func TestHostingRewrite_CoversEveryRankingsScope(t *testing.T) {
	raw, err := os.ReadFile("../../../firebase.json")
	if err != nil {
		t.Fatal(err)
	}
	var cfg struct {
		Hosting struct {
			Rewrites []struct {
				Regex string `json:"regex"`
				Run   *struct {
					ServiceID string `json:"serviceId"`
				} `json:"run"`
			} `json:"rewrites"`
		} `json:"hosting"`
	}
	if err := json.Unmarshal(raw, &cfg); err != nil {
		t.Fatal(err)
	}
	var rankings []*regexp.Regexp
	for _, r := range cfg.Hosting.Rewrites {
		if strings.Contains(r.Regex, "/rankings/") && r.Run != nil && r.Run.ServiceID == "api" {
			rankings = append(rankings, regexp.MustCompile(r.Regex))
		}
	}
	if len(rankings) == 0 {
		t.Fatal("firebase.json has no rankings rewrite to the api service")
	}
	for _, path := range []string{
		"/rankings/city/IN-TG-HYD/week/all", "/rankings/district/IN-TG-HYD/week/all", "/rankings/state/IN-TG/month/posts",
		"/rankings/country/IN/week/videos", "/rankings/global/GLOBAL/week/all", "/rankings/creator/someone",
	} {
		matched := false
		for _, re := range rankings {
			matched = matched || re.MatchString(path)
		}
		if !matched {
			t.Errorf("no rankings rewrite matches %s", path)
		}
	}
}
