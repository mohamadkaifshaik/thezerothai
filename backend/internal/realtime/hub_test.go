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
	resp, err := http.Get(srv.URL + "?ticket=invalid")
	if err != nil {
		t.Fatalf("GET failed: %v", err)
	}
	_ = resp.Body.Close()
	if resp.StatusCode != http.StatusUnauthorized {
		t.Fatalf("expected 401, got %d", resp.StatusCode)
	}

	wsURL := "ws" + strings.TrimPrefix(srv.URL, "http")
	aliceConn, err := websocket.Dial(wsURL+"?ticket=tok-alice", "", srv.URL)
	if err != nil {
		t.Fatalf("dial alice: %v", err)
	}
	defer aliceConn.Close()

	bobConn, err := websocket.Dial(wsURL+"?ticket=tok-bob", "", srv.URL)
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
