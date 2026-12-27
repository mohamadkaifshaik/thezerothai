package notifications

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"strings"
	"testing"

	firebase "firebase.google.com/go/v4"
	"google.golang.org/api/option"
)

// fcmStub answers in FCM's place and keeps the last request.
type fcmStub struct {
	status int
	body   string
	url    string
	sent   struct {
		ValidateOnly bool `json:"validate_only"`
		Message      struct {
			Token        string            `json:"token"`
			Data         map[string]string `json:"data"`
			Notification map[string]string `json:"notification"`
		} `json:"message"`
	}
}

func (s *fcmStub) RoundTrip(r *http.Request) (*http.Response, error) {
	s.url = r.URL.String()
	if err := json.NewDecoder(r.Body).Decode(&s.sent); err != nil {
		return nil, err
	}
	return &http.Response{
		StatusCode: s.status, Header: http.Header{"Content-Type": {"application/json"}},
		Body: io.NopCloser(strings.NewReader(s.body)), Request: r,
	}, nil
}

func fcmError(code string) string {
	return `{"error":{"status":"X","message":"refused tok-1","details":[{"@type":"type.googleapis.com/google.firebase.fcm.v1.FcmError","errorCode":"` + code + `"}]}}`
}

func stubSender(t *testing.T, status int, body string) (*FCMSender, *fcmStub) {
	t.Helper()
	stub := &fcmStub{status: status, body: body}
	app, err := firebase.NewApp(context.Background(), &firebase.Config{ProjectID: "demo-fcm"},
		option.WithHTTPClient(&http.Client{Transport: stub}))
	if err != nil {
		t.Fatal(err)
	}
	return NewFCMSender(app), stub
}

func TestFCMSendOverTheWire(t *testing.T) {
	t.Parallel()
	s, stub := stubSender(t, http.StatusOK, `{"name":"projects/demo-fcm/messages/1"}`)
	push := Push{Type: TypeMessage, Platform: PlatformAndroid, ConversationID: "c1"}
	if err := s.Send(context.Background(), "tok-1", push); err != nil {
		t.Fatal(err)
	}
	if !strings.HasSuffix(stub.url, "/projects/demo-fcm/messages:send") {
		t.Errorf("url = %s", stub.url)
	}
	m := stub.sent.Message
	if stub.sent.ValidateOnly || m.Token != "tok-1" || m.Data["conversationId"] != "c1" || m.Notification != nil {
		t.Errorf("sent %+v, want a data-only message for c1", stub.sent)
	}
}

func TestFCMValidateIsADryRun(t *testing.T) {
	t.Parallel()
	s, stub := stubSender(t, http.StatusOK, `{"name":"projects/demo-fcm/messages/1"}`)
	if err := s.Validate(context.Background(), "tok-1"); err != nil {
		t.Fatal(err)
	}
	if !stub.sent.ValidateOnly || stub.sent.Message.Token != "tok-1" {
		t.Errorf("sent %+v, want validate_only", stub.sent)
	}
}

// TestFCMRefusals reads the answers FCM really gives through the SDK: which ones end a registration, which ones refuse
// a new token, and that no error carries the token.
func TestFCMRefusals(t *testing.T) {
	t.Parallel()
	for _, tt := range []struct {
		code           string
		status         int
		dead, badToken bool
	}{
		{"UNREGISTERED", http.StatusNotFound, true, true},
		{"SENDER_ID_MISMATCH", http.StatusForbidden, true, true},
		{"INVALID_ARGUMENT", http.StatusBadRequest, false, true},
		{"QUOTA_EXCEEDED", http.StatusTooManyRequests, false, false},
		{"THIRD_PARTY_AUTH_ERROR", http.StatusUnauthorized, false, false},
	} {
		t.Run(tt.code, func(t *testing.T) {
			t.Parallel()
			s, _ := stubSender(t, tt.status, fcmError(tt.code))
			sendErr := s.Send(context.Background(), "tok-1", Push{Type: TypeMessage, ConversationID: "c1"})
			if got := errors.Is(sendErr, ErrTokenUnregistered); got != tt.dead {
				t.Errorf("Send = %v, unregistered = %v, want %v", sendErr, got, tt.dead)
			}
			checkErr := s.Validate(context.Background(), "tok-1")
			if got := errors.Is(checkErr, ErrTokenInvalid); got != tt.badToken {
				t.Errorf("Validate = %v, invalid = %v, want %v", checkErr, got, tt.badToken)
			}
			for _, err := range []error{sendErr, checkErr} {
				if err == nil || !strings.Contains(err.Error(), tt.code) || strings.Contains(err.Error(), "tok-1") {
					t.Errorf("error %v must name %s and not the token", err, tt.code)
				}
			}
		})
	}
}
