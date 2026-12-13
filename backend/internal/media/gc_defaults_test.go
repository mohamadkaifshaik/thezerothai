package media

import (
	"os"
	"regexp"
	"testing"
)

// varDefault returns the default of `variable "<name>"` in a Terraform variables file.
func varDefault(t *testing.T, src, name string) string {
	t.Helper()
	m := regexp.MustCompile(`(?s)variable "` + regexp.QuoteMeta(name) + `" \{.*?\n  default\s*=\s*"([a-z]*)"`).FindStringSubmatch(src)
	if m == nil {
		t.Fatalf("variable %q has no string default", name)
	}
	return m[1]
}

// Media garbage collection is on by default in every environment (media audit 2026-12-13, M-10). With the old defaults
// (off) a finalized image that is never attached, and every replaced avatar, lived forever. The sweep defaults to mark,
// never delete: raising it to delete stays a deliberate per-project step after a soak (docs/runbooks/media-gc-rollout.md).
// Avatar retirement is only safe because the media bucket's customTime lifecycle rule deletes what it tags, so this test
// also pins that rule; without it a tagged avatar would outlive its media document and escape the account eraser.
func TestMediaGCDefaultsAreOn(t *testing.T) {
	for _, env := range []string{"prod", "dev"} {
		raw, err := os.ReadFile("../../../infra/terraform/envs/" + env + "/variables.tf")
		if err != nil {
			t.Fatalf("read %s variables: %v", env, err)
		}
		src := string(raw)
		if got := varDefault(t, src, "media_orphan_sweep"); got != "mark" {
			t.Errorf("%s media_orphan_sweep default = %q, want mark (off keeps orphans forever; delete must follow a soak)", env, got)
		}
		if got := varDefault(t, src, "profile_media_retire"); got != "all" {
			t.Errorf("%s profile_media_retire default = %q, want all (replaced avatars otherwise live forever)", env, got)
		}
	}
	raw, err := os.ReadFile("../../../infra/terraform/modules/media-buckets/main.tf")
	if err != nil {
		t.Fatalf("read media-buckets module: %v", err)
	}
	rule := regexp.MustCompile(`(?s)lifecycle_rule\s*\{\s*condition\s*\{\s*days_since_custom_time\s*=\s*1\s*\}\s*action\s*\{\s*type\s*=\s*"Delete"`)
	if !rule.Match(raw) {
		t.Error("media-buckets has no days_since_custom_time = 1 Delete rule: profile_media_retire = all would tag avatars that are never deleted")
	}
}
