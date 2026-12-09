package messaging

import (
	"context"
	"errors"
	"testing"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

// With REALTIME_WS off (the default) /ws/messaging is not served, so no ticket is minted.
func TestCreateRealtimeTicket_DisabledWithoutRealtimeWS(t *testing.T) {
	r := newRig(t, func(r *rig) { r.realtime = false })
	resp, err := r.svc.CreateRealtimeTicket(context.Background(), alice, &messagingv1.CreateRealtimeTicketRequest{})
	if resp != nil {
		t.Fatalf("resp = %v, want nil", resp)
	}
	var ae *apierr.Error
	if !errors.As(err, &ae) || ae.Code != connect.CodeFailedPrecondition || ae.Reason != commonv1.ErrorReason_ERROR_REASON_FEATURE_DISABLED {
		t.Fatalf("err = %v, want FAILED_PRECONDITION FEATURE_DISABLED", err)
	}
	if got := ae.Metadata["feature"]; got != RealtimeFlagName {
		t.Fatalf("feature meta = %q, want %q", got, RealtimeFlagName)
	}
}
