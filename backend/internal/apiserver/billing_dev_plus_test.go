package apiserver

import (
	"context"
	"errors"
	"testing"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

func TestDevPlusGrantsOnlyAllowlistedUIDs(t *testing.T) {
	ctx := context.Background()
	t.Run("no billing configured: others keep the unconfigured answers", func(t *testing.T) {
		m, granted, err := withDevPlus(billingModule{}, []string{"tester"})
		if err != nil {
			t.Fatal(err)
		}
		if !granted("tester") || granted("other") {
			t.Fatal("granted does not match the allowlist")
		}
		if n, err := m.postLimit(ctx, "tester"); err != nil || n != 15000 {
			t.Fatalf("tester post limit = %d, %v; want 15000", n, err)
		}
		if err := m.publishArticle(ctx, "tester"); err != nil {
			t.Fatalf("tester publish: %v", err)
		}
		if err := m.schedulePosts(ctx, "tester"); err != nil {
			t.Fatalf("tester schedule: %v", err)
		}
		if n, err := m.postLimit(ctx, "other"); err != nil || n != 280 {
			t.Fatalf("other post limit = %d, %v; want 280", n, err)
		}
		if err := m.publishArticle(ctx, "other"); !isSubscriptionRequired(err, "articles") {
			t.Fatalf("other publish: %v; want SUBSCRIPTION_REQUIRED as without the override", err)
		}
		if err := m.schedulePosts(ctx, "other"); !isSubscriptionRequired(err, "scheduled_posts") {
			t.Fatalf("other schedule: %v; want SUBSCRIPTION_REQUIRED as without the override", err)
		}
	})
	t.Run("billing configured: others go through it", func(t *testing.T) {
		denied := connect.NewError(connect.CodePermissionDenied, errors.New("this needs a Plus subscription"))
		inner := billingModule{
			postLimit:      func(context.Context, string) (int, error) { return 280, nil },
			publishArticle: func(context.Context, string) error { return denied },
			schedulePosts:  func(context.Context, string) error { return denied },
		}
		m, _, err := withDevPlus(inner, []string{"tester"})
		if err != nil {
			t.Fatal(err)
		}
		if err := m.publishArticle(ctx, "tester"); err != nil {
			t.Fatalf("tester publish: %v", err)
		}
		if err := m.publishArticle(ctx, "other"); !errors.Is(err, denied) {
			t.Fatalf("other publish: %v; want the inner answer", err)
		}
		if err := m.schedulePosts(ctx, "tester"); err != nil {
			t.Fatalf("tester schedule: %v", err)
		}
		if err := m.schedulePosts(ctx, "other"); !errors.Is(err, denied) {
			t.Fatalf("other schedule: %v; want the inner answer", err)
		}
	})
	t.Run("empty allowlist changes nothing", func(t *testing.T) {
		m, granted, err := withDevPlus(billingModule{}, nil)
		if err != nil || m.postLimit != nil || m.publishArticle != nil || m.schedulePosts != nil || granted != nil {
			t.Fatal("empty allowlist installed hooks")
		}
	})
	t.Run("a public id is refused: handlers see Firebase uids, so it would never match", func(t *testing.T) {
		pub, err := identity.NewPublicID()
		if err != nil {
			t.Fatal(err)
		}
		if _, _, err := withDevPlus(billingModule{}, []string{pub}); err == nil {
			t.Fatalf("accepted public id %q", pub)
		}
	})
}

// isSubscriptionRequired reports whether err is the typed "needs Plus" refusal for feature.
func isSubscriptionRequired(err error, feature string) bool {
	var ae *apierr.Error
	return errors.As(err, &ae) && ae.Code == connect.CodePermissionDenied &&
		ae.Reason == commonv1.ErrorReason_ERROR_REASON_SUBSCRIPTION_REQUIRED && ae.Metadata["feature"] == feature
}

// billingErrCode is the Connect code of err, whether it is a *connect.Error or an *apierr.Error.
func billingErrCode(err error) connect.Code {
	var ae *apierr.Error
	if errors.As(err, &ae) {
		return ae.Code
	}
	return connect.CodeOf(err)
}
