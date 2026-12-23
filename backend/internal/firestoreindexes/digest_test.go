package firestoreindexes_test

import "testing"

// The digest sweep (notifications.ListDigestSubscribers) finds its subscribers with a collection-group equality query,
// settings WHERE digestMode == mode. Automatic single-field indexes are COLLECTION scope only and the emulator ignores
// indexes, so without this override the query fails on a real project alone.
func TestSettingsDigestModeCollectionGroupIndex(t *testing.T) {
	_, path := locate(t)
	o, ok := readOverrides(t, path)[[2]string{"settings", "digestMode"}]
	if !ok {
		t.Fatal("settings.digestMode has no field override: the digest sweep's collection-group query needs one")
	}
	for _, ix := range o.Indexes {
		if ix.Order == "ASCENDING" && ix.QueryScope == "COLLECTION_GROUP" {
			return
		}
	}
	t.Errorf("settings.digestMode lacks an ascending COLLECTION_GROUP index; got %+v", o.Indexes)
}
