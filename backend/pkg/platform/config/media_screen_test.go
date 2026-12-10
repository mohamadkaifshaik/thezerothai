package config

import (
	"strings"
	"testing"
)

// TestLoad_MediaScreen: local by default with no URL; remote needs an https origin (http only in env local); anything
// else fails startup naming the variable.
func TestLoad_MediaScreen(t *testing.T) {
	tests := []struct {
		name, mode, url string
		wantMode        MediaScreenMode
		wantURL         string
		wantErr         string
	}{
		{name: "default local", wantMode: MediaScreenLocal},
		{name: "local ignores url", mode: "local", url: "not a url", wantMode: MediaScreenLocal},
		{name: "remote https", mode: "remote", url: "https://media-screen-abc.a.run.app", wantMode: MediaScreenRemote, wantURL: "https://media-screen-abc.a.run.app"},
		{name: "remote trailing slash", mode: "REMOTE", url: "https://media-screen-abc.a.run.app/", wantMode: MediaScreenRemote, wantURL: "https://media-screen-abc.a.run.app"},
		{name: "remote http in local", mode: "remote", url: "http://localhost:8081", wantMode: MediaScreenRemote, wantURL: "http://localhost:8081"},
		{name: "remote without url", mode: "remote", wantErr: "MEDIA_SCREEN_URL"},
		{name: "remote with path", mode: "remote", url: "https://x.a.run.app/sheet", wantErr: "MEDIA_SCREEN_URL"},
		{name: "remote with credentials", mode: "remote", url: "https://u:p@x.a.run.app", wantErr: "MEDIA_SCREEN_URL"},
		{name: "bad mode", mode: "elsewhere", wantErr: "MEDIA_SCREEN_MODE"},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			clearEnv(t)
			t.Setenv("ENV", "local")
			t.Setenv("MEDIA_SCREEN_MODE", tt.mode)
			t.Setenv("MEDIA_SCREEN_URL", tt.url)
			cfg, err := Load()
			if tt.wantErr != "" {
				if err == nil || !strings.Contains(err.Error(), tt.wantErr) {
					t.Fatalf("Load() error = %v, want it to name %s", err, tt.wantErr)
				}
				return
			}
			if err != nil {
				t.Fatal(err)
			}
			if cfg.MediaScreenMode != tt.wantMode || cfg.MediaScreenURL != tt.wantURL {
				t.Errorf("mode, url = %q, %q, want %q, %q", cfg.MediaScreenMode, cfg.MediaScreenURL, tt.wantMode, tt.wantURL)
			}
		})
	}
}

// Outside env local the media-screen URL must be https: an ID token is sent to it.
func TestParseMediaScreenURL_HTTPSOutsideLocal(t *testing.T) {
	if _, err := ParseMediaScreenURL(MediaScreenRemote, "prod", "http://media-screen.internal"); err == nil {
		t.Fatal("plain http accepted in prod")
	}
	if got, err := ParseMediaScreenURL(MediaScreenRemote, "prod", "https://m.a.run.app"); err != nil || got != "https://m.a.run.app" {
		t.Fatalf("got %q, %v", got, err)
	}
}
