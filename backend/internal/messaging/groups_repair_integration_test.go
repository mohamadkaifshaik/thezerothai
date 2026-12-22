//go:build integration

package messaging

// ResetGroupEncryption on the emulator: the documents of a reset, and that racing admins (and a racing member's commit)
// never start two generations.

import (
	"context"
	"errors"
	"fmt"
	"sync"
	"testing"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/internal/keys"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

// resetIT is an encrypted group of alice, bob (both admins) and carol, one device each, with resets on.
func resetIT(t *testing.T) (*itEnv, *service, string) {
	t.Helper()
	e, svc := groupIT(t)
	svc.flags = flags.NewRegistry(flags.Spec{Name: FlagName, Mode: flags.On}, flags.Spec{Name: GroupsFlagName, Mode: flags.On},
		flags.Spec{Name: keys.FlagName, Mode: flags.On}, flags.Spec{Name: GroupsResetFlagName, Mode: flags.On})
	created, err := svc.CreateGroup(verifiedCtx(), alice, &messagingv1.CreateGroupRequest{IdempotencyKey: skey(1), Name: "Secret", MemberIds: []string{bob, gCarol},
		MlsInit: mlsChange(alice, 0, devOf(bob, 1), devOf(gCarol, 1))})
	if err != nil {
		t.Fatalf("CreateGroup: %v", err)
	}
	gid := created.GetGroup().GetId()
	if _, err := svc.SetGroupAdmin(verifiedCtx(), alice, &messagingv1.SetGroupAdminRequest{IdempotencyKey: skey(2), GroupId: gid, UserId: bob, Admin: true}); err != nil {
		t.Fatalf("SetGroupAdmin: %v", err)
	}
	return e, svc, gid
}

// staleAt is the pair of a STALE_EPOCH answer, "" for anything else.
func staleAt(err error) string {
	var ae *apierr.Error
	if errors.As(err, &ae) && ae.Reason == commonv1.ErrorReason_ERROR_REASON_STALE_EPOCH {
		return ae.Metadata["generation"] + ":" + ae.Metadata["epoch"]
	}
	return ""
}

func TestResetGroupEncryption_Firestore(t *testing.T) {
	e, svc, gid := resetIT(t)
	ctx := verifiedCtx()
	req := &messagingv1.ResetGroupEncryptionRequest{IdempotencyKey: skey(3), GroupId: gid, ExpectedGeneration: 1, Change: resetChange(alice, "gen-2", devOf(bob, 1))}
	if _, err := svc.ResetGroupEncryption(ctx, alice, req); err != nil {
		t.Fatalf("reset: %v", err)
	}
	if again, err := svc.ResetGroupEncryption(ctx, alice, req); err != nil || again.GetGroup().GetMlsGeneration() != 2 {
		t.Fatalf("retry = %+v, %v", again, err)
	}
	g, _, err := e.repo.GetGroup(ctx, gid)
	if err != nil || g.MlsGen != 2 || g.MlsEpoch != 1 || string(g.MlsGroupID) != "gen-2" || len(g.PendingDevices) != 0 || len(g.Rejoin[gCarol]) != 1 {
		t.Fatalf("stored group = %+v, %v", g, err)
	}
	c, found, err := e.repo.GetGroupCommit(ctx, gid, 2, 0)
	if err != nil || !found || c.SenderID != alice || c.SenderDevice != devOf(alice, 1) {
		t.Fatalf("the reset's commit = %+v, %v, %v", c, found, err)
	}
	if _, found, err := e.repo.GetGroupCommit(ctx, gid, 2, 1); found || err != nil {
		t.Errorf("a commit nobody made = %v, %v", found, err)
	}
	// Catch-up runs from the old generation into the new one, in order.
	rows, err := e.repo.ListGroupCommits(ctx, gid, nil, 10)
	if err != nil || len(rows) != 2 || rows[0].Gen != 1 || rows[1].Gen != 2 {
		t.Fatalf("commits = %+v, %v; want (1, 0) then (2, 0)", rows, err)
	}
	w, err := svc.ListGroupWelcomes(ctx, bob, &messagingv1.ListGroupWelcomesRequest{DeviceId: devOf(bob, 1)})
	if err != nil || len(w.GetWelcomes()) != 1 || w.GetWelcomes()[0].GetMlsGeneration() != 2 {
		t.Errorf("bob's welcomes = %+v, %v; want only the new generation's", w, err)
	}
}

// Two admins reset the same generation at the same moment, 8 rounds: exactly one wins each round, the other is
// STALE_EPOCH at the winner's pair, and nothing of the loser's is stored.
func TestResetGroupEncryption_TwoAdminsRace(t *testing.T) {
	e, svc, gid := resetIT(t)
	for round := int64(1); round <= 8; round++ {
		reqs := map[string]*messagingv1.ResetGroupEncryptionRequest{
			alice: {IdempotencyKey: skey(int(100 + round)), GroupId: gid, ExpectedGeneration: uint64(round), Change: resetChange(alice, fmt.Sprintf("a-%d", round), devOf(bob, 1))},
			bob:   {IdempotencyKey: skey(int(200 + round)), GroupId: gid, ExpectedGeneration: uint64(round), Change: resetChange(bob, fmt.Sprintf("b-%d", round), devOf(alice, 1))},
		}
		errs := raceCalls(reqs, func(uid string, req *messagingv1.ResetGroupEncryptionRequest) error {
			_, err := svc.ResetGroupEncryption(verifiedCtx(), uid, req)
			return err
		})
		winner, loser := alice, bob
		if errs[alice] != nil {
			winner, loser = bob, alice
		}
		if errs[winner] != nil || staleAt(errs[loser]) != fmt.Sprintf("%d:1", round+1) {
			t.Fatalf("round %d: %v; want one winner and one STALE_EPOCH at (%d, 1)", round, errs, round+1)
		}
		g, _, err := e.repo.GetGroup(context.Background(), gid)
		if err != nil || g.MlsGen != round+1 || g.MlsEpoch != 1 || string(g.MlsGroupID) != fmt.Sprintf("%c-%d", map[string]rune{alice: 'a', bob: 'b'}[winner], round) {
			t.Fatalf("round %d: group = (%d, %d) %q, %v; want the winner's (%d, 1)", round, g.MlsGen, g.MlsEpoch, g.MlsGroupID, err, round+1)
		}
		if c, found, err := e.repo.GetGroupCommit(context.Background(), gid, round+1, 0); err != nil || !found || c.SenderID != winner {
			t.Fatalf("round %d: stored commit by %q, %v, %v; want the winner's", round, c.SenderID, found, err)
		}
	}
	page, err := svc.ListGroupMessages(context.Background(), gCarol, &messagingv1.ListGroupMessagesRequest{GroupId: gid})
	if err != nil {
		t.Fatal(err)
	}
	lines := 0
	for _, m := range page.GetMessages() {
		if m.GetEvent() == messagingv1.GroupEventKind_GROUP_EVENT_KIND_ENCRYPTION_RESET {
			lines++
		}
	}
	if lines != 8 {
		t.Errorf("reset lines in the thread = %d, want one per round (8)", lines)
	}
}

// A member's commit races an admin's reset: whichever order, the group ends one generation on at epoch 1, and a commit
// that lost is STALE_EPOCH and stored nowhere.
func TestResetGroupEncryption_RacesACommit(t *testing.T) {
	e, svc, gid := resetIT(t)
	for round := int64(1); round <= 8; round++ {
		g, _, err := e.repo.GetGroup(context.Background(), gid)
		if err != nil {
			t.Fatal(err)
		}
		change := mlsChange(bob, 1)
		change.Commit = mlsWire(string(g.MlsGroupID), 1, mlsContentCommit, "rotation")
		calls := map[string]func() error{
			"commit": func() error {
				_, err := svc.CommitGroup(verifiedCtx(), bob, &messagingv1.CommitGroupRequest{IdempotencyKey: skey(int(300 + round)), GroupId: gid, MlsGeneration: uint64(round), MlsEpoch: 1, Change: change})
				return err
			},
			"reset": func() error {
				_, err := svc.ResetGroupEncryption(verifiedCtx(), alice, &messagingv1.ResetGroupEncryptionRequest{IdempotencyKey: skey(int(400 + round)), GroupId: gid,
					ExpectedGeneration: uint64(round), Change: resetChange(alice, fmt.Sprintf("r-%d", round), devOf(bob, 1))})
				return err
			},
		}
		errs := raceCalls(calls, func(_ string, f func() error) error { return f() })
		if errs["reset"] != nil {
			t.Fatalf("round %d: the reset names the current generation either way: %v", round, errs["reset"])
		}
		_, stored, err := e.repo.GetGroupCommit(context.Background(), gid, round, 1)
		if err != nil || stored != (errs["commit"] == nil) || (errs["commit"] != nil && staleAt(errs["commit"]) == "") {
			t.Fatalf("round %d: commit = %v, stored %v, %v; want it stored exactly when it succeeded, STALE_EPOCH otherwise", round, errs["commit"], stored, err)
		}
		if g, _, err = e.repo.GetGroup(context.Background(), gid); err != nil || g.MlsGen != round+1 || g.MlsEpoch != 1 {
			t.Fatalf("round %d: group = (%d, %d), %v; want (%d, 1)", round, g.MlsGen, g.MlsEpoch, err, round+1)
		}
	}
}

// raceCalls runs call for every entry at the same moment. A busy answer (Firestore contention) is sent again as a client
// would, with the same request.
func raceCalls[T any](in map[string]T, call func(string, T) error) map[string]error {
	var (
		mu    sync.Mutex
		wg    sync.WaitGroup
		start = make(chan struct{})
		out   = map[string]error{}
	)
	for k, v := range in {
		wg.Add(1)
		go func() {
			defer wg.Done()
			<-start
			err := call(k, v)
			for i := 0; i < 20 && connect.CodeOf(err) == connect.CodeUnavailable; i++ {
				err = call(k, v)
			}
			mu.Lock()
			out[k] = err
			mu.Unlock()
		}()
	}
	close(start)
	wg.Wait()
	return out
}
