package ticks

import (
	"context"
	"log/slog"
	"strings"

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
// (brand, teal) and subscription_verified (person, blue). It must see Firebase uids, so it runs inside the public-id
// translation.
//
//   - enabled says whether ticks are on for the caller (read from ctx). Off (or nil, or a nil lookup) sets both fields
//     false on every account and reads nothing, which also clears any stale stored verified.
//   - A lookup error serves the response with both fields false everywhere and logs one warning at log (nil means
//     slog.Default()), or none when the request's context is already done; the RPC never fails for ticks.
//   - A response type that cannot hold an account is not walked (reachability is cached per message type), an error
//     response passes through untouched, and streaming handlers are not intercepted.
func NewInterceptor(lookup Lookup, enabled func(context.Context) bool, log *slog.Logger) connect.UnaryInterceptorFunc {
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
			on := lookup != nil && enabled != nil && enabled(ctx)
			w.fill(ctx, m, on, lookup, log, req.Spec().Procedure)
			return resp, nil
		}
	}
}

// target is one tick-carrying message and its fields.
type target struct {
	m protoreflect.Message
	f tickFields
}

// fill sets the ticks of every target within m: from lookup when on, otherwise (or on a lookup error) none.
func (w *walker) fill(ctx context.Context, m protoreflect.Message, on bool, lookup Lookup, log *slog.Logger, procedure string) {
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
			var err error
			if got, err = lookup.TicksFor(ctx, ids); err != nil {
				// A cancelled or timed-out request is the caller going away, not a failing lookup: no warning.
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
