package main

import (
	"context"
	"encoding/json"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

// "Run now" on a prod queue item is locked until prod is unlocked, even while another environment is active: the item
// runs against its own environment, so that is the lock that counts.
func TestRunQueueItemChecksTheItemsEnvironment(t *testing.T) {
	_, v, q, h := newTestServer(t)
	ran := 0
	q.SetExecutor(func(_ context.Context, _ *QueueItem) (string, error) { ran++; return "ok", nil })
	item, err := q.Enqueue(QueueItem{Env: EnvProd, Kind: "post", SourceRowID: "p1", DueAt: time.Now().Add(time.Hour)})
	if err != nil {
		t.Fatal(err)
	}
	if v.ActiveEnv() == EnvProd {
		t.Fatal("test wants a non-prod active env")
	}
	if rec := postJSON(t, h, "/api/queue/run", `{"id":"`+item.ID+`"}`); rec.Code != http.StatusForbidden || ran != 0 {
		t.Fatalf("locked prod item from %s: %d %s (ran %d), want 403", v.ActiveEnv(), rec.Code, rec.Body.String(), ran)
	}
	if rec := postJSON(t, h, "/api/queue/run", `{"id":"nope"}`); rec.Code != http.StatusNotFound {
		t.Fatalf("unknown item: %d, want 404", rec.Code)
	}
	// Unlocked (prod active and its project ID confirmed): it runs.
	_ = v.SetEnv(EnvProd, nil, "")
	_, profiles, _ := v.Profiles()
	if rec := postJSON(t, h, "/api/prod/confirm", `{"projectId":"`+profiles[EnvProd].ProjectID+`"}`); rec.Code != http.StatusOK {
		t.Fatalf("confirm: %d", rec.Code)
	}
	if rec := postJSON(t, h, "/api/queue/run", `{"id":"`+item.ID+`"}`); rec.Code != http.StatusOK || ran != 1 {
		t.Fatalf("unlocked prod item: %d %s (ran %d)", rec.Code, rec.Body.String(), ran)
	}
}

// A dev or emulator profile edited to prod's project or API is never reset.
func TestResetRefusesAProfilePointingAtProd(t *testing.T) {
	srv, v, _, h := newTestServer(t)
	_, profiles, _ := v.Profiles()
	prod := profiles[EnvProd]
	for name, edit := range map[string]func(p *EnvProfile){
		"project": func(p *EnvProfile) { p.ProjectID = " " + strings.ToUpper(prod.ProjectID) },
		"api":     func(p *EnvProfile) { p.APIURL = prod.APIURL + "/" },
	} {
		t.Run(name, func(t *testing.T) {
			dev := profiles[EnvDev]
			edit(&dev)
			if err := v.SetEnv(EnvDev, &dev, ""); err != nil {
				t.Fatal(err)
			}
			if reason := srv.resetRefusal(v.ActiveProfile()); reason == "" {
				t.Fatal("a dev profile pointing at prod may be reset")
			}
			if rec := postJSON(t, h, "/api/reset", `{"confirm":"dev"}`); rec.Code != http.StatusForbidden {
				t.Fatalf("reset: %d, want 403", rec.Code)
			}
			var prev struct {
				Allowed bool   `json:"allowed"`
				Reason  string `json:"reason"`
			}
			if err := json.Unmarshal(getJSON(t, h, "/api/reset/preview").Body.Bytes(), &prev); err != nil || prev.Allowed || prev.Reason == "" {
				t.Fatalf("preview = %+v %v", prev, err)
			}
			_ = v.SetEnv(EnvDev, ptr(profiles[EnvDev]), "")
		})
	}
	if reason := srv.resetRefusal(profiles[EnvEmulator]); reason != "" {
		t.Fatalf("the default emulator profile is refused: %s", reason)
	}
}

// The prod lock holds for whatever writes to prod, not only for the profile named prod: a dev or emulator profile edited to
// prod's project or API may not write, neither from the dashboard nor from the queue worker.
func TestWritesAreRefusedForAProfilePointingAtProd(t *testing.T) {
	srv, v, q, h := newTestServer(t)
	_, profiles, _ := v.Profiles()
	prod := profiles[EnvProd]
	item, err := q.Enqueue(QueueItem{Env: EnvDev, Kind: "post", SourceRowID: "p1", DueAt: time.Now().Add(-time.Minute)})
	if err != nil {
		t.Fatal(err)
	}
	for name, edit := range map[string]func(p *EnvProfile){
		"project": func(p *EnvProfile) { p.ProjectID = prod.ProjectID },
		"api":     func(p *EnvProfile) { p.APIURL = prod.APIURL + "/" },
	} {
		t.Run(name, func(t *testing.T) {
			dev := profiles[EnvDev]
			edit(&dev)
			if err := v.SetEnv(EnvDev, &dev, ""); err != nil {
				t.Fatal(err)
			}
			for path, body := range map[string]string{
				"/api/compose/post": `{"accountKey":"acc01","text":"hello"}`,
				"/api/queue/run":    `{"id":"` + item.ID + `"}`,
			} {
				if rec := postJSON(t, h, path, body); rec.Code != http.StatusForbidden || !strings.Contains(rec.Body.String(), "production") {
					t.Fatalf("%s: %d %s, want 403 naming production", path, rec.Code, rec.Body.String())
				}
			}
			if env := srv.QueueEnv(); env != "" {
				t.Fatalf("the queue worker may run %q items", env)
			}
		})
	}
	_ = v.SetEnv(EnvDev, ptr(profiles[EnvDev]), "")
	if env := srv.QueueEnv(); env != EnvDev {
		t.Fatalf("the worker's environment = %q, want dev again", env)
	}
}

func ptr[T any](v T) *T { return &v }

// Only a reset or a sync runs at a time.
func TestResetAndSyncShareOneJobSlot(t *testing.T) {
	srv, _, _, _ := newTestServer(t)
	job, _, err := srv.startJob(jobSync, EnvEmulator, true)
	if err != nil {
		t.Fatal(err)
	}
	if _, _, err := srv.startJob(jobReset, EnvEmulator, false); err == nil || !strings.Contains(err.Error(), "sync is already running") {
		t.Fatalf("second job: %v, want refused", err)
	}
	job.finish()
	if _, _, err := srv.startJob(jobReset, EnvEmulator, false); err != nil {
		t.Fatalf("after the sync finished: %v", err)
	}
}

// Workbook files must stay inside the media folder.
func TestResolveMediaPathStaysInTheMediaFolder(t *testing.T) {
	root := t.TempDir()
	outside := t.TempDir()
	if err := os.WriteFile(filepath.Join(root, "a.jpg"), []byte("x"), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(outside, "secret"), []byte("x"), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(filepath.Join(outside, "secret"), filepath.Join(root, "link.jpg")); err != nil {
		t.Fatal(err)
	}
	for _, ok := range []string{"a.jpg", filepath.Join(root, "a.jpg"), "sub/../a.jpg"} {
		if got, err := resolveMediaPath(root, ok); err != nil || got != filepath.Join(root, "a.jpg") {
			t.Errorf("%q: %q %v, want the file in the media folder", ok, got, err)
		}
	}
	for _, bad := range []string{"../" + filepath.Base(outside) + "/secret", filepath.Join(outside, "secret"), "link.jpg", "/etc/passwd"} {
		if got, err := resolveMediaPath(root, bad); err == nil {
			t.Errorf("%q resolved to %q, want refused", bad, got)
		}
	}
	if _, err := resolveMediaPath("", "a.jpg"); err == nil || !strings.Contains(err.Error(), "media folder") {
		t.Errorf("no media folder: %v, want an error", err)
	}
	if msg := checkMediaFile(root, "missing.jpg"); !strings.Contains(msg, "not found") {
		t.Errorf("missing file: %q", msg)
	}
	if msg := checkMediaFile(root, "a.jpg"); msg != "" {
		t.Errorf("existing file: %q", msg)
	}
}

// The snippet never prints a list longer than its Terraform variable allows, nor a variable Terraform does not declare.
func TestDevAllowlistSnippetRespectsLimits(t *testing.T) {
	_, v, _, _ := newTestServer(t)
	for i := range 25 {
		key := "acc" + string(rune('a'+i))
		if err := v.UpsertAccount(EnvDev, VaultAccount{AccountKey: key, UID: "uid-" + key}); err != nil {
			t.Fatal(err)
		}
	}
	snippet := v.DevAllowlistSnippet(EnvDev)
	count := func(name string) int {
		for _, line := range strings.Split(snippet, "\n") {
			if strings.HasPrefix(line, name+" = ") {
				return len(strings.Split(strings.Trim(strings.TrimPrefix(line, name+" = "), `"`), ","))
			}
		}
		return -1
	}
	if n := count("suggested_user_ids"); n != maxSuggestedUserIDs {
		t.Errorf("suggested_user_ids lists %d, want %d", n, maxSuggestedUserIDs)
	}
	if n := count("community_creators"); n != maxCommunityCreator {
		t.Errorf("community_creators lists %d, want %d", n, maxCommunityCreator)
	}
	if strings.Contains(snippet, "seed_account_uids") {
		t.Errorf("the snippet still sets seed_account_uids:\n%s", snippet)
	}
	if strings.Contains(snippet, "_allowlist = ") || strings.Contains(snippet, "feature_articles") {
		t.Errorf("snippet prints a dev allowlist or an undeclared variable:\n%s", snippet)
	}
	if !strings.Contains(snippet, `feature_posts = "on"`) {
		t.Errorf("snippet does not turn the dev flags on:\n%s", snippet)
	}
	if strings.Contains(v.DevAllowlistSnippet(EnvProd), "feature_posts") {
		t.Error("the prod snippet turns dev flags on")
	}
}

// SetEnv refuses a profile for an environment Seed Studio does not know.
func TestSetEnvRejectsUnknownProfile(t *testing.T) {
	_, v, _, _ := newTestServer(t)
	if err := v.SetEnv("", &EnvProfile{Name: "staging", APIURL: "https://x"}, ""); err == nil {
		t.Fatal("an unknown profile name was accepted")
	}
	if _, profiles, _ := v.Profiles(); len(profiles) != 3 {
		t.Fatalf("profiles = %v", profiles)
	}
}
