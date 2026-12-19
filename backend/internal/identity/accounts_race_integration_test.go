//go:build integration

// Handle and lifecycle concurrency (audit Phase E). Each test starts its writers together and then checks the stored
// documents, not only the returned errors: whatever order the transactions commit in, a handle has exactly one owner,
// that owner's users document names it, and a deletion's state is never lost.
package identity_test

import (
	"context"
	"errors"
	"fmt"
	"sync"
	"testing"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

// raceWriters is how many writers each race starts. The emulator's transactions lock pessimistically, so more writers
// mostly add retries; this is enough to make every interleaving likely across runs.
const raceWriters = 6

// startTogether runs each fn in its own goroutine, released at the same moment, and waits for all of them.
func startTogether(fns ...func()) {
	var ready, done sync.WaitGroup
	gate := make(chan struct{})
	for _, fn := range fns {
		ready.Add(1)
		done.Add(1)
		go func(fn func()) {
			defer done.Done()
			ready.Done()
			<-gate
			fn()
		}(fn)
	}
	ready.Wait()
	close(gate)
	done.Wait()
}

// handleDocFields reads handles/{lower} as stored: its owner uid ("" for a hold) and its heldFor key ("" when owned).
func handleDocFields(t *testing.T, client *firestore.Client, lower string) (uid, heldFor string, exists bool) {
	t.Helper()
	snap, err := client.Collection("handles").Doc(lower).Get(context.Background())
	if status.Code(err) == codes.NotFound {
		return "", "", false
	}
	if err != nil {
		t.Fatalf("read handles/%s: %v", lower, err)
	}
	data := snap.Data()
	uid, _ = data["uid"].(string)
	heldFor, _ = data["heldFor"].(string)
	return uid, heldFor, true
}

func expectOwnedBy(t *testing.T, client *firestore.Client, lower, uid string) {
	t.Helper()
	owner, heldFor, ok := handleDocFields(t, client, lower)
	if !ok || owner != uid || heldFor != "" {
		t.Errorf("handles/%s = {uid %q heldFor %q exists %v}, want owned by %s", lower, owner, heldFor, ok, uid)
	}
}

func expectHeld(t *testing.T, client *firestore.Client, lower string) {
	t.Helper()
	owner, heldFor, ok := handleDocFields(t, client, lower)
	if !ok || owner != "" || heldFor == "" {
		t.Errorf("handles/%s = {uid %q heldFor %q exists %v}, want a hold with no owner", lower, owner, heldFor, ok)
	}
}

// TestHandleRace_Integration_RenamesToOneHandle: several accounts rename to the same handle at once. Exactly one gets
// it; every other rename is refused as taken and leaves that account's handle as it was; the winner's old handle is
// held, not freed.
func TestHandleRace_Integration_RenamesToOneHandle(t *testing.T) {
	repo, client := lifecycleRepo(t)
	for i := 0; i < raceWriters; i++ {
		seedProfile(t, repo, fmt.Sprintf("rn-%d", i), fmt.Sprintf("Before%d", i))
	}
	now := time.Now().UTC()

	errs := make([]error, raceWriters)
	profiles := make([]identity.Profile, raceWriters)
	fns := make([]func(), raceWriters)
	for i := range fns {
		fns[i] = func() {
			profiles[i], _, errs[i] = repo.ChangeHandle(context.Background(), fmt.Sprintf("rn-%d", i), "Prize", "prize", now, 0)
		}
	}
	startTogether(fns...)

	winner := -1
	for i, err := range errs {
		switch {
		case err == nil:
			if winner >= 0 {
				t.Fatalf("rn-%d and rn-%d both renamed to prize", winner, i)
			}
			winner = i
		case errors.Is(err, identity.ErrHandleTaken):
		default:
			t.Fatalf("rn-%d: unexpected error %v", i, err)
		}
	}
	if winner < 0 {
		t.Fatal("no rename won prize")
	}

	ctx := context.Background()
	winnerUID := fmt.Sprintf("rn-%d", winner)
	expectOwnedBy(t, client, "prize", winnerUID)
	expectHeld(t, client, fmt.Sprintf("before%d", winner))
	for i := 0; i < raceWriters; i++ {
		uid := fmt.Sprintf("rn-%d", i)
		p, err := repo.GetProfile(ctx, uid)
		if err != nil {
			t.Fatalf("GetProfile(%s): %v", uid, err)
		}
		if i == winner {
			if p.HandleLower != "prize" {
				t.Errorf("winner %s stored handle %q", uid, p.HandleLower)
			}
			continue
		}
		if want := fmt.Sprintf("before%d", i); p.HandleLower != want {
			t.Errorf("loser %s stored handle %q, want %q", uid, p.HandleLower, want)
		}
		expectOwnedBy(t, client, fmt.Sprintf("before%d", i), uid)
	}
}

// TestHandleRace_Integration_SignUpAndRenameToOneHandle: new accounts claiming a handle at sign-up race existing
// accounts renaming to it. One writer wins; the handles document and the winner's users document agree; a losing
// sign-up leaves no users document behind, and a losing rename keeps its handle.
func TestHandleRace_Integration_SignUpAndRenameToOneHandle(t *testing.T) {
	repo, client := lifecycleRepo(t)
	const renamers = raceWriters / 2
	const signUps = raceWriters - renamers
	for i := 0; i < renamers; i++ {
		seedProfile(t, repo, fmt.Sprintf("mix-old-%d", i), fmt.Sprintf("Mixold%d", i))
	}
	now := time.Now().UTC()

	type outcome struct {
		uid    string
		rename bool
		err    error
	}
	results := make([]outcome, raceWriters)
	var fns []func()
	for i := 0; i < renamers; i++ {
		uid := fmt.Sprintf("mix-old-%d", i)
		fns = append(fns, func() {
			_, _, err := repo.ChangeHandle(context.Background(), uid, "Contest", "contest", now, 0)
			results[i] = outcome{uid: uid, rename: true, err: err}
		})
	}
	for i := 0; i < signUps; i++ {
		uid := fmt.Sprintf("mix-new-%d", i)
		fns = append(fns, func() {
			_, _, err := repo.CreateProfile(context.Background(), uid, "Contest", "contest", "New "+uid, "", now, nil)
			results[renamers+i] = outcome{uid: uid, err: err}
		})
	}
	startTogether(fns...)

	winner := ""
	for _, r := range results {
		switch {
		case r.err == nil:
			if winner != "" {
				t.Fatalf("%s and %s both hold contest", winner, r.uid)
			}
			winner = r.uid
		case errors.Is(r.err, identity.ErrHandleTaken):
		default:
			t.Fatalf("%s: unexpected error %v", r.uid, r.err)
		}
	}
	if winner == "" {
		t.Fatal("nobody won contest")
	}
	expectOwnedBy(t, client, "contest", winner)

	ctx := context.Background()
	for i, r := range results {
		p, err := repo.GetProfile(ctx, r.uid)
		switch {
		case r.uid == winner:
			if err != nil || p.HandleLower != "contest" {
				t.Errorf("winner %s: profile %+v, %v", r.uid, p, err)
			}
		case r.rename:
			if want := fmt.Sprintf("mixold%d", i); err != nil || p.HandleLower != want {
				t.Errorf("losing rename %s: handle %q (%v), want %q", r.uid, p.HandleLower, err, want)
			}
		default:
			if !errors.Is(err, identity.ErrNotFound) {
				t.Errorf("losing sign-up %s left a profile: %+v, %v", r.uid, p, err)
			}
		}
	}
}

// TestBeginDeletion_Integration_ConcurrentRequests: a double-tapped or retried delete arrives several times at once.
// Exactly one request starts the deletion; the rest are replays that report the same request time, which is the one
// stored.
func TestBeginDeletion_Integration_ConcurrentRequests(t *testing.T) {
	repo, _ := lifecycleRepo(t)
	seedProfile(t, repo, "dup-del", "Twice")
	base := time.Now().UTC().Truncate(time.Millisecond)

	starts := make([]identity.DeletionStart, raceWriters)
	errs := make([]error, raceWriters)
	fns := make([]func(), raceWriters)
	for i := range fns {
		fns[i] = func() {
			starts[i], errs[i] = repo.BeginDeletion(context.Background(), "dup-del", base.Add(time.Duration(i)*time.Millisecond))
		}
	}
	startTogether(fns...)

	stored, _, err := repo.GetJobState(context.Background(), "dup-del")
	if err != nil {
		t.Fatal(err)
	}
	if stored.Status != identity.AccountStatusDeleting || stored.DeletionJob == nil || stored.DeletionRequestedAt.IsZero() {
		t.Fatalf("stored state = %+v", stored)
	}
	fresh := 0
	for i, s := range starts {
		if errs[i] != nil {
			t.Fatalf("request %d: %v", i, errs[i])
		}
		if !s.Replay {
			fresh++
		}
		if !s.Profile.DeletionRequestedAt.Equal(stored.DeletionRequestedAt) {
			t.Errorf("request %d reports requested at %v, stored %v", i, s.Profile.DeletionRequestedAt, stored.DeletionRequestedAt)
		}
	}
	if fresh != 1 {
		t.Errorf("%d requests started the deletion, want exactly 1", fresh)
	}
}

// TestChangeHandle_Integration_RaceWithBeginDeletion: a rename and a delete request land at once. In either order the
// account stays DELETING with its job state (the rename rewrites the whole users document, so it must carry the
// deletion fields it read), and the handle the users document names is owned by the account, so the deletion's
// identity step finds and releases it. Several accounts run the race to cover both orders.
func TestChangeHandle_Integration_RaceWithBeginDeletion(t *testing.T) {
	repo, client := lifecycleRepo(t)
	for i := 0; i < raceWriters; i++ {
		seedProfile(t, repo, fmt.Sprintf("rd-%d", i), fmt.Sprintf("Leaving%d", i))
	}
	now := time.Now().UTC().Truncate(time.Millisecond)

	renameErrs := make([]error, raceWriters)
	deleteErrs := make([]error, raceWriters)
	var fns []func()
	for i := 0; i < raceWriters; i++ {
		uid := fmt.Sprintf("rd-%d", i)
		fns = append(fns,
			func() {
				_, _, renameErrs[i] = repo.ChangeHandle(context.Background(), uid, fmt.Sprintf("Renamed%d", i), fmt.Sprintf("renamed%d", i), now, 0)
			},
			func() {
				_, deleteErrs[i] = repo.BeginDeletion(context.Background(), uid, now)
			},
		)
	}
	startTogether(fns...)

	for i := 0; i < raceWriters; i++ {
		uid := fmt.Sprintf("rd-%d", i)
		if deleteErrs[i] != nil {
			t.Fatalf("%s: BeginDeletion: %v", uid, deleteErrs[i])
		}
		p, _, err := repo.GetJobState(context.Background(), uid)
		if err != nil {
			t.Fatal(err)
		}
		if p.Status != identity.AccountStatusDeleting || p.DeletionJob == nil || !p.DeletionRequestedAt.Equal(now) {
			t.Errorf("%s: deletion state lost: status %v job %+v requested %v", uid, p.Status, p.DeletionJob, p.DeletionRequestedAt)
		}
		oldLower, newLower := fmt.Sprintf("leaving%d", i), fmt.Sprintf("renamed%d", i)
		switch p.HandleLower {
		case newLower:
			if renameErrs[i] != nil {
				t.Errorf("%s: stored the new handle but the rename returned %v", uid, renameErrs[i])
			}
			expectOwnedBy(t, client, newLower, uid)
			expectHeld(t, client, oldLower)
		case oldLower:
			if renameErrs[i] == nil {
				t.Errorf("%s: the rename returned no error but the old handle is stored", uid)
			}
			expectOwnedBy(t, client, oldLower, uid)
			if _, _, ok := handleDocFields(t, client, newLower); ok {
				t.Errorf("%s: a refused rename left handles/%s behind", uid, newLower)
			}
		default:
			t.Errorf("%s: stored handle %q", uid, p.HandleLower)
		}
	}
}

// TestDeleteHandleIfOwned_Integration_RaceWithClaims: while a deleted account's handle is released, other accounts
// try to take it, by sign-up and by rename. The release replaces the handle with a hold nobody can reclaim, so every
// claim is refused whichever commits first, and the handle ends as that hold.
// TestChangeHandle_Integration_RefusedAfterBeginDeletion: a rename that reaches the repo after the account's
// deletion started (past a stale status gate) is refused inside its own transaction and writes nothing, so no
// handle can end up owned by an erased uid.
func TestChangeHandle_Integration_RefusedAfterBeginDeletion(t *testing.T) {
	repo, client := lifecycleRepo(t)
	seedProfile(t, repo, "late-rename", "Leavingnow")
	now := time.Now().UTC().Truncate(time.Millisecond)
	if _, err := repo.BeginDeletion(context.Background(), "late-rename", now); err != nil {
		t.Fatalf("BeginDeletion: %v", err)
	}

	_, _, err := repo.ChangeHandle(context.Background(), "late-rename", "Toolate", "toolate", now, 0)
	if !errors.Is(err, identity.ErrAccountDeleting) {
		t.Fatalf("ChangeHandle after BeginDeletion: got %v, want ErrAccountDeleting", err)
	}

	p, _, err := repo.GetJobState(context.Background(), "late-rename")
	if err != nil {
		t.Fatal(err)
	}
	if p.Status != identity.AccountStatusDeleting || p.DeletionJob == nil || p.HandleLower != "leavingnow" {
		t.Errorf("profile changed by a refused rename: status %v job %+v handle %q", p.Status, p.DeletionJob, p.HandleLower)
	}
	expectOwnedBy(t, client, "leavingnow", "late-rename")
	if _, _, ok := handleDocFields(t, client, "toolate"); ok {
		t.Error("a refused rename left handles/toolate behind")
	}
}

func TestDeleteHandleIfOwned_Integration_RaceWithClaims(t *testing.T) {
	repo, client := lifecycleRepo(t)
	seedProfile(t, repo, "gone", "Vacated")
	const renamers = 2
	for i := 0; i < renamers; i++ {
		seedProfile(t, repo, fmt.Sprintf("taker-%d", i), fmt.Sprintf("Taker%d", i))
	}
	now := time.Now().UTC()

	var deleteOutcome identity.HandleOutcome
	var deleteErr error
	claimErrs := make([]error, raceWriters)
	fns := []func(){func() {
		deleteOutcome, deleteErr = repo.DeleteHandleIfOwned(context.Background(), "vacated", "gone")
	}}
	for i := 0; i < raceWriters; i++ {
		if i < renamers {
			uid := fmt.Sprintf("taker-%d", i)
			fns = append(fns, func() {
				_, _, claimErrs[i] = repo.ChangeHandle(context.Background(), uid, "Vacated", "vacated", now, 0)
			})
			continue
		}
		uid := fmt.Sprintf("claimer-%d", i)
		fns = append(fns, func() {
			_, _, claimErrs[i] = repo.CreateProfile(context.Background(), uid, "Vacated", "vacated", "Claimer", "", now, nil)
		})
	}
	startTogether(fns...)

	if deleteErr != nil || deleteOutcome != identity.HandleDeleted {
		t.Fatalf("DeleteHandleIfOwned = %v, %v; want HandleDeleted", deleteOutcome, deleteErr)
	}
	for i, err := range claimErrs {
		if !errors.Is(err, identity.ErrHandleTaken) {
			t.Errorf("claim %d on a released handle: err = %v, want ErrHandleTaken", i, err)
		}
	}
	owner, heldFor, ok := handleDocFields(t, client, "vacated")
	if !ok || owner != "" || heldFor != "deleted-account" {
		t.Errorf("handles/vacated = {uid %q heldFor %q exists %v}, want the deleted-account hold", owner, heldFor, ok)
	}
	for i := 0; i < renamers; i++ {
		expectOwnedBy(t, client, fmt.Sprintf("taker%d", i), fmt.Sprintf("taker-%d", i))
	}
}
