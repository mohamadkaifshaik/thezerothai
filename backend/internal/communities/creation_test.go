package communities

import (
	"context"
	"errors"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

const (
	oldUID   = "old1"
	freshUID = "fresh1"
	protUID  = "prot1"
	week     = 7 * 24 * time.Hour
)

// openFixture is a service in COMMUNITY_CREATION=open with a 7-day minimum age, ownerUID as the one creator, and three more
// accounts: one 30 days old, one a day old, and a protected 30-day-old one.
func openFixture() *fixture {
	f := newFixture(ownerUID)
	f.svc.d.Creation = Creation{Open: true, MinAccountAge: week}
	f.svc.now = func() time.Time { return testNow }
	at := func(uid string, age time.Duration, private bool) identity.Profile {
		p := profile(uid, identity.AccountStatusActive)
		p.CreatedAt, p.IsPrivate = testNow.Add(-age), private
		return p
	}
	f.dir.profiles[oldUID] = at(oldUID, 30*24*time.Hour, false)
	f.dir.profiles[freshUID] = at(freshUID, 24*time.Hour, false)
	f.dir.profiles[protUID] = at(protUID, 30*24*time.Hour, true)
	f.dir.profiles[ownerUID] = at(ownerUID, time.Hour, false) // a creator, younger than the minimum
	return f
}

func createIn(key string) CreateInput { return CreateInput{Key: key, Name: "Night owls"} }

func TestCreateCommunity_OpenModeAnOldAccountCreatesWithTheGap(t *testing.T) {
	f := openFixture()
	if _, err := f.svc.CreateCommunity(context.Background(), oldUID, createIn(goodKey)); err != nil {
		t.Fatal(err)
	}
	if got := f.repo.creates[0].MinGap; got != CreateGap {
		t.Errorf("MinGap = %v, want %v for a caller outside COMMUNITY_CREATORS", got, CreateGap)
	}
}

func TestCreateCommunity_OpenModeCreatorSkipsAgeAndGap(t *testing.T) {
	f := openFixture()
	if _, err := f.svc.CreateCommunity(context.Background(), ownerUID, createIn(goodKey)); err != nil {
		t.Fatalf("a creator younger than the minimum: %v", err)
	}
	if got := f.repo.creates[0].MinGap; got != 0 {
		t.Errorf("MinGap = %v, want 0 for a creator", got)
	}
}

func TestCreateCommunity_OpenModeTooNewAccount(t *testing.T) {
	f := openFixture()
	_, err := f.svc.CreateCommunity(context.Background(), freshUID, createIn(goodKey))
	want := testNow.Add(-24 * time.Hour).Add(week).Format(time.RFC3339)
	wantAPIErr(t, err, connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_FORBIDDEN,
		map[string]string{"reason": "account_too_new", "eligible_at": want})
	if len(f.repo.creates) != 0 {
		t.Error("a too-new account reached the repository")
	}
}

func TestCreateCommunity_OpenModeProtectedAccount(t *testing.T) {
	f := openFixture()
	f.dir.profiles[ownerUID] = func() identity.Profile { p := f.dir.profiles[ownerUID]; p.IsPrivate = true; return p }()
	for _, uid := range []string{protUID, ownerUID} {
		_, err := f.svc.CreateCommunity(context.Background(), uid, createIn(goodKey))
		wantAPIErr(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_PROTECTED_ACCOUNT, nil)
	}
	if len(f.repo.creates) != 0 {
		t.Error("a protected account reached the repository")
	}
}

func TestCreateCommunity_OpenModeValidationBeforeTheProfileRead(t *testing.T) {
	f := openFixture()
	_, err := f.svc.CreateCommunity(context.Background(), freshUID, CreateInput{Key: goodKey, Name: ""})
	var ae *apierr.Error
	if !errors.As(err, &ae) || ae.Code != connect.CodeInvalidArgument {
		t.Fatalf("err = %v, want VALIDATION", err)
	}
	if f.dir.asked != 0 {
		t.Errorf("a bad request read %d profiles, want 0", f.dir.asked)
	}
}

func TestCreateCommunity_OpenModeProfileUnavailable(t *testing.T) {
	f := openFixture()
	_, err := f.svc.CreateCommunity(context.Background(), "ghost1", createIn(goodKey))
	var ae *apierr.Error
	if !errors.As(err, &ae) || ae.Code != connect.CodeUnavailable {
		t.Fatalf("err = %v, want UNAVAILABLE for a caller the Directory does not return", err)
	}
}

func TestCreateCommunity_OpenModeOncePerDay(t *testing.T) {
	f := openFixture()
	f.repo.mships[oldUID] = Memberships{LastCreatedAt: testNow.Add(-2 * time.Hour)}
	_, err := f.svc.CreateCommunity(context.Background(), oldUID, createIn(goodKey))
	wantAPIErr(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_LIMIT_REACHED,
		map[string]string{"limit": LimitCreatedDaily})
	var ae *apierr.Error
	errors.As(err, &ae)
	if ae.RetryAfter != 22*time.Hour {
		t.Errorf("Retry-After = %v, want 22h", ae.RetryAfter)
	}
	// a day later it works
	f.repo.mships[oldUID] = Memberships{LastCreatedAt: testNow.Add(-25 * time.Hour)}
	if _, err := f.svc.CreateCommunity(context.Background(), oldUID, createIn("integration-key-0002")); err != nil {
		t.Fatal(err)
	}
}

func TestCreateCommunity_AllowlistModeUnchanged(t *testing.T) {
	f := openFixture()
	f.svc.d.Creation = Creation{}
	_, err := f.svc.CreateCommunity(context.Background(), oldUID, createIn(goodKey))
	wantAPIErr(t, err, connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_FORBIDDEN, map[string]string{"reason": "not_creator"})
	if f.dir.asked != 0 {
		t.Errorf("allowlist mode read %d profiles, want 0", f.dir.asked)
	}
	if _, err := f.svc.CreateCommunity(context.Background(), ownerUID, createIn(goodKey)); err != nil {
		t.Fatal(err)
	}
	if got := f.repo.creates[0].MinGap; got != 0 {
		t.Errorf("MinGap = %v in allowlist mode, want 0", got)
	}
}

func TestListMyCommunities_CanCreateByMode(t *testing.T) {
	tests := []struct {
		name string
		open bool
		uid  string
		want bool
	}{
		{"allowlist creator", false, ownerUID, true},
		{"allowlist other", false, oldUID, false},
		{"open old account", true, oldUID, true},
		{"open young creator", true, ownerUID, true},
		{"open too new", true, freshUID, false},
		{"open protected", true, protUID, false},
		{"open unreadable profile", true, "ghost1", false},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			f := openFixture()
			f.svc.d.Creation.Open = tt.open
			got, err := f.svc.ListMyCommunities(context.Background(), tt.uid, "")
			if err != nil {
				t.Fatal(err)
			}
			if got.CanCreate != tt.want {
				t.Errorf("CanCreate = %v, want %v", got.CanCreate, tt.want)
			}
		})
	}
}
