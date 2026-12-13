package messaging

// MLS commits and welcomes (1:1 and group) expire only through the Firestore TTL policies on expireAt (the code never
// deletes them except with a conversation, a group or an account). This guard keeps the Terraform `ttl_fields` entries
// and the code's collection and field names in step, so a rename on either side fails here rather than keeping
// handshake data for ever. It reads the module's default; applying it is a human `terraform apply`.

import (
	"os"
	"path/filepath"
	"reflect"
	"regexp"
	"testing"
)

func TestMLSHandshakeTTLFieldsAreInTerraform(t *testing.T) {
	raw, err := os.ReadFile(filepath.Join("..", "..", "..", "infra", "terraform", "modules", "firestore", "variables.tf"))
	if err != nil {
		t.Fatal(err)
	}
	for _, c := range []struct {
		entry, collection string
		doc               any
	}{
		{"mls_commits_expire_at", commitsCollection, CommitDoc{}},
		{"mls_dm_welcomes_expire_at", dmWelcomesCollection, WelcomeDoc{}},
		{"mls_group_commits_expire_at", groupCommitsCollection, GroupCommitDoc{}},
		{"mls_group_welcome_data_expire_at", groupWelcomeDataCollection, GroupWelcomeDataDoc{}},
		{"mls_group_welcomes_expire_at", groupWelcomesCollection, GroupWelcomeDoc{}},
	} {
		m := regexp.MustCompile(`(?s)` + c.entry + `\s*=\s*\{\s*collection\s*=\s*"([^"]+)"\s*field\s*=\s*"([^"]+)"\s*\}`).FindSubmatch(raw)
		if m == nil {
			t.Errorf("variables.tf has no %s entry in ttl_fields", c.entry)
			continue
		}
		f, ok := reflect.TypeOf(c.doc).FieldByName("ExpireAt")
		if !ok {
			t.Errorf("%T has no ExpireAt", c.doc)
			continue
		}
		if string(m[1]) != c.collection || string(m[2]) != f.Tag.Get("firestore") {
			t.Errorf("%s = %s.%s, want %s.%s", c.entry, m[1], m[2], c.collection, f.Tag.Get("firestore"))
		}
	}
	if CommitRetention.Hours() != 30*24 || WelcomeRetention.Hours() != 30*24 {
		t.Errorf("retention = %v / %v, want 30 days (global constraints, Retention)", CommitRetention, WelcomeRetention)
	}
}
