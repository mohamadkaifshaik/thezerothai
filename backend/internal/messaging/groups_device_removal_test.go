package messaging

import (
	"slices"
	"testing"
)

// Audit P0 (PR 1.2): a removed key device leaves the member's device list and joins the pending removals.
func TestPendGroupDevice(t *testing.T) {
	g := GroupDoc{Devices: map[string][]string{"u1": {"d1", "d2"}, "u2": {"d3"}}, PendingDevices: []string{"old"}}
	if !pendGroupDevice(&g, "u1", "d1") {
		t.Fatal("d1 not moved")
	}
	if !slices.Equal(g.Devices["u1"], []string{"d2"}) || !slices.Equal(g.PendingDevices, []string{"old", "d1"}) {
		t.Fatalf("after d1: devices %v, pending %v", g.Devices, g.PendingDevices)
	}
	if pendGroupDevice(&g, "u1", "d1") {
		t.Fatal("a second move of d1 reported a change")
	}
	if pendGroupDevice(&g, "u1", "d3") {
		t.Fatal("another member's device moved under u1")
	}
	if !pendGroupDevice(&g, "u2", "d3") {
		t.Fatal("d3 not moved")
	}
	if _, ok := g.Devices["u2"]; ok {
		t.Fatalf("an empty device list stayed: %v", g.Devices)
	}
	if !slices.Equal(g.PendingDevices, []string{"old", "d1", "d3"}) {
		t.Fatalf("pending = %v", g.PendingDevices)
	}
}
