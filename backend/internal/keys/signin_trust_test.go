package keys

import (
	"context"
	"errors"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
)

type fakeSignInTrust struct {
	trusted bool
	err     error
	calls   int
}

func (f *fakeSignInTrust) SignInMethodTrusted(context.Context) (bool, error) {
	f.calls++
	return f.trusted, f.err
}

func TestRemoveDevice_SignInTrust(t *testing.T) {
	recent := t0.Add(-time.Minute).Truncate(time.Second)
	ctx := authn.WithClaims(context.Background(), authn.Claims{
		UID:      uidA,
		AuthTime: recent,
	})

	t.Run("REMOTE from unconfirmed method refused before MarkRemovedCut with nothing written", func(t *testing.T) {
		repo, clk := newFakeRepo(), &fakeClock{t: t0}
		cutter := &fakeCutter{repo: repo}
		trust := &fakeSignInTrust{trusted: false}
		svc := New(Deps{
			Repo:         repo,
			Now:          clk.now,
			ReauthMaxAge: testReauthMaxAge,
			Flags:        cutFlags{on: map[string]bool{uidA: true}},
			Sessions:     cutter,
			SignInTrust:  trust,
		})
		mustRegister(t, svc, devID, sigKey(1))
		repo.ops = nil // reset after register

		_, err := svc.RemoveDevice(ctx, uidA, devID, RemoveRemote)
		var ae *apierr.Error
		if !errors.As(err, &ae) || ae.Code != connect.CodeFailedPrecondition || ae.Reason != commonv1.ErrorReason_ERROR_REASON_SIGN_IN_METHOD_UNCONFIRMED {
			t.Fatalf("RemoveDevice = %v, want FAILED_PRECONDITION + ERROR_REASON_SIGN_IN_METHOD_UNCONFIRMED", err)
		}
		if trust.calls != 1 {
			t.Errorf("SignInMethodTrusted calls = %d, want 1", trust.calls)
		}
		if len(repo.ops) != 0 {
			t.Errorf("repo ops = %v, want none (must refuse before MarkRemovedCut)", repo.ops)
		}
		if len(repo.marks) != 0 || len(cutter.cuts) != 0 {
			t.Errorf("marks=%d cuts=%d, want 0/0", len(repo.marks), len(cutter.cuts))
		}
		if len(repo.devices[uidA]) != 1 {
			t.Errorf("device count = %d, want 1 (unchanged)", len(repo.devices[uidA]))
		}
	})

	t.Run("REMOTE from confirmed method succeeds", func(t *testing.T) {
		repo, clk := newFakeRepo(), &fakeClock{t: t0}
		cutter := &fakeCutter{repo: repo}
		trust := &fakeSignInTrust{trusted: true}
		svc := New(Deps{
			Repo:         repo,
			Now:          clk.now,
			ReauthMaxAge: testReauthMaxAge,
			Flags:        cutFlags{on: map[string]bool{uidA: true}},
			Sessions:     cutter,
			SignInTrust:  trust,
		})
		mustRegister(t, svc, devID, sigKey(1))

		res, err := svc.RemoveDevice(ctx, uidA, devID, RemoveRemote)
		if err != nil {
			t.Fatalf("RemoveDevice: %v", err)
		}
		if !res.OtherSessionsEnded {
			t.Error("OtherSessionsEnded = false, want true")
		}
		if trust.calls != 1 {
			t.Errorf("SignInMethodTrusted calls = %d, want 1", trust.calls)
		}
	})

	t.Run("REMOTE trust check error fails before MarkRemovedCut with nothing written", func(t *testing.T) {
		repo, clk := newFakeRepo(), &fakeClock{t: t0}
		trust := &fakeSignInTrust{err: errors.New("cache backend down")}
		svc := New(Deps{
			Repo:         repo,
			Now:          clk.now,
			ReauthMaxAge: testReauthMaxAge,
			Flags:        cutFlags{on: map[string]bool{uidA: true}},
			SignInTrust:  trust,
		})
		mustRegister(t, svc, devID, sigKey(1))
		repo.ops = nil

		if _, err := svc.RemoveDevice(ctx, uidA, devID, RemoveRemote); err == nil {
			t.Fatal("expected error, got nil")
		}
		if len(repo.ops) != 0 {
			t.Errorf("repo ops = %v, want none", repo.ops)
		}
	})

	t.Run("SIGN_OUT is unaffected by unconfirmed sign-in method", func(t *testing.T) {
		repo, clk := newFakeRepo(), &fakeClock{t: t0}
		trust := &fakeSignInTrust{trusted: false}
		svc := New(Deps{
			Repo:         repo,
			Now:          clk.now,
			ReauthMaxAge: testReauthMaxAge,
			Flags:        cutFlags{on: map[string]bool{uidA: true}},
			SignInTrust:  trust,
		})
		mustRegister(t, svc, devID, sigKey(1))

		if _, err := svc.RemoveDevice(ctx, uidA, devID, RemoveSignOut); err != nil {
			t.Fatalf("RemoveDevice(RemoveSignOut) = %v, want nil", err)
		}
		if trust.calls != 0 {
			t.Errorf("SignInMethodTrusted calls = %d, want 0 for RemoveSignOut", trust.calls)
		}
		if len(repo.devices[uidA]) != 0 {
			t.Errorf("device count = %d, want 0", len(repo.devices[uidA]))
		}
	})
}
