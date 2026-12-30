package billing

import (
	"context"
	"errors"
	"time"

	"connectrpc.com/connect"
	billingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/billing/v1"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/billing/v1/billingv1connect"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"google.golang.org/protobuf/types/known/timestamppb"
)

type SubscriptionReader interface {
	LookupBinding(context.Context, string) (Binding, error)
}

type Server struct {
	billingv1connect.UnimplementedBillingServiceHandler
	identities       *IdentityService
	bindings         SubscriptionReader
	reconciler       *Reconciler
	now              func() time.Time
	purchasableTiers map[Tier]bool
	plusOverride     func(uid string) bool
	salesGate        func(uid string) bool
}

// WithSalesGate says who may buy Plus while the store is configured (FEATURE_PLUS_SALES). Nil, the default, is nobody.
// It decides only what is offered: status, verification, restore and what a subscriber may do never read it.
func (s *Server) WithSalesGate(open func(uid string) bool) {
	s.salesGate = open
}

// onSale reports whether uid may be offered Plus now, before looking at what uid already has.
func (s *Server) onSale(uid string) bool {
	return len(s.purchasableTiers) > 0 && s.salesGate != nil && s.salesGate(uid)
}

// WithPlusOverride makes GetMySubscription report a verified Plus subscription, never purchasable, for every uid
// granted reports true, without a binding or a provider call. The composition root sets it only from the dev/local
// BILLING_DEV_PLUS_UIDS allowlist; nil (the default) changes nothing.
func (s *Server) WithPlusOverride(granted func(uid string) bool) {
	s.plusOverride = granted
}

// EnableSandboxPurchases is restricted to a sandbox identity service. The
// composition root additionally enforces ENV=local; it never enables real sales.
func (s *Server) EnableSandboxPurchases() {
	if s.identities != nil && s.identities.env == Sandbox && s.reconciler != nil {
		s.purchasableTiers = map[Tier]bool{TierPlus: true}
	}
}

// EnableStorePurchases is called only at startup after the composition
// root validates the deployment configuration. Only reviewed, real-store products may
// advertise checkout; verification and restore remain available with sales off.
func (s *Server) EnableStorePurchases(products map[string]Product) {
	s.purchasableTiers = nil
	if s.identities == nil || !validEnvironment(s.identities.env) || s.bindings == nil || s.reconciler == nil {
		return
	}
	tiers := make(map[Tier]bool)
	for id, p := range products {
		if id == "" || (p.Store != "play_store" && p.Store != "app_store") {
			return
		}
		switch p.Entitlement {
		case PlusEntitlement:
			tiers[TierPlus] = true
		case PremiumEntitlement, ProEntitlement:
			continue // Historical entitlements remain verifiable, never offered.
		default:
			return
		}
	}
	s.purchasableTiers = tiers
}

// NewServer keeps sales dark until every advertised benefit and rollout gate is
// implemented. Provider outages never become confirmed Free subscriptions.
func NewServer(identities *IdentityService, bindings SubscriptionReader, reconciler *Reconciler) *Server {
	return &Server{identities: identities, bindings: bindings, reconciler: reconciler, now: time.Now}
}

func caller(ctx context.Context) (string, error) {
	uid, ok := authn.UIDFromContext(ctx)
	if !ok || !validUID(uid) {
		return "", connect.NewError(connect.CodeUnauthenticated, errors.New("sign in required"))
	}
	return uid, nil
}

func (s *Server) EnsureBillingIdentity(ctx context.Context, req *connect.Request[billingv1.EnsureBillingIdentityRequest]) (*connect.Response[billingv1.EnsureBillingIdentityResponse], error) {
	uid, err := caller(ctx)
	if err != nil {
		return nil, err
	}
	if !idempotency.KeyFormatValid(req.Msg.IdempotencyKey) {
		return nil, connect.NewError(connect.CodeInvalidArgument, errors.New("invalid idempotency key"))
	}
	if s.identities == nil {
		return nil, connect.NewError(connect.CodeUnavailable, errors.New("billing unavailable"))
	}
	b, err := s.identities.Ensure(ctx, uid)
	if err != nil {
		return nil, connect.NewError(connect.CodeUnavailable, errors.New("billing identity unavailable"))
	}
	return connect.NewResponse(&billingv1.EnsureBillingIdentityResponse{AppUserId: b.CustomerID}), nil
}

func (s *Server) GetAvailablePlans(ctx context.Context, _ *connect.Request[billingv1.GetAvailablePlansRequest]) (*connect.Response[billingv1.GetAvailablePlansResponse], error) {
	uid, err := caller(ctx)
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&billingv1.GetAvailablePlansResponse{Plans: []*billingv1.SubscriptionPlan{
		{Tier: billingv1.SubscriptionTier_SUBSCRIPTION_TIER_PLUS, EntitlementId: PlusEntitlement, Period: "monthly", Purchasable: s.purchasableTiers[TierPlus] && s.onSale(uid)},
	}}), nil
}

func (s *Server) GetMySubscription(ctx context.Context, req *connect.Request[billingv1.GetMySubscriptionRequest]) (*connect.Response[billingv1.GetMySubscriptionResponse], error) {
	uid, err := caller(ctx)
	if err != nil {
		return nil, err
	}
	if s.plusOverride != nil && s.plusOverride(uid) {
		now := s.now()
		return connect.NewResponse(&billingv1.GetMySubscriptionResponse{
			PolicyVersion:     PolicyVersion,
			Tier:              billingv1.SubscriptionTier_SUBSCRIPTION_TIER_PLUS,
			VerificationState: billingv1.VerificationState_VERIFICATION_STATE_VERIFIED,
			VerifiedAt:        timestamppb.New(now),
			AccessUntil:       timestamppb.New(now.Add(MaxVerificationAge)),
			Capabilities:      planCapabilities(TierPlus),
		}), nil
	}
	out := &billingv1.GetMySubscriptionResponse{PolicyVersion: PolicyVersion, VerificationState: billingv1.VerificationState_VERIFICATION_STATE_UNAVAILABLE}
	if s.bindings == nil {
		return connect.NewResponse(out), nil
	}
	b, cached, err := LookupWithSnapshot(ctx, s.bindings, uid)
	if errors.Is(err, ErrNotFound) {
		out.Tier = billingv1.SubscriptionTier_SUBSCRIPTION_TIER_FREE
		out.VerificationState = billingv1.VerificationState_VERIFICATION_STATE_NO_SUBSCRIPTION
		out.PurchasesAvailable = s.onSale(uid)
		out.Capabilities = planCapabilities(TierFree)
		return connect.NewResponse(out), nil
	}
	if err != nil {
		return connect.NewResponse(out), nil
	}
	if s.identities != nil && b.Environment != s.identities.env {
		return connect.NewResponse(out), nil
	}
	snapshot := cached
	// With no reconciler (read-only mode) the last verification answers for as long as it holds (EffectiveTier).
	if s.reconciler != nil && (req.Msg.GetRecheck() || !Reusable(b, snapshot, s.now())) {
		ctx, cancel := context.WithTimeout(ctx, 12*time.Second)
		defer cancel()
		if snapshot, err = s.reconciler.Refresh(ctx, uid); err != nil {
			return connect.NewResponse(out), nil
		}
	}
	tier, err := EffectiveTier(b, snapshot, s.now())
	if err != nil {
		return connect.NewResponse(out), nil
	}
	out.VerificationState = billingv1.VerificationState_VERIFICATION_STATE_VERIFIED
	out.PurchasesAvailable = tier == TierFree && s.onSale(uid)
	out.Capabilities = planCapabilities(tier)
	out.VerifiedAt = timestamppb.New(snapshot.VerifiedAt)
	end := snapshot.VerifiedAt.Add(MaxVerificationAge)
	out.Tier = billingv1.SubscriptionTier_SUBSCRIPTION_TIER_FREE
	if tier == TierPlus || tier == TierPremium {
		out.Tier = billingv1.SubscriptionTier_SUBSCRIPTION_TIER_PLUS
	}
	// Only grants supporting the effective tier constrain its validity interval.
	for _, g := range snapshot.Grants {
		if (tier == TierPlus && g.Entitlement == PlusEntitlement) || (tier == TierPremium && (g.Entitlement == PremiumEntitlement || g.Entitlement == ProEntitlement)) {
			if g.AccessUntil.After(s.now()) && g.AccessUntil.Before(end) {
				end = g.AccessUntil
			}
		}
	}
	out.AccessUntil = timestamppb.New(end)
	return connect.NewResponse(out), nil
}

// planCapabilities is the app's hint of what tier may do now, from the same policy the paid checks use. It is set only on
// a confirmed answer: an outage leaves it unset, so the app never takes "could not check" for Free or for Plus.
func planCapabilities(tier Tier) *billingv1.PlanCapabilities {
	c := CapabilitiesFor(tier, LaunchFeatures)
	return &billingv1.PlanCapabilities{
		MaxPostRunes:    int32(c.MaxPostRunes), //nolint:gosec // G115: 280 or 15000
		PublishArticles: c.PublishArticle,
		SchedulePosts:   c.SchedulePosts,
	}
}

// LookupWithSnapshot reads the binding and, where the reader can, the last committed snapshot in the same read, so a
// fresh one answers status and paid checks without a provider call or any write (Premium audit P2-1). Other readers
// return a zero snapshot, which is never Reusable.
func LookupWithSnapshot(ctx context.Context, r SubscriptionReader, uid string) (Binding, Snapshot, error) {
	if lookup, ok := r.(VerificationLookup); ok {
		return lookup.LookupVerification(ctx, uid)
	}
	b, err := r.LookupBinding(ctx, uid)
	return b, Snapshot{}, err
}
