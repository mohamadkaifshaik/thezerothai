package apiserver

import (
	"context"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/billing/v1/billingv1connect"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1/messagingv1connect"
)

func TestNoMediaBlocksTheMessagingUploads(t *testing.T) {
	set := mediaProcedures()
	for _, p := range []string{
		messagingv1connect.MessagingServiceCreateChatMediaUploadProcedure,
		messagingv1connect.MessagingServiceCreateArchiveUploadProcedure,
		messagingv1connect.MessagingServicePutBackupProcedure,
	} {
		if _, ok := set[p]; !ok {
			t.Errorf("%s is not blocked by DEGRADED_MODE=nomedia", p)
		}
	}
}

func TestReadonlyLetsTheBillingReadsThrough(t *testing.T) {
	got := map[string]bool{}
	for _, p := range readonlyReads() {
		got[p] = true
	}
	if len(got) != 2 || !got[billingv1connect.BillingServiceGetMySubscriptionProcedure] || !got[billingv1connect.BillingServiceGetAvailablePlansProcedure] {
		t.Fatalf("readonlyReads = %v", got)
	}
}

type budgetStep struct {
	hang bool
	got  time.Duration
}

func (s *budgetStep) Refresh(ctx context.Context) error {
	dl, _ := ctx.Deadline()
	s.got = time.Until(dl)
	if s.hang {
		<-ctx.Done()
	}
	return nil
}

// Steps that use up their time leave a part for each one after them.
func TestStepChain_ASlowStepDoesNotStarveTheLast(t *testing.T) {
	slow, slower, last := &budgetStep{hang: true}, &budgetStep{hang: true}, &budgetStep{}
	ctx, cancel := context.WithTimeout(context.Background(), 2*stepReserve+200*time.Millisecond)
	defer cancel()
	_ = stepChain{slow, slower, last}.Refresh(ctx)
	if last.got < stepReserve-100*time.Millisecond {
		t.Fatalf("the last step got %v, want about %v", last.got, stepReserve)
	}
}

func TestStepChain_CapsOneStep(t *testing.T) {
	first := &budgetStep{}
	ctx, cancel := context.WithTimeout(context.Background(), dailyMaintenanceCutoff)
	defer cancel()
	_ = stepChain{first, &budgetStep{}}.Refresh(ctx)
	if first.got > trendsStepMax {
		t.Fatalf("the first step got %v, want at most %v", first.got, trendsStepMax)
	}
}
