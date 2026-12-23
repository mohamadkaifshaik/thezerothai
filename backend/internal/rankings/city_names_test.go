package rankings

import "testing"

func TestCityNames_KeysAndScope(t *testing.T) {
	key := BoardKey(ScopeCity, "in.hyd", WindowWeek, CategoryAll)
	old := legacyBoardKey(key)
	if key != "city_in.hyd_week_all" || old != "district_in.hyd_week_all" || currentBoardKey(old) != key || currentBoardKey(key) != key {
		t.Fatalf("key %q, old %q, back %q", key, old, currentBoardKey(old))
	}
	if state := BoardKey(ScopeState, "IN-TG", WindowWeek, CategoryAll); currentBoardKey(state) != state || legacyBoardKey(state) != state {
		t.Fatalf("a state key was changed: %q", state)
	}

	// Only an edition published before the rename is read under the old keys.
	if got := (edition{generation: "g", slot: 1, legacyKeys: true}).boardID(key); got != "r1_"+old {
		t.Fatalf("old edition id = %q", got)
	}
	if got := (edition{generation: "g", slot: 1}).boardID(key); got != "r1_"+key {
		t.Fatalf("new edition id = %q", got)
	}

	// Links shared before the rename still resolve.
	for _, raw := range []string{"city", "district", "District"} {
		if s, ok := ParseScope(raw); !ok || s != ScopeCity {
			t.Errorf("ParseScope(%q) = %q, %v", raw, s, ok)
		}
	}
}
