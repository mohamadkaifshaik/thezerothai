package communities

import (
	"encoding/json"
	"os"
	"testing"
)

// TestCategories_CompositeIndexesAreDeclared guards the two category directory queries: the emulator does not enforce composite
// indexes, so a missing one would only fail in a real project. Each must be in firebase/firestore.indexes.json.
func TestCategories_CompositeIndexesAreDeclared(t *testing.T) {
	raw, err := os.ReadFile("../../../firebase/firestore.indexes.json")
	if err != nil {
		t.Fatal(err)
	}
	var file struct {
		Indexes []struct {
			CollectionGroup string `json:"collectionGroup"`
			QueryScope      string `json:"queryScope"`
			Fields          []struct {
				FieldPath string `json:"fieldPath"`
				Order     string `json:"order"`
			} `json:"fields"`
		} `json:"indexes"`
	}
	if err := json.Unmarshal(raw, &file); err != nil {
		t.Fatal(err)
	}
	for _, order := range []string{"memberCount", "createdAt"} {
		want := [][2]string{{categoryField, "ASCENDING"}, {order, "DESCENDING"}, {"__name__", "DESCENDING"}}
		found := false
		for _, ix := range file.Indexes {
			if ix.CollectionGroup != communitiesCollection || ix.QueryScope != "COLLECTION" || len(ix.Fields) != len(want) {
				continue
			}
			match := true
			for i, f := range ix.Fields {
				if f.FieldPath != want[i][0] || f.Order != want[i][1] {
					match = false
				}
			}
			found = found || match
		}
		if !found {
			t.Errorf("no communities index %v", want)
		}
	}
}
