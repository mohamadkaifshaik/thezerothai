package identity

import (
	"context"
	"testing"
	"time"

	"connectrpc.com/connect"
	fbauth "firebase.google.com/go/v4/auth"

	identityv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
)

func TestMaskEmail(t *testing.T) {
	t.Parallel()
	for in, want := range map[string]string{
		"alice@gmail.com":                "a***@gmail.com",
		"thief@privaterelay.appleid.com": "t***@privaterelay.appleid.com",
		"é@example.com":                  "é***@example.com",
		"no-at-sign":                     "***",
		"@example.com":                   "***",
		"":                               "",
	} {
		if got := maskEmail(in); got != want {
			t.Errorf("maskEmail(%q) = %q, want %q", in, got, want)
		}
	}
}

// Audit P3-4: without a recent sign-in, ListSignInMethods masks linked emails; with one, they are shown in full
// (TestListSignInMethods_FiltersAndStates).
func TestListSignInMethods_MasksEmailsWithoutRecentSignIn(t *testing.T) {
	now := time.Date(2026, 11, 29, 12, 0, 0, 0, time.UTC)
	srv, _, repo, auth, _, _ := newSignInMethodsTestHarness(t, true, now)
	const uid = "uid-list-mask"
	repo.profiles[uid] = Profile{
		UserID: uid,
		Status: AccountStatusActive,
		AuthBaselineEnc: encodeAuthBaseline(&AuthBaseline{
			Subjects: map[string][]string{authn.SignInProviderGoogle: {sha256Hex("g-sub-1")}},
			V:        AuthBaselineVersionV2,
		}),
	}
	auth.users[uid] = &fbauth.UserRecord{
		UserInfo: &fbauth.UserInfo{UID: uid, Email: "alice@example.com"},
		ProviderUserInfo: []*fbauth.UserInfo{
			{ProviderID: authn.SignInProviderGoogle, UID: "g-sub-1", Email: "alice@gmail.com"},
			{ProviderID: authn.SignInProviderPassword, UID: "alice@example.com", Email: "alice@example.com"},
		},
	}
	for name, authTime := range map[string]time.Time{
		"sign-in older than the window": now.Add(-time.Hour),
		"no auth_time":                  {},
	} {
		t.Run(name, func(t *testing.T) {
			ctx := authn.WithClaims(context.Background(), authn.Claims{
				UID:            uid,
				SignInProvider: authn.SignInProviderGoogle,
				Identities:     map[string][]string{authn.SignInProviderGoogle: {"g-sub-1"}},
				AuthTime:       authTime,
			})
			resp, err := srv.ListSignInMethods(ctx, connect.NewRequest(&identityv1.ListSignInMethodsRequest{}))
			if err != nil {
				t.Fatalf("ListSignInMethods err = %v", err)
			}
			got := map[string]string{}
			for _, m := range resp.Msg.GetMethods() {
				got[m.GetProviderId()] = m.GetEmail()
			}
			if got["google.com"] != "a***@gmail.com" || got["password"] != "a***@example.com" {
				t.Errorf("emails = %v, want both masked", got)
			}
		})
	}
}
