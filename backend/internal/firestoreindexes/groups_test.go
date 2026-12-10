package firestoreindexes_test

import (
	"encoding/json"
	"os"
	"testing"
)

// ListGroups (messaging.FirestoreRepo.ListGroups: groups WHERE members array-contains uid ORDER BY updatedAt DESC) needs
// the COLLECTION composite index members CONTAINS + updatedAt DESCENDING. The group messages' own queries (createdAt,
// updatedAt, senderId, targets) use automatic single-field indexes, so none of those fields may be exempted.
func TestGroupsIndexes(t *testing.T) {
	_, path := locate(t)
	raw, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	type field struct{ FieldPath, Order, ArrayConfig string }
	var f struct {
		Indexes []struct {
			CollectionGroup, QueryScope string
			Fields                      []field
		}
	}
	if err := json.Unmarshal(raw, &f); err != nil {
		t.Fatalf("parse %s: %v", path, err)
	}
	found := false
	for _, ix := range f.Indexes {
		if ix.CollectionGroup == "groups" && ix.QueryScope == "COLLECTION" && len(ix.Fields) == 2 &&
			ix.Fields[0] == (field{FieldPath: "members", ArrayConfig: "CONTAINS"}) && ix.Fields[1] == (field{FieldPath: "updatedAt", Order: "DESCENDING"}) {
			found = true
		}
	}
	if !found {
		t.Errorf("no COLLECTION composite index on groups members CONTAINS + updatedAt DESCENDING in %s", path)
	}
	ov := readOverrides(t, path)
	for _, fp := range []string{"createdAt", "updatedAt", "senderId", "targets"} {
		if _, ok := ov[[2]string{"groupMessages", fp}]; ok {
			t.Errorf("groupMessages.%s is exempted, but a group query needs its single-field index", fp)
		}
	}
	if _, ok := ov[[2]string{"groups", "members"}]; ok {
		t.Error("groups.members is exempted, but the eraser and the export query it")
	}
	// Encrypted groups: catch-up orders commits by epoch and lists welcomes by deviceId (automatic indexes), and the
	// retention sweep needs groupMessages.ctExpireAt ASCENDING at COLLECTION_GROUP scope.
	for _, k := range [][2]string{{"groupCommits", "epoch"}, {"groupWelcomes", "deviceId"}} {
		if _, ok := ov[k]; ok {
			t.Errorf("%s.%s is exempted, but a group query needs its single-field index", k[0], k[1])
		}
	}
	ct, ok := ov[[2]string{"groupMessages", "ctExpireAt"}]
	if !ok || len(ct.Indexes) != 1 || ct.Indexes[0].Order != "ASCENDING" || ct.Indexes[0].QueryScope != "COLLECTION_GROUP" {
		t.Errorf("groupMessages.ctExpireAt override = %+v, want one ASCENDING COLLECTION_GROUP index (the group ciphertext sweep)", ct)
	}
}
