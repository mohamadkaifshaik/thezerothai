package pubsubpush

import (
	"context"
	"net/http"
	"net/http/httptest"
	"testing"

	"google.golang.org/api/idtoken"
)

func TestPlaceholderHandler_Accepted(t *testing.T) {
	req := httptest.NewRequest(http.MethodPost, "/internal/some-topic", nil)
	rec := httptest.NewRecorder()

	PlaceholderHandler().ServeHTTP(rec, req)

	if rec.Code != http.StatusAccepted {
		t.Errorf("status = %d, want 202", rec.Code)
	}
}

func TestMiddleware_RejectsMissingAuthorization(t *testing.T) {
	v := NewVerifier("https://api.example.com", "push@x.iam.gserviceaccount.com")
	handler := v.Middleware(PlaceholderHandler())

	req := httptest.NewRequest(http.MethodPost, "/internal/some-topic", nil)
	rec := httptest.NewRecorder()
	handler.ServeHTTP(rec, req)

	if rec.Code != http.StatusUnauthorized {
		t.Errorf("status = %d, want 401", rec.Code)
	}
}

func TestMiddleware_RejectsInvalidBearerToken(t *testing.T) {
	v := NewVerifier("https://api.example.com", "push@x.iam.gserviceaccount.com")
	handler := v.Middleware(PlaceholderHandler())

	req := httptest.NewRequest(http.MethodPost, "/internal/some-topic", nil)
	req.Header.Set("Authorization", "Bearer not-a-real-oidc-token")
	rec := httptest.NewRecorder()
	handler.ServeHTTP(rec, req)

	if rec.Code != http.StatusUnauthorized {
		t.Errorf("status = %d, want 401", rec.Code)
	}
}

func TestNewVerifier_BuildsAllowedEmailSet(t *testing.T) {
	v := NewVerifier("aud", "a@x.iam.gserviceaccount.com", "b@x.iam.gserviceaccount.com")
	if len(v.allowedEmails) != 2 {
		t.Fatalf("allowedEmails = %v, want 2 entries", v.allowedEmails)
	}
	if v.audience != "aud" {
		t.Errorf("audience = %q, want aud", v.audience)
	}
}

func TestMiddleware_FailsClosedOnEmptyConfigAndUnverifiedEmail(t *testing.T) {
	stubValidate := func(claims map[string]any) func(context.Context, string, string) (*idtoken.Payload, error) {
		return func(context.Context, string, string) (*idtoken.Payload, error) {
			return &idtoken.Payload{Claims: claims}, nil
		}
	}

	t.Run("empty audience", func(t *testing.T) {
		v := NewVerifier("", "push@x.iam.gserviceaccount.com")
		v.validate = stubValidate(map[string]any{"email": "push@x.iam.gserviceaccount.com", "email_verified": true})
		req := httptest.NewRequest(http.MethodPost, "/internal/t", nil)
		req.Header.Set("Authorization", "Bearer tok")
		rec := httptest.NewRecorder()
		v.Middleware(PlaceholderHandler()).ServeHTTP(rec, req)
		if rec.Code != http.StatusUnauthorized {
			t.Fatalf("status = %d, want 401", rec.Code)
		}
	})

	t.Run("empty allowed emails", func(t *testing.T) {
		v := NewVerifier("https://api.example.com")
		v.validate = stubValidate(map[string]any{"email": "push@x.iam.gserviceaccount.com", "email_verified": true})
		req := httptest.NewRequest(http.MethodPost, "/internal/t", nil)
		req.Header.Set("Authorization", "Bearer tok")
		rec := httptest.NewRecorder()
		v.Middleware(PlaceholderHandler()).ServeHTTP(rec, req)
		if rec.Code != http.StatusUnauthorized {
			t.Fatalf("status = %d, want 401", rec.Code)
		}
	})

	t.Run("email_verified false", func(t *testing.T) {
		v := NewVerifier("https://api.example.com", "push@x.iam.gserviceaccount.com")
		v.validate = stubValidate(map[string]any{"email": "push@x.iam.gserviceaccount.com", "email_verified": false})
		req := httptest.NewRequest(http.MethodPost, "/internal/t", nil)
		req.Header.Set("Authorization", "Bearer tok")
		rec := httptest.NewRecorder()
		v.Middleware(PlaceholderHandler()).ServeHTTP(rec, req)
		if rec.Code != http.StatusForbidden {
			t.Fatalf("status = %d, want 403", rec.Code)
		}
	})

	t.Run("email_verified missing", func(t *testing.T) {
		v := NewVerifier("https://api.example.com", "push@x.iam.gserviceaccount.com")
		v.validate = stubValidate(map[string]any{"email": "push@x.iam.gserviceaccount.com"})
		req := httptest.NewRequest(http.MethodPost, "/internal/t", nil)
		req.Header.Set("Authorization", "Bearer tok")
		rec := httptest.NewRecorder()
		v.Middleware(PlaceholderHandler()).ServeHTTP(rec, req)
		if rec.Code != http.StatusForbidden {
			t.Fatalf("status = %d, want 403", rec.Code)
		}
	})

	t.Run("verified allowed email passes", func(t *testing.T) {
		v := NewVerifier("https://api.example.com", "push@x.iam.gserviceaccount.com")
		v.validate = stubValidate(map[string]any{"email": "push@x.iam.gserviceaccount.com", "email_verified": true})
		req := httptest.NewRequest(http.MethodPost, "/internal/t", nil)
		req.Header.Set("Authorization", "Bearer tok")
		rec := httptest.NewRecorder()
		v.Middleware(PlaceholderHandler()).ServeHTTP(rec, req)
		if rec.Code != http.StatusAccepted {
			t.Fatalf("status = %d, want 202", rec.Code)
		}
	})
}
