//go:build integration

package main

import (
	"bytes"
	"context"
	"fmt"
	"math/rand"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"cloud.google.com/go/firestore"
	fbauth "firebase.google.com/go/v4/auth"

	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

func requireFirestoreAndAuthEmulators(t *testing.T) (string, *firestore.Client, *fbauth.Client) {
	t.Helper()
	if os.Getenv("FIRESTORE_EMULATOR_HOST") == "" || os.Getenv("FIREBASE_AUTH_EMULATOR_HOST") == "" {
		t.Skip("FIRESTORE_EMULATOR_HOST and FIREBASE_AUTH_EMULATOR_HOST must be set")
	}
	project := fmt.Sprintf("demo-bl-%d", rand.Int63()) //nolint:gosec // G404: unique emulator project name
	ctx := context.Background()
	fsClient, err := firestore.NewClient(ctx, project)
	if err != nil {
		t.Fatalf("firestore.NewClient: %v", err)
	}
	t.Cleanup(func() { _ = fsClient.Close() })
	authClient, err := newAuthClient(ctx, project)
	if err != nil {
		t.Fatalf("newAuthClient: %v", err)
	}
	return project, fsClient, authClient
}

// TestIdentityAuthBaseline_Integration_BackfillAndRebaseline verifies against the real Firestore + Auth emulators:
//   - dry-run writes nothing;
//   - backfill upgrades absent and v1 baselines to v2 and skips existing v2 baselines untouched;
//   - a second backfill run is idempotent (already_v2 for all, 0 writes);
//   - rebaseline overwrites users/{uid}.authBaseline from Firebase Auth GetUser and stamps confirmedAt.
func TestIdentityAuthBaseline_Integration_BackfillAndRebaseline(t *testing.T) {
	project, fsClient, authClient := requireFirestoreAndAuthEmulators(t)
	ctx := context.Background()
	now := time.Now().UTC().Truncate(time.Second)

	const (
		uidAbsent = "uidIntBlAbsent123456789012"
		uidV1     = "uidIntBlV1One1234567890123"
		uidV2     = "uidIntBlV2One1234567890123"
	)

	// Seed Firebase Auth emulator users.
	if _, err := authClient.CreateUser(ctx, (&fbauth.UserToCreate{}).UID(uidAbsent).Email("absent@example.com").Password("secret1234").EmailVerified(true)); err != nil {
		t.Fatalf("CreateUser(absent): %v", err)
	}
	if _, err := authClient.CreateUser(ctx, (&fbauth.UserToCreate{}).UID(uidV1).Email("v1@example.com").Password("secret1234").EmailVerified(true)); err != nil {
		t.Fatalf("CreateUser(v1): %v", err)
	}
	if _, err := authClient.CreateUser(ctx, (&fbauth.UserToCreate{}).UID(uidV2).Email("v2@example.com").Password("secret1234").EmailVerified(true)); err != nil {
		t.Fatalf("CreateUser(v2): %v", err)
	}

	// Seed Firestore users/{uid} documents: absent, v1, and already v2 (with password=false to prove it is skipped).
	repo := identity.NewFirestoreRepo(fsClient, graph.NewFirestoreRepo(fsClient))
	if _, _, err := repo.CreateProfile(ctx, uidAbsent, "Absent1", "absent1", "Absent One", "", now, nil); err != nil {
		t.Fatalf("CreateProfile(absent): %v", err)
	}
	if _, _, err := repo.CreateProfile(ctx, uidV1, "V1User", "v1user", "V1 User", "", now, func(context.Context) (*identity.AuthBaseline, error) {
		return &identity.AuthBaseline{Subjects: map[string][]string{"google.com": {"legacy-hash"}}}, nil
	}); err != nil {
		t.Fatalf("CreateProfile(v1): %v", err)
	}
	if _, _, err := repo.CreateProfile(ctx, uidV2, "V2User", "v2user", "V2 User", "", now, func(context.Context) (*identity.AuthBaseline, error) {
		return &identity.AuthBaseline{V: identity.AuthBaselineVersionV2, Password: false, Subjects: map[string][]string{"apple.com": {"keep-v2-hash"}}}, nil
	}); err != nil {
		t.Fatalf("CreateProfile(v2): %v", err)
	}

	open := func(context.Context, string) (*backends, error) {
		return &backends{
			authBaselineStore:  repo,
			authBaselineClient: authClient,
			close:              func() {},
		}, nil
	}
	runCLI := func(args ...string) (int, string, string) {
		var out, errOut bytes.Buffer
		code := run(ctx, args, strings.NewReader(""), &out, &errOut, open, func() time.Time { return now })
		return code, out.String(), errOut.String()
	}

	// 1. Dry-run writes nothing.
	code, out, errOut := runCLI("identity", "auth-baseline", "backfill", "--project", project, "--dry-run")
	if code != 0 {
		t.Fatalf("dry-run failed: code=%d stderr=%s", code, errOut)
	}
	if !strings.Contains(out, "would_backfill_absent=1") || !strings.Contains(out, "would_upgrade_v1=1") || !strings.Contains(out, "already_v2=1") {
		t.Fatalf("dry-run output = %s", out)
	}
	pAbsent, err := repo.GetProfile(ctx, uidAbsent)
	if err != nil || pAbsent.AuthBaseline() != nil {
		t.Fatalf("dry-run wrote absent baseline: %+v err=%v", pAbsent.AuthBaseline(), err)
	}

	// 2. Real backfill with checkpoint.
	cpPath := filepath.Join(t.TempDir(), "cp.json")
	code, out, errOut = runCLI("identity", "auth-baseline", "backfill", "--project", project, "--checkpoint", cpPath)
	if code != 0 {
		t.Fatalf("backfill failed: code=%d stderr=%s", code, errOut)
	}
	if !strings.Contains(out, "backfilled_absent=1") || !strings.Contains(out, "upgraded_v1=1") || !strings.Contains(out, "already_v2=1") {
		t.Fatalf("backfill output = %s", out)
	}

	// Verify absent and v1 are now v2 with password=true, while v2 was untouched (password=false, apple.com kept).
	pAbsent, _ = repo.GetProfile(ctx, uidAbsent)
	if b := pAbsent.AuthBaseline(); !b.IsV2() || !b.Password {
		t.Errorf("uidAbsent baseline = %+v, want v2 password=true", b)
	}
	pV1, _ := repo.GetProfile(ctx, uidV1)
	if b := pV1.AuthBaseline(); !b.IsV2() || !b.Password {
		t.Errorf("uidV1 baseline = %+v, want v2 password=true", b)
	}
	pV2, _ := repo.GetProfile(ctx, uidV2)
	if b := pV2.AuthBaseline(); !b.IsV2() || b.Password || len(b.Subjects["apple.com"]) != 1 || b.Subjects["apple.com"][0] != "keep-v2-hash" {
		t.Errorf("uidV2 baseline was modified: %+v", b)
	}

	// 3. Idempotent rerun skips all three as already_v2.
	code, out, errOut = runCLI("identity", "auth-baseline", "backfill", "--project", project)
	if code != 0 || !strings.Contains(out, "already_v2=3") || !strings.Contains(out, "backfilled_absent=0") || !strings.Contains(out, "upgraded_v1=0") {
		t.Fatalf("idempotent rerun: code=%d stdout=%s stderr=%s", code, out, errOut)
	}

	// 4. Rebaseline updates uidV2 from Firebase Auth (now password=true, confirmedAt set).
	code, out, errOut = runCLI("identity", "auth-baseline", "rebaseline", "--project", project, "--user", uidV2)
	if code != 0 || !strings.Contains(out, "audit: NOTICE identity auth-baseline rebaseline") {
		t.Fatalf("rebaseline failed: code=%d stdout=%s stderr=%s", code, out, errOut)
	}
	pV2After, _ := repo.GetProfile(ctx, uidV2)
	if b := pV2After.AuthBaseline(); !b.IsV2() || !b.Password || b.ConfirmedAt == nil || !b.ConfirmedAt.Equal(now) {
		t.Errorf("uidV2 after rebaseline = %+v, want v2 password=true confirmedAt=%v", b, now)
	}
}

// TestFirebaseAuth_Integration_F6_ProvidersToDeletePassword verifies Firebase Auth fact F6 from the design doc:
// UserToUpdate.ProvidersToDelete([]string{"password"}) removes the password provider from an account on the Auth emulator.
func TestFirebaseAuth_Integration_F6_ProvidersToDeletePassword(t *testing.T) {
	_, _, authClient := requireFirestoreAndAuthEmulators(t)
	ctx := context.Background()

	const uid = "uidIntF6DeletePw1234567890"
	_, err := authClient.CreateUser(ctx, (&fbauth.UserToCreate{}).
		UID(uid).
		Email("f6test@example.com").
		Password("initial-secret-1234").
		EmailVerified(true))
	if err != nil {
		t.Fatalf("CreateUser: %v", err)
	}

	hasProvider := func(rec *fbauth.UserRecord, providerID string) bool {
		for _, p := range rec.ProviderUserInfo {
			if p != nil && p.ProviderID == providerID {
				return true
			}
		}
		return false
	}

	before, err := authClient.GetUser(ctx, uid)
	if err != nil {
		t.Fatalf("GetUser before: %v", err)
	}
	if !hasProvider(before, "password") {
		t.Fatalf("expected password provider before delete, got %+v", before.ProviderUserInfo)
	}

	// F6: delete the password provider via Admin SDK ProvidersToDelete.
	if _, err := authClient.UpdateUser(ctx, uid, (&fbauth.UserToUpdate{}).ProvidersToDelete([]string{"password"})); err != nil {
		t.Fatalf("UpdateUser(ProvidersToDelete(password)): %v", err)
	}

	after, err := authClient.GetUser(ctx, uid)
	if err != nil {
		t.Fatalf("GetUser after: %v", err)
	}
	if hasProvider(after, "password") {
		t.Fatalf("F6 failed: password provider still present after ProvidersToDelete: %+v", after.ProviderUserInfo)
	}
}
