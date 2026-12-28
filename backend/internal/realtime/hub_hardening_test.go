package realtime

import (
	"net/http"
	"net/http/httptest"
	"testing"
	"time"
)

func TestHub_PerUIDConnectionCapAndLastSeen(t *testing.T) {
	now := time.Date(2026, 12, 13, 12, 0, 0, 0, time.UTC)
	hub := NewHub(nil, nil, func() time.Time { return now })

	clients := make([]*Client, 0, maxConnsPerUID)
	for range maxConnsPerUID {
		c := hub.Register("u1")
		if c == nil {
			t.Fatalf("expected registration to succeed under cap")
		}
		clients = append(clients, c)
	}
	if extra := hub.Register("u1"); extra != nil {
		t.Fatalf("expected nil registration above maxConnsPerUID (%d)", maxConnsPerUID)
	}

	// WSHandler rejects excess connections with 429 Too Many Requests before upgrading.
	h := hub.WSHandler(func(_ string, _ time.Time) (string, error) { return "u1", nil })
	rec := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodGet, "/ws/messaging", nil)
	req.Header.Set("Sec-WebSocket-Protocol", Subprotocol+", "+TicketPrefix+"ok")
	h.ServeHTTP(rec, req)
	if rec.Code != http.StatusTooManyRequests {
		t.Fatalf("status = %d, want 429", rec.Code)
	}

	// Unregistering all clients records lastSeen in bounded LRU.
	for _, c := range clients {
		hub.Unregister(c)
	}
	online, lastSeen := hub.IsOnline("u1")
	if online || lastSeen != now.UTC().UnixMilli() {
		t.Fatalf("IsOnline = (%v, %d), want (false, %d)", online, lastSeen, now.UTC().UnixMilli())
	}
}
