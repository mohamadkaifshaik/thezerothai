package ticks

import (
	"context"
	"log/slog"
	"net/http"
	"strings"
	"time"

	"connectrpc.com/connect"
	"google.golang.org/protobuf/proto"
	"google.golang.org/protobuf/reflect/protoreflect"
)

// Lookup answers the tick of each uid in one call. A uid missing from the answer has no tick. identity.TickSource
// satisfies it.
type Lookup interface {
	TicksFor(ctx context.Context, uids []string) (map[string]Tick, error)
}

// NewInterceptor fills the ticks of every account in a unary response: it finds every dzeroth.common.v1.AuthorSnapshot
// and dzeroth.identity.v1.Profile at any depth, looks up the ticks of their user ids in one call, and sets verified
// (brand, gold) and subscription_verified (Plus, teal). It must see Firebase uids, so it runs inside the public-id
// translation.
//
//   - Ticks are served only to a request that is Capable (CapabilityHeader exactly capabilityValue) and for which enabled says
//     ticks are on for the caller (read from ctx). Not capable, off (or nil, or a nil lookup) sets both fields false on
//     every account and reads nothing, which also clears any stale stored verified.
//   - The lookup gets at most lookupTimeout of its own, so a slow store delays a response by that much at most.
//   - A lookup error (that timeout included) serves the response with both fields false everywhere and logs one
//     warning at log (nil means slog.Default()), or none when the request's context is already done; the RPC never
//     fails for ticks.
//   - A response type that cannot hold an account is not walked (reachability is cached per message type), an error
//     response passes through untouched, and streaming handlers are not intercepted.
func NewInterceptor(lookup Lookup, enabled func(context.Context) bool, log *slog.Logger) connect.UnaryInterceptorFunc {
	return newInterceptor(lookup, enabled, log, lookupTimeout)
}

// CapabilityHeader is the request header an app build sends when it draws ticks correctly (brand gold, Plus teal).
// Older builds draw verified and subscription_verified in the wrong colours, so a request without capabilityValue is
// served exactly as with the flag off. It carries no user data. The app sends it lowercase (x-dz-ticks); Go canonicalises the key.
const CapabilityHeader = "X-Dz-Ticks"

// capabilityValue goes up when the meaning of the colours changes. "1" was brand teal and Plus blue: a build that sends it
// would now paint Plus in the colour kept for a checked person, and a brand in the colour of Plus.
const capabilityValue = "2"

// Capable reports whether h says its app understands ticks: CapabilityHeader is exactly capabilityValue. Absent, empty,
// or any other value, an older or a newer one included, is not capable.
func Capable(h http.Header) bool {
	return h.Get(CapabilityHeader) == capabilityValue
}

// lookupTimeout bounds one response's tick lookup. It runs after the handler has finished, and lookup failures are
// not cached, so without it a slow Firestore would add its whole latency to every response that carries an account.
const lookupTimeout = 400 * time.Millisecond

// newInterceptor is NewInterceptor with the lookup's time limit as a parameter, so tests can make it short.
func newInterceptor(lookup Lookup, enabled func(context.Context) bool, log *slog.Logger, timeout time.Duration) connect.UnaryInterceptorFunc {
	if log == nil {
		log = slog.Default()
	}
	w := &walker{}
	return func(next connect.UnaryFunc) connect.UnaryFunc {
		return func(ctx context.Context, req connect.AnyRequest) (connect.AnyResponse, error) {
			resp, err := next(ctx, req)
			if err != nil || resp == nil {
				return resp, err
			}
			msg, ok := resp.Any().(proto.Message)
			if !ok || msg == nil {
				return resp, nil
			}
			m := msg.ProtoReflect()
			if !m.IsValid() || !w.reachable(m.Descriptor()) {
				return resp, nil
			}
			// The capability header is checked before the flag: an app that cannot draw ticks never costs a flag read.
			on := lookup != nil && enabled != nil && Capable(req.Header()) && enabled(ctx)
			w.fill(ctx, m, on, lookup, timeout, log, req.Spec().Procedure)
			return resp, nil
		}
	}
}

// target is one tick-carrying message and its fields.
type target struct {
	m protoreflect.Message
	f tickFields
}

// fill sets the ticks of every target within m: from lookup (given at most timeout) when on, otherwise (or on a
// lookup error) none.
func (w *walker) fill(ctx context.Context, m protoreflect.Message, on bool, lookup Lookup, timeout time.Duration, log *slog.Logger, procedure string) {
	found := w.collect(m, nil)
	if len(found) == 0 {
		return
	}
	targets := make([]target, 0, len(found))
	for _, tm := range found {
		if f, ok := fieldsOf(tm.Descriptor()); ok {
			targets = append(targets, target{m: tm, f: f})
		}
	}
	var got map[string]Tick
	if on {
		ids := make([]string, 0, len(targets))
		seen := make(map[string]struct{}, len(targets))
		for _, t := range targets {
			uid := t.m.Get(t.f.uid).String()
			if uid == "" {
				continue
			}
			if _, dup := seen[uid]; !dup {
				seen[uid] = struct{}{}
				ids = append(ids, uid)
			}
		}
		if len(ids) > 0 {
			lctx, cancel := context.WithTimeout(ctx, timeout)
			var err error
			got, err = lookup.TicksFor(lctx, ids)
			cancel()
			if err != nil {
				// A cancelled or timed-out request is the caller going away, not a failing lookup: no warning. The
				// request's ctx is checked, not lctx, so the lookup running out of its own time is still a warning.
				if ctx.Err() == nil {
					log.WarnContext(ctx, "ticks: lookup failed; serving the response without ticks",
						"procedure", procedure, "err", redact(err, ids))
				}
				got = nil
			}
		}
	}
	for _, t := range targets {
		tick := TickNone
		if uid := t.m.Get(t.f.uid).String(); uid != "" {
			tick = got[uid]
		}
		t.f.set(t.m, tick)
	}
}

// redact is err's text with every looked-up uid replaced, so the log never carries a user id even when the lookup's
// error quotes a document path. Only the error path pays for it.
func redact(err error, ids []string) string {
	pairs := make([]string, 0, 2*len(ids))
	for _, id := range ids {
		pairs = append(pairs, id, "<uid>")
	}
	return strings.NewReplacer(pairs...).Replace(err.Error())
}
