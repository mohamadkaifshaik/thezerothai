package mw

import (
	"context"
	"time"

	"connectrpc.com/connect"
)

// Deadline gives every call at most d. Handlers set tighter bounds of their own; this is for the ones that set none, so
// a stuck Firestore call answers DEADLINE_EXCEEDED while the client still waits, instead of being cut off by Cloud Run.
func Deadline(d time.Duration) connect.UnaryInterceptorFunc {
	return func(next connect.UnaryFunc) connect.UnaryFunc {
		return func(ctx context.Context, req connect.AnyRequest) (connect.AnyResponse, error) {
			ctx, cancel := context.WithTimeout(ctx, d)
			defer cancel()
			return next(ctx, req)
		}
	}
}
