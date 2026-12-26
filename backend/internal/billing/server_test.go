package billing

import (
	"context"
	"testing"
	"time"

	"connectrpc.com/connect"
	billingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/billing/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
)

type bindingReaderFunc func(context.Context, string) (Binding, error)

func (f bindingReaderFunc) LookupBinding(ctx context.Context, uid string) (Binding, error) {
	return f(ctx, uid)
}

func TestBillingRPCsRequireCaller(t *testing.T) {
	s := NewServer(nil, nil, nil)
	_, err := s.GetMySubscription(context.Background(), connect.NewRequest(&billingv1.GetMySubscriptionRequest{}))
	if connect.CodeOf(err) != connect.CodeUnauthenticated {
		t.Fatal("status accepted anonymous caller")
	}
	_, err = s.GetAvailablePlans(context.Background(), connect.NewRequest(&billingv1.GetAvailablePlansRequest{}))
	if connect.CodeOf(err) != connect.CodeUnauthenticated {
		t.Fatal("catalog accepted anonymous caller")
	}
	_, err = s.EnsureBillingIdentity(context.Background(), connect.NewRequest(&billingv1.EnsureBillingIdentityRequest{}))
	if connect.CodeOf(err) != connect.CodeUnauthenticated {
		t.Fatal("identity accepted anonymous caller")
	}
}

func TestMissingBindingAndUnavailableAreDistinct(t *testing.T) {
	ctx := authn.WithClaims(context.Background(), authn.Claims{UID: "owner"})
	for _, tc := range []struct {
		name string
		err  error
		want billingv1.VerificationState
	}{
		{"missing", ErrNotFound, billingv1.VerificationState_VERIFICATION_STATE_NO_SUBSCRIPTION},
		{"storage failure", ErrUnavailable, billingv1.VerificationState_VERIFICATION_STATE_UNAVAILABLE},
	} {
		t.Run(tc.name, func(t *testing.T) {
			s := NewServer(nil, bindingReaderFunc(func(_ context.Context, uid string) (Binding, error) {
				if uid != "owner" {
					t.Fatal("caller not used")
				}
				return Binding{}, tc.err
			}), nil)
			r, err := s.GetMySubscription(ctx, connect.NewRequest(&billingv1.GetMySubscriptionRequest{}))
			if err != nil || r.Msg.VerificationState != tc.want || r.Msg.PurchasesAvailable {
				t.Fatalf("response=%v err=%v", r, err)
			}
		})
	}
}

func TestStoreSalesRequireRealCatalogAndVerification(t *testing.T) {
	ctx := authn.WithClaims(context.Background(), authn.Claims{UID: "owner"})
	for _, tc := range []struct {
		name            string
		environment     Environment
		products        map[string]Product
		missingVerifier bool
		want            bool
	}{
		{name: "production", environment: Production, products: map[string]Product{"premium:monthly": {Store: "play_store", Entitlement: PlusEntitlement}}, want: true},
		{name: "Play license tester", environment: Sandbox, products: map[string]Product{"premium:monthly": {Store: "play_store", Entitlement: PlusEntitlement}}, want: true},
		{name: "test store", environment: Production, products: map[string]Product{"monthly": {Store: "test_store", Entitlement: ProEntitlement}}},
		{name: "empty catalog", environment: Production},
		{name: "no verifier", environment: Production, products: map[string]Product{"premium:monthly": {Store: "play_store", Entitlement: ProEntitlement}}, missingVerifier: true},
	} {
		t.Run(tc.name, func(t *testing.T) {
			ids, _ := NewIdentityService(bindingStoreFunc(func(_ context.Context, b Binding) (Binding, error) { return b, nil }), tc.environment, nil)
			var reconciler *Reconciler
			if !tc.missingVerifier {
				reconciler = &Reconciler{}
			}
			s := NewServer(ids, bindingReaderFunc(func(context.Context, string) (Binding, error) { return Binding{}, ErrNotFound }), reconciler)
			before, _ := s.GetMySubscription(ctx, connect.NewRequest(&billingv1.GetMySubscriptionRequest{}))
			if before.Msg.PurchasesAvailable {
				t.Fatal("sales enabled by default")
			}
			s.EnableStorePurchases(tc.products)
			got, err := s.GetMySubscription(ctx, connect.NewRequest(&billingv1.GetMySubscriptionRequest{}))
			if err != nil || got.Msg.PurchasesAvailable != tc.want {
				t.Fatalf("sales=%t err=%v", got.Msg.PurchasesAvailable, err)
			}
			plans, err := s.GetAvailablePlans(ctx, connect.NewRequest(&billingv1.GetAvailablePlansRequest{}))
			if err != nil || len(plans.Msg.Plans) != 1 || plans.Msg.Plans[0].Tier != billingv1.SubscriptionTier_SUBSCRIPTION_TIER_PLUS || plans.Msg.Plans[0].Purchasable != tc.want {
				t.Fatal("catalog advertised an unconfigured tier")
			}
		})
	}
}

func TestProductionStatusDoesNotAdoptSandboxBinding(t *testing.T) {
	ids, _ := NewIdentityService(bindingStoreFunc(func(_ context.Context, b Binding) (Binding, error) { return b, nil }), Production, nil)
	s := NewServer(ids, bindingReaderFunc(func(context.Context, string) (Binding, error) { return testBinding(), nil }), &Reconciler{})
	ctx := authn.WithClaims(context.Background(), authn.Claims{UID: testBinding().UID})
	got, err := s.GetMySubscription(ctx, connect.NewRequest(&billingv1.GetMySubscriptionRequest{}))
	if err != nil || got.Msg.VerificationState != billingv1.VerificationState_VERIFICATION_STATE_UNAVAILABLE || got.Msg.PurchasesAvailable {
		t.Fatal("production status adopted a sandbox binding")
	}
}

func TestPlusOverrideReportsVerifiedPlusWithoutBilling(t *testing.T) {
	now := time.Date(2026, 12, 4, 10, 0, 0, 0, time.UTC)
	s := NewServer(nil, nil, nil) // dev today: no bindings, no reconciler.
	s.now = func() time.Time { return now }
	s.WithPlusOverride(func(uid string) bool { return uid == "tester" })
	r, err := s.GetMySubscription(authn.WithClaims(context.Background(), authn.Claims{UID: "tester"}), connect.NewRequest(&billingv1.GetMySubscriptionRequest{}))
	if err != nil {
		t.Fatal(err)
	}
	m := r.Msg
	if m.Tier != billingv1.SubscriptionTier_SUBSCRIPTION_TIER_PLUS || m.VerificationState != billingv1.VerificationState_VERIFICATION_STATE_VERIFIED ||
		m.PurchasesAvailable || !m.VerifiedAt.AsTime().Equal(now) || !m.AccessUntil.AsTime().Equal(now.Add(MaxVerificationAge)) || m.PolicyVersion != PolicyVersion {
		t.Fatalf("allowlisted caller: %v", m)
	}
	r, err = s.GetMySubscription(authn.WithClaims(context.Background(), authn.Claims{UID: "other"}), connect.NewRequest(&billingv1.GetMySubscriptionRequest{}))
	if err != nil || r.Msg.VerificationState != billingv1.VerificationState_VERIFICATION_STATE_UNAVAILABLE || r.Msg.Tier == billingv1.SubscriptionTier_SUBSCRIPTION_TIER_PLUS {
		t.Fatalf("other caller: %v, %v", r, err)
	}
}

type verificationReaderFunc func(context.Context, string) (Binding, Snapshot, error)

func (f verificationReaderFunc) LookupBinding(ctx context.Context, uid string) (Binding, error) {
	b, _, err := f(ctx, uid)
	return b, err
}

func (f verificationReaderFunc) LookupVerification(ctx context.Context, uid string) (Binding, Snapshot, error) {
	return f(ctx, uid)
}

// Premium audit P2-1: a committed verification under FreshFor old answers the status without a provider readback.
// The reconciler here has no store or provider, so any readback would panic.
func TestStatusReusesAFreshCommittedSnapshot(t *testing.T) {
	b := testBinding()
	now := b.CreatedAt.Add(time.Hour)
	ids, _ := NewIdentityService(bindingStoreFunc(func(_ context.Context, b Binding) (Binding, error) { return b, nil }), b.Environment, nil)
	stored := Snapshot{UID: b.UID, CustomerID: b.CustomerID, Environment: b.Environment, VerifiedAt: now.Add(-time.Minute), Grants: []Grant{{PlusEntitlement, now.Add(24 * time.Hour)}}}
	s := NewServer(ids, verificationReaderFunc(func(context.Context, string) (Binding, Snapshot, error) { return b, stored, nil }), &Reconciler{})
	s.now = func() time.Time { return now }
	r, err := s.GetMySubscription(authn.WithClaims(context.Background(), authn.Claims{UID: b.UID}), connect.NewRequest(&billingv1.GetMySubscriptionRequest{}))
	if err != nil {
		t.Fatal(err)
	}
	m := r.Msg
	if m.Tier != billingv1.SubscriptionTier_SUBSCRIPTION_TIER_PLUS || m.VerificationState != billingv1.VerificationState_VERIFICATION_STATE_VERIFIED ||
		!m.VerifiedAt.AsTime().Equal(stored.VerifiedAt) || !m.AccessUntil.AsTime().Equal(stored.VerifiedAt.Add(MaxVerificationAge)) {
		t.Fatalf("status = %v", m)
	}
}

// DEGRADED_MODE=readonly wires no identities and no reconciler: the last verification answers for as long as it holds,
// and nothing is asked of the provider or written.
func TestReadOnlyStatusAnswersFromTheStoredVerification(t *testing.T) {
	b := testBinding()
	now := b.CreatedAt.Add(time.Hour)
	for _, tc := range []struct {
		name  string
		age   time.Duration
		state billingv1.VerificationState
		tier  billingv1.SubscriptionTier
	}{
		{"older than a normal read would reuse", FreshFor + time.Minute, billingv1.VerificationState_VERIFICATION_STATE_VERIFIED, billingv1.SubscriptionTier_SUBSCRIPTION_TIER_PLUS},
		{"no longer holds", MaxVerificationAge, billingv1.VerificationState_VERIFICATION_STATE_UNAVAILABLE, billingv1.SubscriptionTier_SUBSCRIPTION_TIER_UNSPECIFIED},
	} {
		t.Run(tc.name, func(t *testing.T) {
			stored := Snapshot{UID: b.UID, CustomerID: b.CustomerID, Environment: b.Environment, VerifiedAt: now.Add(-tc.age), Grants: []Grant{{PlusEntitlement, now.Add(24 * time.Hour)}}}
			s := NewServer(nil, verificationReaderFunc(func(context.Context, string) (Binding, Snapshot, error) { return b, stored, nil }), nil)
			s.now = func() time.Time { return now }
			r, err := s.GetMySubscription(authn.WithClaims(context.Background(), authn.Claims{UID: b.UID}), connect.NewRequest(&billingv1.GetMySubscriptionRequest{}))
			if err != nil || r.Msg.VerificationState != tc.state || r.Msg.Tier != tc.tier || r.Msg.PurchasesAvailable {
				t.Fatalf("response = %v, err = %v", r, err)
			}
		})
	}
}

// The status read just before checkout says Free and is still fresh when the store is done: the app asks past it.
func TestStatusRecheckAsksTheProviderPastAFreshSnapshot(t *testing.T) {
	b := testBinding()
	now := b.CreatedAt.Add(time.Hour)
	ids, _ := NewIdentityService(bindingStoreFunc(func(_ context.Context, b Binding) (Binding, error) { return b, nil }), b.Environment, nil)
	free := Snapshot{UID: b.UID, CustomerID: b.CustomerID, Environment: b.Environment, VerifiedAt: now.Add(-time.Second)}
	paid := free
	paid.VerifiedAt, paid.Grants = now, []Grant{{PlusEntitlement, now.Add(24 * time.Hour)}}
	reconciler, err := NewReconciler(recheckStore{b}, recheckProvider{paid}, func() time.Time { return now })
	if err != nil {
		t.Fatal(err)
	}
	s := NewServer(ids, verificationReaderFunc(func(context.Context, string) (Binding, Snapshot, error) { return b, free, nil }), reconciler)
	s.now = func() time.Time { return now }
	ctx := authn.WithClaims(context.Background(), authn.Claims{UID: b.UID})
	for recheck, want := range map[bool]billingv1.SubscriptionTier{
		false: billingv1.SubscriptionTier_SUBSCRIPTION_TIER_FREE,
		true:  billingv1.SubscriptionTier_SUBSCRIPTION_TIER_PLUS,
	} {
		r, err := s.GetMySubscription(ctx, connect.NewRequest(&billingv1.GetMySubscriptionRequest{Recheck: recheck}))
		if err != nil || r.Msg.Tier != want {
			t.Errorf("recheck=%v: %v, %v; want %v", recheck, r, err, want)
		}
	}
}

type recheckStore struct{ b Binding }

func (s recheckStore) BeginVerification(context.Context, string) (Binding, int64, error) {
	return s.b, 1, nil
}

func (recheckStore) CommitVerification(context.Context, Binding, int64, Snapshot) error { return nil }

type recheckProvider struct{ s Snapshot }

func (p recheckProvider) GetCustomer(context.Context, Binding) (Snapshot, error) { return p.s, nil }
