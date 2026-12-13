package media

import (
	"os"
	"regexp"
	"testing"
)

// GIF and video contact sheets are built off the API by default (media audit 4B.1): ffmpeg (wasm) on the API's CPU
// adds directly to every other RPC's latency while a video finalizes. Remote mode needs the media-screen service in
// the same environment, so this test pins both: the default and the module that creates the service.
func TestMediaScreenDefaultsToRemote(t *testing.T) {
	for _, env := range []string{"prod", "dev"} {
		raw, err := os.ReadFile("../../../infra/terraform/envs/" + env + "/variables.tf")
		if err != nil {
			t.Fatalf("read %s variables: %v", env, err)
		}
		if got := varDefault(t, string(raw), "media_screen_mode"); got != "remote" {
			t.Errorf("%s media_screen_mode default = %q, want remote", env, got)
		}
		main, err := os.ReadFile("../../../infra/terraform/envs/" + env + "/main.tf")
		if err != nil {
			t.Fatalf("read %s main: %v", env, err)
		}
		if !regexp.MustCompile(`source\s*=\s*"\.\./\.\./modules/cloud-run-media-screen"`).Match(main) {
			t.Errorf("%s has no cloud-run-media-screen module: remote mode would have no service to call", env)
		}
	}
}
