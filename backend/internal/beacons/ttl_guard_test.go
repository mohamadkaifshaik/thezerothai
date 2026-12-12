package beacons

// The beacons TTL policies are what remove finished plans and their rows. This guard keeps the Terraform ttl_fields
// entries and the code's field names in step, so a rename on either side fails here rather than leaving documents for
// ever (audit P1-1). It reads the module's default; applying it is an owner step.

import (
	"os"
	"path/filepath"
	"regexp"
	"testing"
)

func TestBeaconTTLPoliciesAreInTerraform(t *testing.T) {
	raw, err := os.ReadFile(filepath.Join("..", "..", "..", "infra", "terraform", "modules", "firestore", "variables.tf"))
	if err != nil {
		t.Fatal(err)
	}
	for key, collection := range map[string]string{
		"beacons_expire_at":             beaconsCollection,
		"beacon_participants_expire_at": participantsSubcollection,
		"beacon_memberships_expire_at":  membershipsSubcollection,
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
