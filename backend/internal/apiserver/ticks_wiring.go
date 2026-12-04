// ticks_wiring.go wires the verified ticks (FEATURE_VERIFIED_TICKS): the response interceptor of pkg/platform/ticks,
// fed by identity.TickSource, placed inside the public-id translation.
package apiserver

import (
	"context"
	"log/slog"

	"connectrpc.com/connect"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ticks"
)

// verifiedTicksFlag is the wire name of FEATURE_VERIFIED_TICKS.
const verifiedTicksFlag = "verified_ticks"

// ticksFlags is the part of the flags registry the tick interceptor reads (*flags.Registry implements it).
type ticksFlags interface {
	Enabled(uid, name string) bool
}

// ticksInterceptor fills the ticks of every account in a response from lookup while verified_ticks is on for the
// caller: the verified uid authn.IDTokenInterceptor put on the context, or the empty uid for an unauthenticated call,
// exactly as the handlers evaluate their flags. Off, or for a request without ticks.CapabilityHeader (an app build that
// draws ticks in the wrong colours), it clears both fields and reads nothing.
func ticksInterceptor(fl ticksFlags, lookup ticks.Lookup, log *slog.Logger) connect.Interceptor {
	return ticks.NewInterceptor(lookup, func(ctx context.Context) bool {
		uid, _ := authn.UIDFromContext(ctx)
		return fl.Enabled(uid, verifiedTicksFlag)
	}, log)
}

// chainWithTicks is chainInterceptors with the tick interceptor appended innermost: inside the public-id translation
// (chainInterceptors' last entry), so it sees and looks up Firebase uids and the client gets the public ids with their
// ticks. Build and the chain-order test (ticks_wiring_test.go) both use it.
func chainWithTicks(d chainDeps, tick connect.Interceptor) []connect.Interceptor {
	return append(chainInterceptors(d), tick)
}
