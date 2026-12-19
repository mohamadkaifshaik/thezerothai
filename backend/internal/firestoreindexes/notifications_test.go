package firestoreindexes_test

import "testing"

// Notification rows are written on every fan-out and read only by createdAt (List, the badge, the export) and by the
// account-deletion scrub (actorIds array-contains, collection group). Every other field is stored, never filtered or
// ordered on, so its single-field indexes only cost index storage and write latency (audit P2-3): they are exempt.
// createdAt must keep its automatic indexes, and actorIds its collection-group array-contains.
func TestNotificationsRowIndexExemptions(t *testing.T) {
	_, path := locate(t)
	overrides := readOverrides(t, path)
	for _, f := range []string{"actor", "type", "postId", "beaconId", "communityId", "actorCount", "pushPending"} {
		o, ok := overrides[[2]string{"notifications", f}]
		if !ok {
			t.Errorf("notifications.%s has no exemption: no query filters or orders on it", f)
			continue
		}
		if len(o.Indexes) != 0 {
			t.Errorf("notifications.%s override keeps indexes %+v, want none", f, o.Indexes)
		}
	}
	if _, ok := overrides[[2]string{"notifications", "createdAt"}]; ok {
		t.Error("notifications.createdAt is overridden: List and the badge order and filter on it")
	}
	o, ok := overrides[[2]string{"notifications", "actorIds"}]
	if !ok {
		t.Fatal("notifications.actorIds lost its collection-group override: the deletion scrub needs it")
	}
	found := false
	for _, ix := range o.Indexes {
		if ix.ArrayConfig == "CONTAINS" && ix.QueryScope == "COLLECTION_GROUP" {
			found = true
		}
	}
	if !found {
		t.Errorf("notifications.actorIds indexes = %+v, want array-contains COLLECTION_GROUP", o.Indexes)
	}
}
