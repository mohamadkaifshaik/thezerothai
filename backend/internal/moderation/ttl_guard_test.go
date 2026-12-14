package moderation

// Closed reports, their copied messages and closed cases are removed by TTL policies. This guard keeps the Terraform
// ttl_fields entries and the code's collection names in step, so a rename on either side fails here rather than
// leaving documents for ever. It reads the module's default; applying it is an owner step.

import (
	"os"
	"path/filepath"
	"regexp"
	"testing"
)

func TestModerationTTLPoliciesAreInTerraform(t *testing.T) {
	raw, err := os.ReadFile(filepath.Join("..", "..", "..", "infra", "terraform", "modules", "firestore", "variables.tf"))
	if err != nil {
		t.Fatal(err)
	}
	for key, collection := range map[string]string{
		"reports_expire_at":          reportsCollection,
		"report_evidence_expire_at":  evidenceSubcollection,
		"moderation_cases_expire_at": casesCollection,
		"enforcements_expire_at":     enforcementsCollection,
	} {
		m := regexp.MustCompile(`(?s)` + key + `\s*=\s*\{\s*collection\s*=\s*"([^"]+)"\s*field\s*=\s*"([^"]+)"\s*\}`).FindSubmatch(raw)
		if m == nil {
			t.Errorf("variables.tf has no %s entry in ttl_fields", key)
			continue
		}
		if string(m[1]) != collection || string(m[2]) != "expireAt" {
			t.Errorf("%s = %s.%s, want %s.expireAt", key, m[1], m[2], collection)
		}
	}
}
