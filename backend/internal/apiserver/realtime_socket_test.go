package apiserver

import (
	"context"
	"encoding/json"
	"log/slog"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"golang.org/x/net/websocket"

	"github.com/dzeroth/dzeroth/backend/internal/messaging"
	"github.com/dzeroth/dzeroth/backend/internal/realtime"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
)

// TestRealtimeSocket_ThroughTheWholeStack connects through every handler a real request passes, with the ticket the API mints: a
// middleware that hides the connection, or a ticket format that does not fit a header, breaks only here. REALTIME_WS is off everywhere.
func TestRealtimeSocket_ThroughTheWholeStack(t *testing.T) {
	key := []byte(strings.Repeat("k", 32))
	hub := realtime.NewHub(nil, slog.New(slog.DiscardHandler), nil)
	rt := newRouteTable(rejectingInterceptor(), denyInternal, slog.New(slog.DiscardHandler), "")
	rt.realtimeWS(hub, func(token string, now time.Time) (string, error) {
		return messaging.VerifyRealtimeTicket(key, token, now)
	})
	srv := httptest.NewServer(outerHandler(config.Config{}, rt))
	defer srv.Close()

	connect := func(expires time.Time) (*websocket.Conn, error) {
		ticket, err := messaging.MintRealtimeTicket(key, "alice", expires.Unix())
		if err != nil {
			t.Fatal(err)
		}
		cfg, err := websocket.NewConfig("ws"+strings.TrimPrefix(srv.URL, "http")+"/ws/messaging", srv.URL)
		if err != nil {
			t.Fatal(err)
		}
		cfg.Protocol = []string{realtime.Subprotocol, realtime.TicketPrefix + ticket}
		return websocket.DialConfig(cfg)
	}
	if c, err := connect(time.Now().Add(-time.Minute)); err == nil {
		_ = c.Close()
		t.Error("an expired ticket was accepted")
	}
	c, err := connect(time.Now().Add(time.Minute))
	if err != nil {
		t.Fatalf("connect: %v", err)
	}
	defer func() { _ = c.Close() }()

	// Sent until it arrives: the server registers the socket just after the client sees the handshake.
	got := make(chan realtime.Event, 1)
	go func() {
		var raw string
		var ev realtime.Event
		if websocket.Message.Receive(c, &raw) == nil && json.Unmarshal([]byte(raw), &ev) == nil {
			got <- ev
		}
	}()
	for deadline := time.After(5 * time.Second); ; {
		hub.Broadcast(context.Background(), []string{"alice"}, realtime.Event{Type: realtime.EventMessage, ConversationID: "c1"})
		select {
		case ev := <-got:
			if ev.Type != realtime.EventMessage || ev.ConversationID != "c1" {
				t.Errorf("event = %+v", ev)
			}
			return
		case <-deadline:
			t.Fatal("no event in 5 s")
		case <-time.After(20 * time.Millisecond):
		}
	}
}
