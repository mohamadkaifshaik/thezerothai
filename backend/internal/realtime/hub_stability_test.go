package realtime

import (
	"context"
	"encoding/json"
	"errors"
	"net/http/httptest"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"golang.org/x/net/websocket"
)

func stabilityServer(t *testing.T, hub *Hub) (wsURL, origin string) {
	t.Helper()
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
	t.Cleanup(srv.Close)
	return "ws" + strings.TrimPrefix(srv.URL, "http"), srv.URL
}

// dialTicket connects as an app does: the ticket travels as a second subprotocol, never in the address.
func dialTicket(wsURL, origin, ticket string) (*websocket.Conn, error) {
	cfg, err := websocket.NewConfig(wsURL, origin)
	if err != nil {
		return nil, err
	}
	cfg.Protocol = []string{Subprotocol, TicketPrefix + ticket}
	return websocket.DialConfig(cfg)
}

func dial(t *testing.T, wsURL, origin, ticket string) *websocket.Conn {
	t.Helper()
	c, err := dialTicket(wsURL, origin, ticket)
	if err != nil {
		t.Fatalf("dial %s: %v", ticket, err)
	}
	t.Cleanup(func() { _ = c.Close() })
	return c
}

func waitConns(t *testing.T, hub *Hub, uid string, n int) {
	t.Helper()
	for deadline := time.Now().Add(2 * time.Second); time.Now().Before(deadline); time.Sleep(10 * time.Millisecond) {
		hub.mu.RLock()
		got := len(hub.clients[uid])
		hub.mu.RUnlock()
		if got >= n {
			return
		}
	}
	t.Fatalf("%s never reached %d connections", uid, n)
}

func sendEvent(t *testing.T, c *websocket.Conn, ev Event) {
	t.Helper()
	b, _ := json.Marshal(ev)
	if err := websocket.Message.Send(c, string(b)); err != nil {
		t.Fatalf("send %s: %v", ev.Type, err)
	}
}

func recvEvent(c *websocket.Conn, wait time.Duration) (Event, bool) {
	var raw string
	_ = c.SetReadDeadline(time.Now().Add(wait))
	if err := websocket.Message.Receive(c, &raw); err != nil {
		return Event{}, false
	}
	var ev Event
	if err := json.Unmarshal([]byte(raw), &ev); err != nil {
		return Event{}, false
	}
	return ev, true
}

// TestHubPongOnlyToPingingSocket pins that a ping is answered on the socket that sent it, not on every socket of the
// same user (one ping from each of N sockets would otherwise produce N² pongs).
func TestHubPongOnlyToPingingSocket(t *testing.T) {
	hub := NewHub(nil, nil, time.Now)
	wsURL, origin := stabilityServer(t, hub)
	pinger := dial(t, wsURL, origin, "tok-alice")
	other1 := dial(t, wsURL, origin, "tok-alice")
	other2 := dial(t, wsURL, origin, "tok-alice")
	waitConns(t, hub, "alice", 3)

	sendEvent(t, pinger, Event{Type: EventPing})
	if ev, ok := recvEvent(pinger, 2*time.Second); !ok || ev.Type != EventPong {
		t.Fatalf("pinging socket: got %+v ok=%v, want a pong", ev, ok)
	}
	for i, c := range []*websocket.Conn{other1, other2} {
		if ev, ok := recvEvent(c, 200*time.Millisecond); ok {
			t.Fatalf("socket %d received %+v; only the pinging socket may get the pong", i+1, ev)
		}
	}
}

// TestHubTypingThrottleCoversRejectedFrames pins that the per-socket typing interval applies before the authorizer
// runs, so frames it rejects (an unknown conversation) cannot make it run once per frame.
func TestHubTypingThrottleCoversRejectedFrames(t *testing.T) {
	now := time.Date(2026, 12, 20, 12, 0, 0, 0, time.UTC)
	hub := NewHub(nil, nil, func() time.Time { return now }) // the clock never advances: one interval for the whole test
	var calls atomic.Int32
	hub.SetTypingAuthorizer(func(context.Context, string, string, string) bool {
		calls.Add(1)
		return false
	})
	wsURL, origin := stabilityServer(t, hub)
	alice := dial(t, wsURL, origin, "tok-alice")
	waitConns(t, hub, "alice", 1)

	for i := 0; i < 50; i++ {
		sendEvent(t, alice, Event{Type: EventTyping, ConversationID: "bogus", PeerUID: "bob", Typing: true})
	}
	// The pong proves every typing frame before it was processed.
	sendEvent(t, alice, Event{Type: EventPing})
	if ev, ok := recvEvent(alice, 2*time.Second); !ok || ev.Type != EventPong {
		t.Fatalf("no pong after typing frames: %+v ok=%v", ev, ok)
	}
	if got := calls.Load(); got != 1 {
		t.Fatalf("authorizer ran %d times for 50 frames inside one interval, want 1", got)
	}
}

// The request line is in Cloud Run's request log, so a ticket there is as good as no ticket.
func TestHubTakesTheTicketFromTheProtocolHeaderOnly(t *testing.T) {
	hub := NewHub(nil, nil, nil)
	wsURL, origin := stabilityServer(t, hub)
	if c, err := websocket.Dial(wsURL+"?ticket=tok-alice", "", origin); err == nil {
		_ = c.Close()
		t.Error("a ticket in the address was accepted")
	}
	for name, protocols := range map[string][]string{
		"no protocol name": {TicketPrefix + "tok-alice"},
		"no ticket":        {Subprotocol},
		"a bad ticket":     {Subprotocol, TicketPrefix + "nope"},
		"two tickets":      {Subprotocol, TicketPrefix + "tok-alice", TicketPrefix + "tok-bob"},
		"an empty ticket":  {Subprotocol, TicketPrefix},
		"another protocol": {"chat", TicketPrefix + "tok-alice"},
	} {
		cfg, err := websocket.NewConfig(wsURL, origin)
		if err != nil {
			t.Fatal(err)
		}
		cfg.Protocol = protocols
		if c, err := websocket.DialConfig(cfg); err == nil {
			_ = c.Close()
			t.Errorf("%s: accepted", name)
		}
	}
	c := dial(t, wsURL, origin, "tok-alice")
	// The answer names the protocol and does not repeat the ticket.
	if got := c.Config().Protocol; len(got) != 1 || got[0] != Subprotocol {
		t.Errorf("chosen protocol = %q", got)
	}
}
