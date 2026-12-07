package firestoreindexes_test

import "testing"

// The explore_hidden account-deletion step scrubs other users' Not-interested records of a deleted author with a
// collection-group equality query (search.PurgeAuthorHiddenPage: exploreHidden WHERE authorId == uid). Automatic
// single-field indexes are COLLECTION scope only, and the emulator ignores indexes, so without the COLLECTION_GROUP
// ascending index on exploreHidden.authorId the query fails only in production. The override also keeps the automatic
// COLLECTION indexes (ascending, descending, array-contains): it adds an index, it removes none.
func TestExploreHiddenAuthorIDCollectionGroupIndex(t *testing.T) {
	_, path := locate(t)
	o, ok := readOverrides(t, path)[[2]string{"exploreHidden", "authorId"}]
	if !ok {
		t.Fatal("exploreHidden.authorId has no field override: the author scrub's collection-group query needs one")
	}
	want := map[[3]string]bool{
		{"ASCENDING", "", "COLLECTION_GROUP"}: false,
		{"ASCENDING", "", "COLLECTION"}:       false,
		{"DESCENDING", "", "COLLECTION"}:      false,
		{"", "CONTAINS", "COLLECTION"}:        false,
	}
	for _, ix := range o.Indexes {
		k := [3]string{ix.Order, ix.ArrayConfig, ix.QueryScope}
		if _, ok := want[k]; ok {
			want[k] = true
		}
	}
	for k, seen := range want {
		if !seen {
			t.Errorf("exploreHidden.authorId lacks the index %v (order, arrayConfig, queryScope); got %+v", k, o.Indexes)
		}
	}
}
