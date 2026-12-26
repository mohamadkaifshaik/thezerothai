package mw_test

import (
	"bytes"
	"context"
	"errors"
	"log/slog"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/mw"
)

func serve(t *testing.T, h func(ctx context.Context) error, ics ...connect.Interceptor) error {
	t.Helper()
	const proc = "/test.Service/Get"
	srv := httptest.NewServer(connect.NewUnaryHandler(proc,
		func(ctx context.Context, _ *connect.Request[commonv1.ErrorDetail]) (*connect.Response[commonv1.ErrorDetail], error) {
			if err := h(ctx); err != nil {
				return nil, err
			}
			return connect.NewResponse(&commonv1.ErrorDetail{}), nil
		}, connect.WithInterceptors(ics...)))
	t.Cleanup(srv.Close)
	_, err := connect.NewClient[commonv1.ErrorDetail, commonv1.ErrorDetail](srv.Client(), srv.URL+proc).
		CallUnary(context.Background(), connect.NewRequest(&commonv1.ErrorDetail{}))
	return err
}

func TestDeadline_BoundsAHandlerWithNoneOfItsOwn(t *testing.T) {
	var logs bytes.Buffer
	log := slog.New(slog.NewTextHandler(&logs, nil))
	err := serve(t, func(ctx context.Context) error {
		<-ctx.Done()
		return ctx.Err()
	}, mw.Deadline(20*time.Millisecond), mw.ErrorMapping(log))
	if connect.CodeOf(err) != connect.CodeDeadlineExceeded {
		t.Fatalf("code = %v, want deadline_exceeded", connect.CodeOf(err))
	}
	// The app may try again, but a call that hangs is still ours to look at.
	if !strings.Contains(logs.String(), "ReportedErrorEvent") {
		t.Fatal("the timeout was not reported")
	}
}

func TestDeadline_KeepsATighterOne(t *testing.T) {
	outer := connect.UnaryInterceptorFunc(func(next connect.UnaryFunc) connect.UnaryFunc {
		return func(ctx context.Context, r connect.AnyRequest) (connect.AnyResponse, error) {
			ctx, cancel := context.WithTimeout(ctx, time.Second)
			defer cancel()
			return next(ctx, r)
		}
	})
	if err := serve(t, func(ctx context.Context) error {
		if dl, ok := ctx.Deadline(); !ok || time.Until(dl) > time.Second {
			return errors.New("the tighter deadline was replaced")
		}
		return nil
	}, outer, mw.Deadline(time.Hour), mw.ErrorMapping(slog.Default())); err != nil {
		t.Fatal(err)
	}
}

// A storage timeout while the call itself is alive is not retried by the app, so it keeps its code.
func TestErrorMapping_AStorageTimeoutStaysInternal(t *testing.T) {
	err := serve(t, func(context.Context) error { return context.DeadlineExceeded },
		mw.Deadline(time.Minute), mw.ErrorMapping(slog.New(slog.DiscardHandler)))
	if connect.CodeOf(err) != connect.CodeInternal {
		t.Fatalf("code = %v, want internal", connect.CodeOf(err))
	}
}

func TestErrorMapping_ACallerThatHungUpIsNotReported(t *testing.T) {
	var logs bytes.Buffer
	gone := connect.UnaryInterceptorFunc(func(next connect.UnaryFunc) connect.UnaryFunc {
		return func(ctx context.Context, r connect.AnyRequest) (connect.AnyResponse, error) {
			ctx, cancel := context.WithCancel(ctx)
			cancel()
			return next(ctx, r)
		}
	})
	err := serve(t, func(ctx context.Context) error { return ctx.Err() }, gone, mw.ErrorMapping(slog.New(slog.NewTextHandler(&logs, nil))))
	if connect.CodeOf(err) != connect.CodeCanceled || logs.Len() != 0 {
		t.Fatalf("code = %v, log = %s", connect.CodeOf(err), logs.String())
	}
}
