package apiserver

import (
	"testing"

	"connectrpc.com/connect"

	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ratelimit"
)

// Control messages draw on messages_control_daily, every other send on messages_daily (audit P1-1).
func TestControlRoute_SendsControlMessagesToTheirOwnCap(t *testing.T) {
	control := &ratelimit.NamedDailyCap{Name: messagesControlDailyName, Cap: ratelimit.NewDailyCap(1)}
	route := controlRoute(control)
	for _, tc := range []struct {
		name string
		req  connect.AnyRequest
		want *ratelimit.NamedDailyCap
	}{
		{"1:1 control", connect.NewRequest(&messagingv1.SendMessageRequest{ControlMessage: true}), control},
		{"1:1 message", connect.NewRequest(&messagingv1.SendMessageRequest{Text: "hi"}), nil},
		{"group control", connect.NewRequest(&messagingv1.SendGroupMessageRequest{ControlMessage: true}), control},
		{"group message", connect.NewRequest(&messagingv1.SendGroupMessageRequest{Text: "hi"}), nil},
		{"another request", connect.NewRequest(&messagingv1.MarkGroupReadRequest{}), nil},
	} {
		if got := route(tc.req); got != tc.want {
			t.Errorf("%s: route = %v, want %v", tc.name, got, tc.want)
		}
	}
}
