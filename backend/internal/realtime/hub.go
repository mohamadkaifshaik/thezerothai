// Package realtime provides a zero-knowledge WebSocket hub and Cloud Pub/Sub
// fan-out bridge for instant E2EE message/commit/welcome hints, ephemeral typing
// indicators, and online/last-seen presence.
package realtime

import (
	"context"
	"encoding/json"
	"fmt"
	"log/slog"
	"net/http"
	"strings"
	"sync"
	"time"

	"golang.org/x/net/websocket"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/cache"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/mw"
)

// EventType enumerates opaque real-time signals routed over /ws/messaging.
type EventType string

// MaxFrameBytes caps an inbound frame (x/net's default is 32 MB). Client frames are only ping and typing JSON.
const (
	MaxFrameBytes      = 4 << 10
	wsReadTimeout      = 90 * time.Second
	maxConnsPerUID     = 10
	maxLastSeenEntries = 10_000
	lastSeenTTL        = 24 * time.Hour
	typingMinInterval  = 1 * time.Second
)

const (
	EventMessage  EventType = "message"
	EventSync     EventType = "sync"
	EventCommit   EventType = "commit"
	EventWelcome  EventType = "welcome"
	EventTyping   EventType = "typing"
	EventPresence EventType = "presence"
	EventPing     EventType = "ping"
	EventPong     EventType = "pong"
)

// Event is the JSON frame exchanged over /ws/messaging and Cloud Pub/Sub.
// It carries only opaque metadata (conversation_id, mls_gen, mls_epoch, msg_id)
// — never plaintext or unencrypted message content.
type Event struct {
	Type           EventType `json:"type"`
	ConversationID string    `json:"conversation_id,omitempty"`
	MessageID      string    `json:"message_id,omitempty"`
	MlsGen         uint64    `json:"mls_gen,omitempty"`
	MlsEpoch       uint64    `json:"mls_epoch,omitempty"`
	// Ephemeral typing / presence fields (never persisted to Firestore).
	PeerUID        string `json:"peer_uid,omitempty"`
	Typing         bool   `json:"typing,omitempty"`
	Online         bool   `json:"online,omitempty"`
	LastSeenUnixMs int64  `json:"last_seen_unix_ms,omitempty"`
	SentAtUnixMs   int64  `json:"sent_at_unix_ms,omitempty"`
}

// FanoutEnvelope is published to Cloud Pub/Sub for cross-instance delivery.
type FanoutEnvelope struct {
	RecipientUIDs []string `json:"recipient_uids"`
	Event         Event    `json:"event"`
}

// Publisher sends FanoutEnvelopes to the cross-instance bus (Cloud Pub/Sub).
// When nil, Hub delivers locally in-process only.
type Publisher interface {
	PublishRealtime(ctx context.Context, env FanoutEnvelope) error
}

// TicketVerifier validates a short-lived HMAC WebSocket ticket and returns uid.
type TicketVerifier func(token string, now time.Time) (uid string, err error)

// Client represents one authenticated WebSocket connection for a user device.
type Client struct {
	uid  string
	send chan []byte
	done chan struct{}
	once sync.Once
}

// deliver queues ev for this one socket; a full send buffer drops it, as DeliverLocal does.
func (c *Client) deliver(ev Event) {
	raw, err := json.Marshal(ev)
	if err != nil {
		return
	}
	select {
	case c.send <- raw:
	default:
	}
}

func (c *Client) close() {
	c.once.Do(func() {
		close(c.done)
	})
}

// Hub manages local WebSocket connections, ephemeral presence, and cross-instance
// Cloud Pub/Sub fan-out.
type Hub struct {
	mu       sync.RWMutex
	clients  map[string]map[*Client]struct{}
	lastSeen *cache.LRU[string, int64]
	pub      Publisher
	now      func() time.Time
	log      *slog.Logger
	// typing decides whether a typing frame from sender may reach peer in conversationID. Nil drops every typing
	// frame: the socket's ticket proves who the sender is, not that sender and peer share the conversation.
	typing TypingAuthorizer
}

// TypingAuthorizer reports whether sender may show a typing indicator to peer in conversationID: both must be
// participants of that conversation and neither may block the other. It runs once per typing frame.
type TypingAuthorizer func(ctx context.Context, sender, peer, conversationID string) bool

// SetTypingAuthorizer installs the check typing frames must pass. Call it before serving; without it typing frames
// are dropped.
func (h *Hub) SetTypingAuthorizer(a TypingAuthorizer) {
	h.typing = a
}

// NewHub creates a realtime Hub. pub may be nil for single-instance/local mode.
func NewHub(pub Publisher, log *slog.Logger, now func() time.Time) *Hub {
	if log == nil {
		log = slog.Default()
	}
	if now == nil {
		now = time.Now
	}
	return &Hub{
		clients:  make(map[string]map[*Client]struct{}),
		lastSeen: cache.New[string, int64](maxLastSeenEntries, lastSeenTTL),
		pub:      pub,
		now:      now,
		log:      log,
	}
}

// Register adds a client for uid and marks uid online. Returns nil if uid already has maxConnsPerUID active sockets.
func (h *Hub) Register(uid string) *Client {
	c := &Client{
		uid:  uid,
		send: make(chan []byte, 64),
		done: make(chan struct{}),
	}
	h.mu.Lock()
	set := h.clients[uid]
	if len(set) >= maxConnsPerUID {
		h.mu.Unlock()
		return nil
	}
	if set == nil {
		set = make(map[*Client]struct{})
		h.clients[uid] = set
	}
	set[c] = struct{}{}
	h.mu.Unlock()
	return c
}

// Unregister removes a client and records last_seen if no other devices remain.
func (h *Hub) Unregister(c *Client) {
	if c == nil {
		return
	}
	c.close()
	h.mu.Lock()
	if set := h.clients[c.uid]; set != nil {
		delete(set, c)
		if len(set) == 0 {
			delete(h.clients, c.uid)
			h.lastSeen.Set(c.uid, h.now().UTC().UnixMilli())
		}
	}
	h.mu.Unlock()
}

// IsOnline reports whether uid has at least one active WebSocket connection on this instance.
func (h *Hub) IsOnline(uid string) (online bool, lastSeenUnixMs int64) {
	h.mu.RLock()
	active := len(h.clients[uid]) > 0
	h.mu.RUnlock()
	if active {
		return true, 0
	}
	ts, _ := h.lastSeen.Get(uid)
	return false, ts
}

// Broadcast publishes an event across instances via Cloud Pub/Sub (if configured)
// and delivers locally to any matching connected clients on this instance.
func (h *Hub) Broadcast(ctx context.Context, recipientUIDs []string, ev Event) {
	if len(recipientUIDs) == 0 {
		return
	}
	if ev.SentAtUnixMs == 0 {
		ev.SentAtUnixMs = h.now().UTC().UnixMilli()
	}
	if h.pub != nil {
		if err := h.pub.PublishRealtime(ctx, FanoutEnvelope{
			RecipientUIDs: recipientUIDs,
			Event:         ev,
		}); err != nil {
			h.log.WarnContext(ctx, "realtime_pubsub_publish_failed", "error", err.Error())
		}
		return
	}
	h.DeliverLocal(recipientUIDs, ev)
}

// DeliverLocal pushes an event to all currently connected sockets for recipientUIDs
// on this instance. Slow clients with full send buffers drop the hint (they will
// catch up via ordered sync on next tick/event).
func (h *Hub) DeliverLocal(recipientUIDs []string, ev Event) {
	raw, err := json.Marshal(ev)
	if err != nil {
		return
	}
	h.mu.RLock()
	defer h.mu.RUnlock()
	for _, uid := range recipientUIDs {
		for c := range h.clients[uid] {
			select {
			case c.send <- raw:
			default:
				// Non-blocking drop on slow consumer; MLS sync catches up cleanly.
			}
		}
	}
}

// PubSubPushHandler handles Cloud Pub/Sub push deliveries at /internal/pubsub/realtime-fanout.
func (h *Hub) PubSubPushHandler() http.Handler {
	type pushBody struct {
		Message struct {
			Data []byte `json:"data"`
		} `json:"message"`
	}
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodPost {
			w.WriteHeader(http.StatusMethodNotAllowed)
			return
		}
		var body pushBody
		if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 64<<10)).Decode(&body); err != nil {
			w.WriteHeader(http.StatusBadRequest)
			return
		}
		var env FanoutEnvelope
		if err := json.Unmarshal(body.Message.Data, &env); err != nil {
			w.WriteHeader(http.StatusBadRequest)
			return
		}
		h.DeliverLocal(env.RecipientUIDs, env.Event)
		w.WriteHeader(http.StatusNoContent)
	})
}

// A client connects with two subprotocols: Subprotocol, and TicketPrefix followed by its ticket. It is the one header a browser lets a
// page set on a WebSocket. The ticket is never read from the address: Cloud Run logs every address.
const (
	Subprotocol  = "dzeroth.v1"
	TicketPrefix = "ticket."
)

// ticketFrom returns the ticket of a handshake, or "" unless it offers Subprotocol and exactly one ticket.
func ticketFrom(r *http.Request) string {
	ticket, named := "", false
	for p := range strings.SplitSeq(strings.Join(r.Header.Values("Sec-WebSocket-Protocol"), ","), ",") {
		p = strings.TrimSpace(p)
		if t, ok := strings.CutPrefix(p, TicketPrefix); ok {
			if ticket != "" {
				return ""
			}
			ticket = t
		}
		named = named || p == Subprotocol
	}
	if !named {
		return ""
	}
	return ticket
}

// WSHandler upgrades /ws/messaging after verifying the ticket of ticketFrom.
func (h *Hub) WSHandler(verify TicketVerifier) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		uid, err := verify(ticketFrom(r), h.now())
		if err != nil || uid == "" {
			http.Error(w, "unauthorized", http.StatusUnauthorized)
			return
		}
		h.mu.RLock()
		atCap := len(h.clients[uid]) >= maxConnsPerUID
		h.mu.RUnlock()
		if atCap {
			http.Error(w, "too many connections", http.StatusTooManyRequests)
			return
		}
		wsServer := websocket.Server{
			Handshake: func(c *websocket.Config, _ *http.Request) error {
				c.Protocol = []string{Subprotocol} // the answer never repeats the ticket
				return nil
			},
			Handler: func(conn *websocket.Conn) {
				conn.MaxPayloadBytes = MaxFrameBytes
				// Clear any http.Server ReadTimeout/WriteTimeout deadlines inherited across Hijack.
				_ = conn.SetDeadline(time.Time{})
				client := h.Register(uid)
				if client == nil {
					_ = conn.Close()
					return
				}
				defer func() {
					h.Unregister(client)
					_ = conn.Close()
				}()

				// Writer goroutine. A panic here is outside every request's recovery and would end the process.
				go func() {
					defer func() {
						if v := recover(); v != nil {
							mw.ReportError(context.Background(), h.log, "realtime/ws_writer", fmt.Errorf("panic of type %T", v))
							client.close()
							_ = conn.Close()
						}
					}()
					for {
						select {
						case msg := <-client.send:
							_ = conn.SetWriteDeadline(time.Now().Add(10 * time.Second))
							if err := websocket.Message.Send(conn, string(msg)); err != nil {
								client.close()
								_ = conn.Close()
								return
							}
						case <-client.done:
							return
						}
					}
				}()

				// Reader loop: handles ping and ephemeral typing signals with a sliding read deadline.
				var lastTyping time.Time
				for {
					_ = conn.SetReadDeadline(time.Now().Add(wsReadTimeout))
					var raw string
					if err := websocket.Message.Receive(conn, &raw); err != nil {
						return
					}
					var ev Event
					if err := json.Unmarshal([]byte(raw), &ev); err != nil {
						continue
					}
					switch ev.Type {
					case EventPing:
						// Answer only the socket that pinged: the user's other sockets did not ask (N sockets pinging
						// would otherwise cost N² pongs).
						client.deliver(Event{
							Type:         EventPong,
							SentAtUnixMs: h.now().UTC().UnixMilli(),
						})
					case EventTyping:
						if ev.PeerUID == "" || ev.ConversationID == "" || ev.PeerUID == uid || h.typing == nil {
							continue
						}
						// The interval is charged before the authorizer runs, so frames it rejects cannot make it run
						// (and read) once per frame.
						now := h.now()
						if !lastTyping.IsZero() && now.Sub(lastTyping) < typingMinInterval {
							continue
						}
						lastTyping = now
						if h.typing(r.Context(), uid, ev.PeerUID, ev.ConversationID) {
							h.Broadcast(r.Context(), []string{ev.PeerUID}, Event{
								Type:           EventTyping,
								ConversationID: ev.ConversationID,
								PeerUID:        uid,
								Typing:         ev.Typing,
							})
						}
					}
				}
			},
		}
		wsServer.ServeHTTP(w, r)
	})
}
