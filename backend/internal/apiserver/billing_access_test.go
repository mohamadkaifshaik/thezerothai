package apiserver

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"strings"
	"testing"
	"time"

	"connectrpc.com/connect"
	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/internal/billing"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

type billingBindingProbe func(context.Context, string) (billing.Binding, error)

func (f billingBindingProbe) LookupBinding(ctx context.Context, uid string) (billing.Binding, error) {
	return f(ctx, uid)
}

type billingVerificationProbe func(context.Context, string) (billing.Snapshot, error)

func (f billingVerificationProbe) Refresh(ctx context.Context, uid string) (billing.Snapshot, error) {
	return f(ctx, uid)
}

func TestStorePublishingRequiresFreshMatchingEnvironmentAndOwner(t *testing.T) {
	now := time.Date(2026, 11, 13, 0, 0, 0, 0, time.UTC)
	for _, tc := range []struct {
		name, entitlement                             string
		missing, outage, wrongOwner, sandbox, expired bool
		wantLimit                                     int
		wantCode                                      connect.Code
		wantOutcome                                   string // of the billing_verification line; "" is no line
	}{
		{name: "no subscription", missing: true, wantLimit: 280, wantCode: connect.CodePermissionDenied},
		{name: "verified free", wantLimit: 280, wantCode: connect.CodePermissionDenied, wantOutcome: "verified"},
		{name: "plus", entitlement: billing.PlusEntitlement, wantLimit: 15000, wantOutcome: "verified"},
		{name: "premium", entitlement: billing.ProEntitlement, wantLimit: 15000, wantOutcome: "verified"},
		{name: "provider failure", outage: true, wantCode: connect.CodeUnavailable, wantOutcome: "unavailable"},
		{name: "different owner", wrongOwner: true, wantCode: connect.CodeUnavailable, wantOutcome: "unavailable"},
		{name: "sandbox cannot grant production access", sandbox: true, entitlement: billing.ProEntitlement, wantCode: connect.CodeUnavailable, wantOutcome: "unavailable"},
		{name: "stale provider snapshot", expired: true, entitlement: billing.ProEntitlement, wantCode: connect.CodeUnavailable, wantOutcome: "unavailable"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			b := billing.Binding{UID: "owner", CustomerID: "dzb_" + strings.Repeat("A", 43), Environment: billing.Production, CreatedAt: now.Add(-time.Hour)}
			if tc.wrongOwner {
				b.UID = "other"
			}
			if tc.sandbox {
				b.Environment = billing.Sandbox
			}
			var lines bytes.Buffer
			access := verifiedBillingAccess{
				environment: billing.Production,
				log:         slog.New(slog.NewJSONHandler(&lines, nil)),
				now:         func() time.Time { return now },
				bindings: billingBindingProbe(func(_ context.Context, uid string) (billing.Binding, error) {
					if uid != "owner" {
						t.Fatal("wrong caller")
					}
					if tc.missing {
						return billing.Binding{}, billing.ErrNotFound
					}
					return b, nil
				}),
				verifier: billingVerificationProbe(func(ctx context.Context, uid string) (billing.Snapshot, error) {
					if uid != "owner" {
						t.Fatal("wrong verification owner")
					}
					if _, ok := ctx.Deadline(); !ok {
						t.Fatal("unbounded verification")
					}
					if tc.outage {
						return billing.Snapshot{}, errors.New("private provider failure")
					}
					s := billing.Snapshot{UID: b.UID, CustomerID: b.CustomerID, Environment: b.Environment, VerifiedAt: now}
					if tc.expired {
						s.VerifiedAt = now.Add(-billing.MaxVerificationAge)
					}
					if tc.entitlement != "" {
						s.Grants = []billing.Grant{{Entitlement: tc.entitlement, AccessUntil: now.Add(time.Hour)}}
					}
					return s, nil
				}),
			}
			limit, err := access.postTextLimit(context.Background(), "owner")
			if limit != tc.wantLimit || (tc.wantLimit == 0 && connect.CodeOf(err) != tc.wantCode) || (tc.wantLimit != 0 && err != nil) {
				t.Fatalf("limit=%d err=%v", limit, err)
			}
			assertVerificationLine(t, lines.String(), tc.wantOutcome)
			err = access.publishArticle(context.Background(), "owner")
			if (tc.wantCode == 0 && err != nil) || (tc.wantCode != 0 && billingErrCode(err) != tc.wantCode) {
				t.Fatalf("publication err=%v", err)
			}
			if tc.wantCode == connect.CodePermissionDenied && !isSubscriptionRequired(err, "articles") {
				t.Fatalf("publication refusal is not SUBSCRIPTION_REQUIRED: %v", err)
			}
			err = access.schedulePosts(context.Background(), "owner")
			if (tc.wantCode == 0 && err != nil) || (tc.wantCode != 0 && billingErrCode(err) != tc.wantCode) {
				t.Fatalf("scheduling err=%v", err)
			}
			if tc.wantCode == connect.CodePermissionDenied && !isSubscriptionRequired(err, "scheduled_posts") {
				t.Fatalf("scheduling refusal is not SUBSCRIPTION_REQUIRED: %v", err)
			}
			if tc.wantCode == connect.CodeUnavailable && !isSubscriptionOutage(err) {
				t.Fatalf("scheduling outage is not marked as one: %v", err)
			}
		})
	}
}

// assertVerificationLine checks what one paid check logged: a single billing_verification line with want and no other
// field (never the uid or the customer), or nothing at all for want "".
func assertVerificationLine(t *testing.T, got, want string) {
	t.Helper()
	if want == "" {
		if got != "" {
			t.Errorf("an account that never subscribed was logged: %s", got)
		}
		return
	}
	var line map[string]any
	if err := json.Unmarshal([]byte(got), &line); err != nil {
		t.Fatalf("want one line, got %q: %v", got, err)
	}
	if line["msg"] != "billing_verification" || line["outcome"] != want || len(line) != 4 {
		t.Errorf("line = %v, want billing_verification outcome=%s and only time, level, msg, outcome", line, want)
	}
}

// isSubscriptionOutage reports whether err names the subscription check and says when to try again, which is how the app
// tells it from a lost connection.
func isSubscriptionOutage(err error) bool {
	for _, d := range apierr.ToConnect(err).Details() {
		if v, derr := d.Value(); derr == nil {
			if detail, ok := v.(*commonv1.ErrorDetail); ok {
				return detail.GetReason() == commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED &&
					detail.GetMetadata()["unavailable"] == "subscription" && detail.GetRetryAfter().AsDuration() > 0
			}
		}
	}
	return false
}

type billingSnapshotProbe struct {
	b billing.Binding
	s billing.Snapshot
}

func (p billingSnapshotProbe) LookupBinding(context.Context, string) (billing.Binding, error) {
	return p.b, nil
}
func (p billingSnapshotProbe) LookupVerification(context.Context, string) (billing.Binding, billing.Snapshot, error) {
	return p.b, p.s, nil
}

// Premium audit P2-1: a long post or an article by a subscriber verified in the last few minutes needs no provider
// call; an older snapshot is read back as before.
func TestPaidChecksReuseAFreshCommittedSnapshot(t *testing.T) {
	now := time.Date(2026, 12, 19, 0, 0, 0, 0, time.UTC)
	b := billing.Binding{UID: "owner", CustomerID: "dzb_" + strings.Repeat("A", 43), Environment: billing.Production, CreatedAt: now.Add(-time.Hour)}
	for _, tc := range []struct {
		name       string
		age        time.Duration
		wantReread bool
	}{
		{"fresh", time.Minute, false},
		{"older than FreshFor", billing.FreshFor + time.Minute, true},
	} {
		t.Run(tc.name, func(t *testing.T) {
			rereads := 0
			var lines bytes.Buffer
			stored := billing.Snapshot{UID: b.UID, CustomerID: b.CustomerID, Environment: b.Environment, VerifiedAt: now.Add(-tc.age),
				Grants: []billing.Grant{{Entitlement: billing.PlusEntitlement, AccessUntil: now.Add(time.Hour)}}}
			access := verifiedBillingAccess{
				environment: billing.Production,
				now:         func() time.Time { return now },
				bindings:    billingSnapshotProbe{b: b, s: stored},
				log:         slog.New(slog.NewJSONHandler(&lines, nil)),
				verifier: billingVerificationProbe(func(context.Context, string) (billing.Snapshot, error) {
					rereads++
					fresh := stored
					fresh.VerifiedAt = now
					return fresh, nil
				}),
			}
			limit, err := access.postTextLimit(context.Background(), "owner")
			if err != nil || limit != 15000 {
				t.Fatalf("limit=%d err=%v", limit, err)
			}
			if (rereads > 0) != tc.wantReread {
				t.Fatalf("provider rereads = %d", rereads)
			}
			want := "reused"
			if tc.wantReread {
				want = "verified"
			}
			assertVerificationLine(t, lines.String(), want)
		})
	}
}
