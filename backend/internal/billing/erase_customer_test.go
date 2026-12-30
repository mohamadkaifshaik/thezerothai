package billing

import (
	"bytes"
	"context"
	"errors"
	"io"
	"log/slog"
	"net/http"
	"strings"
	"testing"
)

func TestRevenueCatDeleteCustomer(t *testing.T) {
	b := testBinding()
	for _, tc := range []struct {
		name   string
		status int
		err    error
		want   error
	}{
		{name: "accepted", status: http.StatusOK},
		{name: "already gone", status: http.StatusNotFound},
		{name: "refused key", status: http.StatusUnauthorized, want: ErrUnavailable},
		{name: "too many requests", status: http.StatusTooManyRequests, want: ErrUnavailable},
		{name: "outage", status: http.StatusServiceUnavailable, want: ErrUnavailable},
		{name: "a redirect is not an answer", status: http.StatusFound, want: ErrUnavailable},
		{name: "timeout", err: context.DeadlineExceeded, want: ErrUnavailable},
	} {
		t.Run(tc.name, func(t *testing.T) {
			p, err := NewRevenueCatProvider("test-secret", map[string]Product{"plus:monthly": {Store: "play_store", Entitlement: PlusEntitlement}}, nil)
			if err != nil {
				t.Fatal(err)
			}
			calls := 0
			p.client.Transport = billingTransport(func(r *http.Request) (*http.Response, error) {
				calls++
				if r.Method != http.MethodDelete || r.URL.Host != "api.revenuecat.com" || r.URL.Path != "/v1/subscribers/"+b.CustomerID || r.Header.Get("Authorization") != "Bearer test-secret" {
					t.Error("incorrect provider request")
				}
				if tc.err != nil {
					return nil, tc.err
				}
				return &http.Response{StatusCode: tc.status, Header: http.Header{}, Body: io.NopCloser(strings.NewReader(`{}`))}, nil
			})
			if err := p.DeleteCustomer(context.Background(), b); !errors.Is(err, tc.want) {
				t.Errorf("DeleteCustomer = %v, want %v", err, tc.want)
			}
			if calls != 1 {
				t.Errorf("%d requests, want 1", calls)
			}
		})
	}
	p, _ := NewRevenueCatProvider("test-secret", map[string]Product{"plus:monthly": {Store: "play_store", Entitlement: PlusEntitlement}}, nil)
	p.client.Transport = billingTransport(func(*http.Request) (*http.Response, error) {
		t.Error("an invalid binding reached the provider")
		return nil, errors.New("no")
	})
	if err := p.DeleteCustomer(context.Background(), Binding{UID: "a", CustomerID: "../other"}); !errors.Is(err, ErrInvalidInput) {
		t.Errorf("invalid binding: %v", err)
	}
}

type erasureBindings struct {
	b   Binding
	err error
}

func (f erasureBindings) BindingForErasure(context.Context, string) (Binding, error) {
	return f.b, f.err
}

type deleterFunc func(Binding) error

func (f deleterFunc) DeleteCustomer(_ context.Context, b Binding) error { return f(b) }

func TestCustomerEraser(t *testing.T) {
	b := testBinding()
	var permanent interface{ PermanentStepError() }
	for _, tc := range []struct {
		name          string
		bindings      erasureBindings
		unconfigured  bool
		deleteErr     error
		wantDone      bool
		wantErr       error
		wantPermanent bool
		wantCalls     int
		wantOutcome   string
	}{
		{name: "deletes the provider's record", bindings: erasureBindings{b: b}, wantDone: true, wantCalls: 1, wantOutcome: "outcome=deleted"},
		{name: "never subscribed", bindings: erasureBindings{err: ErrNotFound}, wantDone: true},
		{name: "never subscribed, billing not configured", bindings: erasureBindings{err: ErrNotFound}, unconfigured: true, wantDone: true},
		{name: "billing not configured never blocks the deletion", bindings: erasureBindings{b: b}, unconfigured: true, wantDone: true, wantOutcome: "level=WARN msg=billing_customer_delete outcome=skipped"},
		{name: "a provider outage is retried", bindings: erasureBindings{b: b}, deleteErr: ErrUnavailable, wantErr: ErrUnavailable, wantCalls: 1, wantOutcome: "outcome=retry"},
		{name: "an unreadable binding is retried", bindings: erasureBindings{err: ErrUnavailable}, wantErr: ErrUnavailable},
		{name: "somebody else's binding is quarantined", bindings: erasureBindings{err: ErrOwnership}, wantErr: ErrOwnership, wantPermanent: true},
	} {
		t.Run(tc.name, func(t *testing.T) {
			var out bytes.Buffer
			e := NewCustomerEraser(tc.bindings, slog.New(slog.NewTextHandler(&out, nil)))
			calls := 0
			if !tc.unconfigured {
				e.Bind(deleterFunc(func(got Binding) error {
					calls++
					if got != b {
						t.Errorf("deleted %+v", got)
					}
					return tc.deleteErr
				}))
			} else {
				e.Bind(nil)
			}
			_, done, err := e.Run(context.Background(), b.UID, nil)
			if done != tc.wantDone || !errors.Is(err, tc.wantErr) || errors.As(err, &permanent) != tc.wantPermanent {
				t.Errorf("Run = done %v, err %v", done, err)
			}
			if calls != tc.wantCalls {
				t.Errorf("%d provider calls, want %d", calls, tc.wantCalls)
			}
			if line := out.String(); tc.wantOutcome == "" && line != "" || !strings.Contains(line, tc.wantOutcome) {
				t.Errorf("log = %q, want %q", line, tc.wantOutcome)
			}
			if strings.Contains(out.String(), b.UID) || strings.Contains(out.String(), b.CustomerID) {
				t.Errorf("the log names the account: %q", out.String())
			}
		})
	}
}
