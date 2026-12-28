package realtime

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"golang.org/x/net/websocket"
)

func TestHubWebSocketAndFanout(t *testing.T) {
	now := time.Date(2026, 12, 8, 12, 0, 0, 0, time.UTC)
	hub := NewHub(nil, nil, func() time.Time { return now })
	hub.SetTypingAuthorizer(func(_ context.Context, sender, peer, conv string) bool {
		return sender == "alice" && peer == "bob" && conv == "conv-123"
	})

	verify := func(token string, _ time.Time) (string, error) {
		switch token {
		case "tok-alice":
			return "alice", nil
		case "tok-bob":
			return "bob", nil
		default:
			return "", errors.New("bad ticket")
		}
	}

	srv := httptest.NewServer(hub.WSHandler(verify))
	defer srv.Close()

	// Invalid ticket is rejected with 401.
	req, _ := http.NewRequest(http.MethodGet, srv.URL, nil)
	req.Header.Set("Sec-WebSocket-Protocol", Subprotocol+", "+TicketPrefix+"invalid")
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Fatalf("GET failed: %v", err)
	}
	_ = resp.Body.Close()
	if resp.StatusCode != http.StatusUnauthorized {
		t.Fatalf("expected 401, got %d", resp.StatusCode)
	}

	wsURL := "ws" + strings.TrimPrefix(srv.URL, "http")
	aliceConn, err := dialTicket(wsURL, srv.URL, "tok-alice")
	if err != nil {
		t.Fatalf("dial alice: %v", err)
	}
	defer aliceConn.Close()

	bobConn, err := dialTicket(wsURL, srv.URL, "tok-bob")
	if err != nil {
		t.Fatalf("dial bob: %v", err)
	}
	defer bobConn.Close()

	// Wait briefly for registration.
	deadline := time.Now().Add(time.Second)
	for time.Now().Before(deadline) {
		aOn, _ := hub.IsOnline("alice")
		bOn, _ := hub.IsOnline("bob")
		if aOn && bOn {
			break
		}
		time.Sleep(10 * time.Millisecond)
	}
	if on, _ := hub.IsOnline("bob"); !on {
		t.Fatalf("expected bob online")
	}

	// Broadcast an opaque MLS message hint to bob.
	hub.Broadcast(context.Background(), []string{"bob"}, Event{
		Type:           EventMessage,
		ConversationID: "conv-123",
		MessageID:      "msg-456",
		MlsGen:         1,
		MlsEpoch:       2,
	})

	var raw string
	_ = bobConn.SetReadDeadline(time.Now().Add(2 * time.Second))
	if err := websocket.Message.Receive(bobConn, &raw); err != nil {
		t.Fatalf("bob receive: %v", err)
	}
	var got Event
	if err := json.Unmarshal([]byte(raw), &got); err != nil {
		t.Fatalf("unmarshal: %v", err)
	}
	if got.Type != EventMessage || got.ConversationID != "conv-123" || got.MlsEpoch != 2 {
		t.Fatalf("unexpected event: %+v", got)
	}

	// Alice sends ephemeral typing indicator -> Bob receives it.
	typingJSON, _ := json.Marshal(Event{
		Type:           EventTyping,
		ConversationID: "conv-123",
		PeerUID:        "bob",
		Typing:         true,
	})
	if err := websocket.Message.Send(aliceConn, string(typingJSON)); err != nil {
		t.Fatalf("send typing: %v", err)
	}
	_ = bobConn.SetReadDeadline(time.Now().Add(2 * time.Second))
	if err := websocket.Message.Receive(bobConn, &raw); err != nil {
		t.Fatalf("bob receive typing: %v", err)
	}
	if err := json.Unmarshal([]byte(raw), &got); err != nil {
		t.Fatalf("unmarshal typing: %v", err)
	}
	if got.Type != EventTyping || !got.Typing || got.PeerUID != "alice" {
		t.Fatalf("unexpected typing event: %+v", got)
	}
}

// TestHubTypingNeedsAuthorizer pins that a typing frame reaches its peer only when the authorizer allows the pair and
// conversation, and that a hub without an authorizer drops every typing frame.
func TestHubTypingNeedsAuthorizer(t *testing.T) {
	cases := []struct {
		name string
		auth TypingAuthorizer
		conv string
		want bool
	}{
		{name: "no authorizer", auth: nil, conv: "conv-1", want: false},
		{name: "denied", auth: func(context.Context, string, string, string) bool { return false }, conv: "conv-1", want: false},
		{name: "allowed", auth: func(_ context.Context, s, p, c string) bool { return s == "alice" && p == "bob" && c == "conv-1" }, conv: "conv-1", want: true},
		{name: "other conversation", auth: func(_ context.Context, s, p, c string) bool { return c == "conv-1" }, conv: "conv-2", want: false},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			hub := NewHub(nil, nil, time.Now)
			if tc.auth != nil {
				hub.SetTypingAuthorizer(tc.auth)
			}
			verify := func(token string, _ time.Time) (string, error) {
				switch token {
				case "tok-alice":
					return "alice", nil
				case "tok-bob":
					return "bob", nil
				}
				return "", errors.New("bad ticket")
			}
			srv := httptest.NewServer(hub.WSHandler(verify))
			defer srv.Close()
			wsURL := "ws" + strings.TrimPrefix(srv.URL, "http")
			alice, err := dialTicket(wsURL, srv.URL, "tok-alice")
			if err != nil {
				t.Fatalf("dial alice: %v", err)
			}
			defer alice.Close()
			bob, err := dialTicket(wsURL, srv.URL, "tok-bob")
			if err != nil {
				t.Fatalf("dial bob: %v", err)
			}
			defer bob.Close()
			for deadline := time.Now().Add(time.Second); time.Now().Before(deadline); time.Sleep(10 * time.Millisecond) {
				if on, _ := hub.IsOnline("bob"); on {
					break
				}
			}
			frame, _ := json.Marshal(Event{Type: EventTyping, ConversationID: tc.conv, PeerUID: "bob", Typing: true})
			if err := websocket.Message.Send(alice, string(frame)); err != nil {
				t.Fatalf("send typing: %v", err)
			}
			// A ping after the typing frame: alice's pong proves the hub processed the typing frame first.
			ping, _ := json.Marshal(Event{Type: EventPing})
			if err := websocket.Message.Send(alice, string(ping)); err != nil {
				t.Fatalf("send ping: %v", err)
			}
			var raw string
			_ = alice.SetReadDeadline(time.Now().Add(2 * time.Second))
			if err := websocket.Message.Receive(alice, &raw); err != nil {
				t.Fatalf("alice pong: %v", err)
			}
			_ = bob.SetReadDeadline(time.Now().Add(200 * time.Millisecond))
			got := websocket.Message.Receive(bob, &raw) == nil
			if got != tc.want {
				t.Fatalf("bob received typing = %v, want %v (frame %q)", got, tc.want, raw)
			}
		})
	}
}
