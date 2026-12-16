//go:build integration

package notifications

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"math/rand/v2"
	"os"
	"strings"
	"testing"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/api/iterator"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/cursor"
)

func newTestClient(t *testing.T) *firestore.Client {
	t.Helper()
	if os.Getenv("FIRESTORE_EMULATOR_HOST") == "" {
		t.Skip("FIRESTORE_EMULATOR_HOST not set; run via `make test-int`")
	}
	client, err := firestore.NewClient(context.Background(), fmt.Sprintf("demo-test-%d", rand.Int64()))
	if err != nil {
		t.Fatalf("firestore.NewClient: %v", err)
	}
	t.Cleanup(func() { _ = client.Close() })
	return client
}

func row(id string, ty Type, actor string, at time.Time) Notification {
	return Notification{ID: id, Type: ty, ActorIDs: []string{actor}, PostID: postA, CreatedAt: at,
		Actor: Actor{UserID: actor, Handle: "h_" + actor, DisplayName: "N " + actor}}
}

func docExists(t *testing.T, c *firestore.Client, path string) bool {
	t.Helper()
	snap, err := c.Doc(path).Get(context.Background())
	if err != nil {
		return false
	}
	return snap.Exists()
}

func countDocs(t *testing.T, c *firestore.Client, path string) int {
	t.Helper()
	it := c.Collection(path).Documents(context.Background())
	defer it.Stop()
	n := 0
	for {
		_, err := it.Next()
		if err == iterator.Done {
			return n
		}
		if err != nil {
			t.Fatal(err)
		}
		n++
	}
}

func TestIntegration_CreateIsIdempotent(t *testing.T) {
	repo := NewFirestoreRepo(newTestClient(t))
	ctx := context.Background()
	created, err := repo.Create(ctx, "bob", row("follow_alice", TypeFollow, "alice", t0))
	mustNoErr(t, err)
	if !created {
		t.Fatal("first create must report created")
	}

	ctx = context.Background()
	created, err = repo.Create(ctx, "bob", row("follow_alice", TypeFollow, "alice", t0.Add(time.Hour)))
	mustNoErr(t, err)
	if created {
		t.Fatal("a redelivery must not report created (it would send a second push)")
	}
	// The original row (and its expireAt) is untouched by the replay.
	rows, err := repo.List(context.Background(), "bob", ListQuery{Limit: 10})
	mustNoErr(t, err)
	if len(rows) != 1 || !rows[0].CreatedAt.Equal(t0) {
		t.Fatalf("rows = %+v", rows)
	}
}

func TestIntegration_CreateSetsExpireAtForTheTTLPolicy(t *testing.T) {
	client := newTestClient(t)
	repo := NewFirestoreRepo(client)
	_, err := repo.Create(context.Background(), "bob", row("follow_alice", TypeFollow, "alice", t0))
	mustNoErr(t, err)
	snap, err := client.Doc("users/bob/notifications/follow_alice").Get(context.Background())
	mustNoErr(t, err)
	exp, err := snap.DataAt("expireAt")
	mustNoErr(t, err)
	if got := exp.(time.Time); !got.Equal(t0.Add(TTL)) {
		t.Errorf("expireAt = %v, want createdAt + 90 d", got)
	}
}

func TestIntegration_AddActorFoldsAndMovesCreatedAt(t *testing.T) {
	repo := NewFirestoreRepo(newTestClient(t))
	_, err := repo.Create(context.Background(), "bob", row("like_x", TypeLike, "alice", t0))
	mustNoErr(t, err)
	ctx := context.Background()
	mustNoErr(t, repo.AddActor(ctx, "bob", "like_x", Actor{UserID: "carol", Handle: "h_carol"}, t0.Add(time.Minute)))
	// The same actor again (a redelivery) changes nothing (checked below).
	ctx = context.Background()
	mustNoErr(t, repo.AddActor(ctx, "bob", "like_x", Actor{UserID: "carol", Handle: "h_carol"}, t0.Add(2*time.Minute)))
	rows, err := repo.List(context.Background(), "bob", ListQuery{Limit: 5})
	mustNoErr(t, err)
	if len(rows) != 1 || len(rows[0].ActorIDs) != 2 || rows[0].ActorCount != 2 || rows[0].Actor.UserID != "carol" || !rows[0].CreatedAt.Equal(t0.Add(time.Minute)) {
		t.Fatalf("rows = %+v", rows)
	}
	// A row that expired in between is not an error.
	mustNoErr(t, repo.AddActor(context.Background(), "bob", "gone", Actor{UserID: "carol"}, t0))
}

// TestIntegration_AddActorsFoldsSeveralInOneWrite: the fan-out's coalesced fold adds only the actors new to the row,
// moves actorCount by that many, shows the last new one, and writes nothing when none is new.
func TestIntegration_AddActorsFoldsSeveralInOneWrite(t *testing.T) {
	client := newTestClient(t)
	repo := NewFirestoreRepo(client)
	ctx := context.Background()
	_, err := repo.Create(ctx, "bob", row("like_many", TypeLike, "alice", t0))
	mustNoErr(t, err)
	at := t0.Add(time.Minute)
	as := []Actor{{UserID: "carol", Handle: "h_carol"}, {UserID: "alice", Handle: "h_alice"}, {UserID: "dave", Handle: "h_dave"}, {UserID: "alice"}}
	mustNoErr(t, repo.AddActors(ctx, "bob", "like_many", as, at))
	rows, err := repo.List(ctx, "bob", ListQuery{Limit: 5})
	mustNoErr(t, err)
	if len(rows) != 1 || rows[0].ActorCount != 3 || len(rows[0].ActorIDs) != 3 || rows[0].Actor.UserID != "dave" || !rows[0].CreatedAt.Equal(at) {
		t.Fatalf("rows = %+v", rows)
	}
	before, err := client.Doc("users/bob/notifications/like_many").Get(ctx)
	mustNoErr(t, err)
	mustNoErr(t, repo.AddActors(ctx, "bob", "like_many", as, at.Add(time.Minute)))
	after, err := client.Doc("users/bob/notifications/like_many").Get(ctx)
	mustNoErr(t, err)
	if !after.UpdateTime.Equal(before.UpdateTime) {
		t.Errorf("a fold of known actors wrote the row (update time %v -> %v)", before.UpdateTime, after.UpdateTime)
	}
	mustNoErr(t, repo.AddActors(ctx, "bob", "gone", as, at))
}

// TestIntegration_AddActorCapsTheHotDoc: a viral post's collapsed row keeps the last MaxActorIDs actors and a
// running count, so the document does not grow without bound.
func TestIntegration_AddActorCapsTheHotDoc(t *testing.T) {
	repo := NewFirestoreRepo(newTestClient(t))
	_, err := repo.Create(context.Background(), "bob", row("like_hot", TypeLike, "a000", t0))
	mustNoErr(t, err)
	total := MaxActorIDs + 10
	for i := 1; i < total; i++ {
		u := fmt.Sprintf("a%03d", i)
		ctx := context.Background()
		mustNoErr(t, repo.AddActor(ctx, "bob", "like_hot", Actor{UserID: u, Handle: "h_" + u}, t0.Add(time.Duration(i)*time.Second)))
	}
	rows, err := repo.List(context.Background(), "bob", ListQuery{Limit: 5})
	mustNoErr(t, err)
	if len(rows) != 1 {
		t.Fatalf("rows = %+v", rows)
	}
	r := rows[0]
	if len(r.ActorIDs) != MaxActorIDs || r.ActorCount != total {
		t.Fatalf("actorIds = %d (want %d), actorCount = %d (want %d)", len(r.ActorIDs), MaxActorIDs, r.ActorCount, total)
	}
	if want := fmt.Sprintf("a%03d", total-1); r.ActorIDs[len(r.ActorIDs)-1] != want || r.Actor.UserID != want {
		t.Errorf("newest actor = %q / %q, want %q", r.ActorIDs[len(r.ActorIDs)-1], r.Actor.UserID, want)
	}
	if r.ActorIDs[0] != fmt.Sprintf("a%03d", total-MaxActorIDs) {
		t.Errorf("oldest kept actor = %q", r.ActorIDs[0])
	}
}

func TestIntegration_ListOrderAndBounds(t *testing.T) {
	repo := NewFirestoreRepo(newTestClient(t))
	for i := 0; i < 5; i++ {
		_, err := repo.Create(context.Background(), "bob", row(fmt.Sprintf("follow_u%d", i), TypeFollow, fmt.Sprintf("u%d", i), t0.Add(time.Duration(i)*time.Minute)))
		mustNoErr(t, err)
	}
	ctx := context.Background()
	page, err := repo.List(ctx, "bob", ListQuery{Limit: 2})
	mustNoErr(t, err)
	if got := idsOf(page); strings.Join(got, ",") != "follow_u4,follow_u3" {
		t.Fatalf("page = %v", got)
	}
	before := cursor.Cursor{CreatedAt: page[1].CreatedAt, DocID: page[1].ID}
	ctx = context.Background()
	older, err := repo.List(ctx, "bob", ListQuery{Limit: 10, Before: &before})
	mustNoErr(t, err)
	if got := idsOf(older); strings.Join(got, ",") != "follow_u2,follow_u1,follow_u0" {
		t.Fatalf("older = %v", got)
	}
	after := cursor.Cursor{CreatedAt: t0.Add(2 * time.Minute), DocID: "follow_u2"}
	ctx = context.Background()
	newer, err := repo.List(ctx, "bob", ListQuery{Limit: 10, After: &after})
	mustNoErr(t, err)
	if got := idsOf(newer); strings.Join(got, ",") != "follow_u4,follow_u3" {
		t.Fatalf("newer = %v", got)
	}
	// A window (gap fill): strictly between.
	ctx = context.Background()
	win, err := repo.List(ctx, "bob", ListQuery{Limit: 10, After: &after, Before: &cursor.Cursor{CreatedAt: t0.Add(4 * time.Minute), DocID: "follow_u4"}})
	mustNoErr(t, err)
	if got := idsOf(win); strings.Join(got, ",") != "follow_u3" {
		t.Fatalf("window = %v", got)
	}
	// An empty result is an empty list.
	ctx = context.Background()
	none, err := repo.List(ctx, "nobody", ListQuery{Limit: 20})
	mustNoErr(t, err)
	if len(none) != 0 {
		t.Errorf("empty list: %d rows", len(none))
	}
}

func register(t *testing.T, repo *FirestoreRepo, uid, deviceID, token string, now time.Time) {
	t.Helper()
	mustNoErr(t, repo.RegisterDevice(context.Background(), uid, Device{ID: deviceID, Token: token, Platform: PlatformAndroid}, now))
}

func TestIntegration_RegisterDevice_RefreshAndTokenRotation(t *testing.T) {
	client := newTestClient(t)
	repo := NewFirestoreRepo(client)

	// New device: device doc and token index.
	register(t, repo, "alice", "device-aaaaaaaaaaaa", "tok-1", t0)
	if !docExists(t, client, "users/alice/devices/device-aaaaaaaaaaaa") || !docExists(t, client, "deviceTokens/"+TokenKey("tok-1")) {
		t.Fatal("device or token index missing")
	}

	// The same registration inside the refresh interval writes nothing.
	register(t, repo, "alice", "device-aaaaaaaaaaaa", "tok-1", t0.Add(time.Hour))
	if devs, err := repo.Devices(context.Background(), "alice", 5); err != nil || len(devs) != 1 || !devs[0].UpdatedAt.Equal(t0) {
		t.Fatalf("a registration inside the refresh interval changed the device: %+v, %v", devs, err)
	}

	// After the interval it refreshes updatedAt and keeps createdAt.
	register(t, repo, "alice", "device-aaaaaaaaaaaa", "tok-1", t0.Add(25*time.Hour))
	devs, err := repo.Devices(context.Background(), "alice", 5)
	mustNoErr(t, err)
	if len(devs) != 1 || !devs[0].CreatedAt.Equal(t0) || !devs[0].UpdatedAt.Equal(t0.Add(25*time.Hour)) {
		t.Fatalf("devices = %+v", devs)
	}

	// Token rotation: the old index doc is deleted, the new one written.
	register(t, repo, "alice", "device-aaaaaaaaaaaa", "tok-2", t0.Add(26*time.Hour))
	if docExists(t, client, "deviceTokens/"+TokenKey("tok-1")) || !docExists(t, client, "deviceTokens/"+TokenKey("tok-2")) {
		t.Error("token index not rotated")
	}
	if countDocs(t, client, "deviceTokens") != 1 {
		t.Errorf("deviceTokens = %d", countDocs(t, client, "deviceTokens"))
	}
}

func TestIntegration_RegisterDevice_CapEvictsLeastRecentlyUpdated(t *testing.T) {
	client := newTestClient(t)
	repo := NewFirestoreRepo(client)
	for i := 0; i < MaxDevicesPerUser; i++ {
		register(t, repo, "alice", fmt.Sprintf("device-%012d", i), fmt.Sprintf("tok-%d", i), t0.Add(time.Duration(i)*time.Minute))
	}
	if n := countDocs(t, client, "users/alice/devices"); n != MaxDevicesPerUser {
		t.Fatalf("devices = %d", n)
	}
	// device-0 refreshes: it is now the most recently updated, so device-1 is the one evicted.
	register(t, repo, "alice", "device-000000000000", "tok-0", t0.Add(30*time.Hour))
	register(t, repo, "alice", "device-new000000000", "tok-new", t0.Add(31*time.Hour))
	if n := countDocs(t, client, "users/alice/devices"); n != MaxDevicesPerUser {
		t.Fatalf("devices after the sixth = %d, want %d", n, MaxDevicesPerUser)
	}
	if docExists(t, client, "users/alice/devices/device-000000000001") || docExists(t, client, "deviceTokens/"+TokenKey("tok-1")) {
		t.Error("the least recently updated device (and its token index) must be evicted")
	}
	for _, id := range []string{"device-000000000000", "device-new000000000"} {
		if !docExists(t, client, "users/alice/devices/"+id) {
			t.Errorf("%s was evicted", id)
		}
	}
}

// TestIntegration_RegisterDevice_EvictionKeepsATokenIndexAnotherAccountOwns: the evicted device's index entry is
// deleted only when it still names that device.
func TestIntegration_RegisterDevice_EvictionKeepsATokenIndexAnotherAccountOwns(t *testing.T) {
	client := newTestClient(t)
	repo := NewFirestoreRepo(client)
	for i := 0; i < MaxDevicesPerUser; i++ {
		register(t, repo, "alice", fmt.Sprintf("device-%012d", i), fmt.Sprintf("tok-%d", i), t0.Add(time.Duration(i)*time.Minute))
	}
	// device-0 is the eviction candidate; its token index now belongs to bob's device.
	_, err := client.Doc("deviceTokens/"+TokenKey("tok-0")).Set(context.Background(), map[string]any{"uid": "bob", "deviceId": "device-bbbbbbbbbbbb", "updatedAt": t0})
	mustNoErr(t, err)
	register(t, repo, "alice", "device-new000000000", "tok-new", t0.Add(time.Hour))
	if docExists(t, client, "users/alice/devices/device-000000000000") {
		t.Fatal("the least recently updated device must still be evicted")
	}
	snap, err := client.Doc("deviceTokens/" + TokenKey("tok-0")).Get(context.Background())
	mustNoErr(t, err)
	if uid, _ := snap.DataAt("uid"); uid != "bob" {
		t.Errorf("bob's token index was deleted or rewritten by alice's eviction (uid = %v)", uid)
	}
}

func TestIntegration_RegisterDevice_TokenMovesToTheNewAccount(t *testing.T) {
	client := newTestClient(t)
	repo := NewFirestoreRepo(client)
	register(t, repo, "alice", "device-aaaaaaaaaaaa", "shared-handset-token", t0)
	register(t, repo, "bob", "device-bbbbbbbbbbbb", "shared-handset-token", t0.Add(time.Hour))
	if docExists(t, client, "users/alice/devices/device-aaaaaaaaaaaa") {
		t.Fatal("alice keeps receiving bob's pushes: her device doc must be removed")
	}
	snap, err := client.Doc("deviceTokens/" + TokenKey("shared-handset-token")).Get(context.Background())
	mustNoErr(t, err)
	if uid, _ := snap.DataAt("uid"); uid != "bob" {
		t.Errorf("token index uid = %v", uid)
	}
	devs, err := repo.Devices(context.Background(), "alice", 5)
	mustNoErr(t, err)
	if len(devs) != 0 {
		t.Errorf("alice devices = %+v", devs)
	}
}

func TestIntegration_RemoveDevice(t *testing.T) {
	client := newTestClient(t)
	repo := NewFirestoreRepo(client)
	register(t, repo, "alice", "device-aaaaaaaaaaaa", "tok-a", t0)

	// A prune racing a token refresh must keep the refreshed device.
	ctx := context.Background()
	mustNoErr(t, repo.RemoveDevice(ctx, "alice", "device-aaaaaaaaaaaa", "stale-token"))
	if !docExists(t, client, "users/alice/devices/device-aaaaaaaaaaaa") {
		t.Fatal("a device with a different token was removed")
	}

	ctx = context.Background()
	mustNoErr(t, repo.RemoveDevice(ctx, "alice", "device-aaaaaaaaaaaa", ""))
	if docExists(t, client, "users/alice/devices/device-aaaaaaaaaaaa") || docExists(t, client, "deviceTokens/"+TokenKey("tok-a")) {
		t.Error("device or token index still present")
	}

	ctx = context.Background()
	mustNoErr(t, repo.RemoveDevice(ctx, "alice", "device-aaaaaaaaaaaa", ""))
}

func TestIntegration_RemoveDevice_DoesNotDeleteAnotherOwnersIndex(t *testing.T) {
	client := newTestClient(t)
	repo := NewFirestoreRepo(client)
	register(t, repo, "alice", "device-aaaaaaaaaaaa", "tok-a", t0)
	// Simulate a stale device doc whose token index now belongs to bob.
	_, err := client.Doc("deviceTokens/"+TokenKey("tok-a")).Set(context.Background(), map[string]any{"uid": "bob", "deviceId": "device-bbbbbbbbbbbb", "updatedAt": t0})
	mustNoErr(t, err)
	mustNoErr(t, repo.RemoveDevice(context.Background(), "alice", "device-aaaaaaaaaaaa", ""))
	if !docExists(t, client, "deviceTokens/"+TokenKey("tok-a")) {
		t.Error("alice's removal deleted bob's token index")
	}
}

func TestIntegration_PurgeUserIsResumableAndLeavesOthersAlone(t *testing.T) {
	client := newTestClient(t)
	repo := NewFirestoreRepo(client).WithDirectory(newDirectory("dave"))
	ctx := context.Background()
	register(t, repo, "alice", "device-aaaaaaaaaaaa", "tok-a1", t0)
	register(t, repo, "alice", "device-aaaaaaaaaaab", "tok-a2", t0)
	register(t, repo, "bob", "device-bbbbbbbbbbbb", "tok-b", t0)
	for i := 0; i < 3; i++ { // alice's own notifications
		_, err := repo.Create(ctx, "alice", row(fmt.Sprintf("follow_u%d", i), TypeFollow, fmt.Sprintf("u%d", i), t0))
		mustNoErr(t, err)
	}
	// Rows in bob's and carol's lists about alice (follow, and a like collapsed with another actor), plus one not about her.
	_, err := repo.Create(ctx, "bob", row("follow_alice", TypeFollow, "alice", t0))
	mustNoErr(t, err)
	_, err = repo.Create(ctx, "carol", row("like_x", TypeLike, "dave", t0))
	mustNoErr(t, err)
	mustNoErr(t, repo.AddActor(ctx, "carol", "like_x", Actor{UserID: "alice"}, t0))
	_, err = repo.Create(ctx, "bob", row("follow_dave", TypeFollow, "dave", t0))
	mustNoErr(t, err)

	var cp Checkpoint
	var steps int
	for done := false; !done; steps++ {
		if steps > 10 {
			t.Fatal("purge did not finish")
		}
		pctx := context.Background()
		cp, done, err = repo.PurgeUser(pctx, "alice", cp)
		mustNoErr(t, err)
	}
	if countDocs(t, client, "users/alice/devices") != 0 || countDocs(t, client, "users/alice/notifications") != 0 {
		t.Error("alice's own data remains")
	}
	for _, p := range []string{"deviceTokens/" + TokenKey("tok-a1"), "deviceTokens/" + TokenKey("tok-a2"), "users/bob/notifications/follow_alice"} {
		if docExists(t, client, p) {
			t.Errorf("%s survived the purge", p)
		}
	}
	// carol's collapsed like row also named dave: alice is removed from it and the row is repointed at dave.
	like, err := client.Doc("users/carol/notifications/like_x").Get(ctx)
	mustNoErr(t, err)
	var ld notificationDoc
	mustNoErr(t, like.DataTo(&ld))
	if len(ld.ActorIDs) != 1 || ld.ActorIDs[0] != "dave" || ld.Actor.UserID != "dave" || ld.Actor.Handle != "h_dave" || ld.ActorCount != 1 {
		t.Errorf("carol's like row after the purge = %+v", ld)
	}
	for _, p := range []string{"deviceTokens/" + TokenKey("tok-b"), "users/bob/devices/device-bbbbbbbbbbbb", "users/bob/notifications/follow_dave"} {
		if !docExists(t, client, p) {
			t.Errorf("%s was deleted by alice's purge", p)
		}
	}
	if cp.Deleted != 2+3+2 {
		t.Errorf("deleted = %d, want 7", cp.Deleted)
	}
	// A second purge must have nothing left to do (alice is in no actorIds, so the step-2 query is empty).
	// Running it again is a clean no-op.
	_, _, err = repo.PurgeUser(ctx, "alice", Checkpoint{})
	mustNoErr(t, err)
}

func TestIntegration_ExportCarriesNoTokens(t *testing.T) {
	client := newTestClient(t)
	repo := NewFirestoreRepo(client)
	ctx := context.Background()
	register(t, repo, "alice", "device-aaaaaaaaaaaa", "SECRET-FCM-TOKEN", t0)
	_, err := repo.Create(ctx, "alice", row("follow_bob", TypeFollow, "bob", t0))
	mustNoErr(t, err)
	_, err = repo.Create(ctx, "alice", row("mention_"+postA, TypeMention, "carol", t0.Add(time.Minute)))
	mustNoErr(t, err)

	var buf bytes.Buffer
	ectx := context.Background()
	mustNoErr(t, repo.ExportUser(ectx, "alice", &buf))
	if strings.Contains(buf.String(), "SECRET-FCM-TOKEN") || strings.Contains(buf.String(), TokenKey("SECRET-FCM-TOKEN")) {
		t.Fatalf("export leaks a device token: %s", buf.String())
	}
	var out struct {
		UserID        string
		Devices       []map[string]any
		Notifications []map[string]any
	}
	if err := json.Unmarshal(buf.Bytes(), &out); err != nil {
		t.Fatalf("not valid JSON: %v\n%s", err, buf.String())
	}
	if out.UserID != "alice" || len(out.Devices) != 1 || len(out.Notifications) != 2 {
		t.Errorf("export = %+v", out)
	}
	// N-3: row ids embed other users' uids (follow_{actorUid}); the export carries no id at all.
	for _, n := range out.Notifications {
		if _, has := n["id"]; has {
			t.Errorf("export row carries an id: %v", n)
		}
	}
	if strings.Contains(buf.String(), "follow_bob") {
		t.Errorf("export leaks a notification id: %s", buf.String())
	}
	// Empty account: still valid JSON.
	buf.Reset()
	mustNoErr(t, repo.ExportUser(ctx, "nobody", &buf))
	if !json.Valid(buf.Bytes()) {
		t.Errorf("empty export is not JSON: %s", buf.String())
	}
}

// TestIntegration_FanoutAndIdempotency runs the handler's Deliver against the real repo: one row per recipient, a redelivery
// is a duplicate that pushes nothing.
func TestIntegration_FanoutAndIdempotency(t *testing.T) {
	client := newTestClient(t)
	repo := NewFirestoreRepo(client)
	rig := newRig(t, nil)
	rig.f.d.Repo = repo
	register(t, repo, "bob", "device-bbbbbbbbbbbb", "tok-b1", t0)
	register(t, repo, "bob", "device-bbbbbbbbbbbc", "tok-b2", t0)
	ev := Event{Type: TypeFollow, ActorID: "alice", RecipientIDs: []string{"bob"}, At: t0}

	ctx := context.Background()
	out, err := rig.f.Deliver(ctx, ev)
	mustNoErr(t, err)
	if out.Created != 1 || out.Pushed != 2 {
		t.Fatalf("outcome = %+v", out)
	}
	ctx = context.Background()
	out, err = rig.f.Deliver(ctx, ev)
	mustNoErr(t, err)
	if out.Duplicate != 1 || out.Pushed != 0 || len(rig.sender.sent) != 2 {
		t.Fatalf("redelivery outcome = %+v, pushes = %d", out, len(rig.sender.sent))
	}

	// Collapsed like: first creates and pushes, the next folds in with no push.
	rig.dir = newDirectory("alice", "bob", "carol")
	rig.f.d.Directory = rig.dir
	like := func(actor string) Outcome {
		o, err := rig.f.Deliver(context.Background(), Event{Type: TypeLike, ActorID: actor, RecipientIDs: []string{"bob"}, PostID: postB, At: t0})
		mustNoErr(t, err)
		return o
	}
	o := like("alice")
	if o.Created != 1 {
		t.Fatalf("first like = %+v", o)
	}
	before := len(rig.sender.sent)
	o = like("carol")
	if o.Duplicate != 1 || len(rig.sender.sent) != before {
		t.Fatalf("collapsed like = %+v, pushes %d -> %d", o, before, len(rig.sender.sent))
	}
	// Redelivering carol's like folds nothing more in.
	o = like("carol")
	if o.Duplicate != 1 {
		t.Errorf("like redelivery outcome %+v", o)
	}
	rows, err := repo.List(context.Background(), "bob", ListQuery{Limit: 10})
	mustNoErr(t, err)
	for _, n := range rows {
		if n.Type == TypeLike && len(n.ActorIDs) != 2 {
			t.Errorf("like row actors = %v", n.ActorIDs)
		}
	}
}

// racingDirectory runs hook once on the first GetProfiles, which purge step 2 calls between its query and its
// batch commit: a deterministic "concurrent write after the query".
type racingDirectory struct {
	*fakeDirectory
	hook func()
	// every re-arms the hook on each call (a row that keeps changing under the purge).
	every bool
}

func (d *racingDirectory) GetProfiles(ctx context.Context, uids []string) (map[string]identity.Profile, error) {
	if d.hook != nil {
		h := d.hook
		if !d.every {
			d.hook = nil
		}
		h()
	}
	return d.fakeDirectory.GetProfiles(ctx, uids)
}

// TestIntegration_PurgeStep2DoesNotClobberAConcurrentFold: a like folded in between the purge's query and its
// commit must not be overwritten by the stale snapshot (precondition on the update time); the batch fails and the
// inline retry applies cleanly.
func TestIntegration_PurgeStep2DoesNotClobberAConcurrentFold(t *testing.T) {
	client := newTestClient(t)
	ctx := context.Background()
	plain := NewFirestoreRepo(client)
	_, err := plain.Create(ctx, "carol", row("like_x", TypeLike, "dave", t0))
	mustNoErr(t, err)
	mustNoErr(t, plain.AddActor(ctx, "carol", "like_x", Actor{UserID: "alice", Handle: "h_alice"}, t0.Add(time.Second)))

	dir := &racingDirectory{fakeDirectory: newDirectory("dave", "erin")}
	dir.hook = func() {
		mustNoErr(t, plain.AddActor(ctx, "carol", "like_x", Actor{UserID: "erin", Handle: "h_erin"}, t0.Add(2*time.Second)))
	}
	repo := NewFirestoreRepo(client).WithDirectory(dir)
	runCtx := ctx
	_, done, err := repo.PurgeUser(runCtx, "alice", Checkpoint{Step: 2})
	mustNoErr(t, err)
	if !done {
		t.Error("the inline retry must finish the step")
	}
	// Only the retry's batch commits: 1 repointed row, the failed attempt counted nothing.
	snap, err := client.Doc("users/carol/notifications/like_x").Get(ctx)
	mustNoErr(t, err)
	var d notificationDoc
	mustNoErr(t, snap.DataTo(&d))
	if strings.Join(d.ActorIDs, ",") != "dave,erin" || d.Actor.UserID != "erin" || d.ActorCount != 2 {
		t.Errorf("the concurrent fold was clobbered or alice not removed: %+v", d)
	}
}

// TestIntegration_PurgeStep2PersistentRaceEndsInAnError: a row that changes between every query and commit must
// not loop forever as a no-progress success; after the one inline retry the step errors so the job's
// step-error budget and backoff apply.
func TestIntegration_PurgeStep2PersistentRaceEndsInAnError(t *testing.T) {
	client := newTestClient(t)
	ctx := context.Background()
	plain := NewFirestoreRepo(client)
	_, err := plain.Create(ctx, "carol", row("like_x", TypeLike, "dave", t0))
	mustNoErr(t, err)
	mustNoErr(t, plain.AddActor(ctx, "carol", "like_x", Actor{UserID: "alice", Handle: "h_alice"}, t0.Add(time.Second)))

	calls := 0
	dir := &racingDirectory{fakeDirectory: newDirectory("dave", "erin"), every: true}
	dir.hook = func() {
		calls++
		// Touch the row without changing who is displayed, so every attempt reaches GetProfiles again.
		_, err := client.Doc("users/carol/notifications/like_x").Update(ctx, []firestore.Update{{Path: "bumped", Value: calls}})
		mustNoErr(t, err)
	}
	repo := NewFirestoreRepo(client).WithDirectory(dir)
	cctx := ctx
	cp, done, err := repo.PurgeUser(cctx, "alice", Checkpoint{Step: 2})
	if err == nil || done {
		t.Fatalf("persistent race: cp=%+v done=%v err=%v, want an error", cp, done, err)
	}
	if calls != 2 {
		t.Errorf("step ran %d times, want exactly 2 (one inline retry)", calls)
	}
}

// TestIntegration_FollowRequestTypesAndErasure: a request and an accept each create one row, a re-request creates none, a suppressed protected-actor event creates none, and
// the actorIds query of the eraser finds the request row when the requester is deleted.
func TestIntegration_FollowRequestTypesAndErasure(t *testing.T) {
	client := newTestClient(t)
	repo := NewFirestoreRepo(client).WithDirectory(newDirectory("dave"))
	rig := newRig(t, nil)
	rig.f.d.Repo = repo
	rig.f.d.Audience = AudienceFunc(func(context.Context, string, string, bool) (bool, error) { return false, nil })
	register(t, repo, "bob", "device-bbbbbbbbbbbb", "tok-b1", t0)

	req := Event{Type: TypeFollowRequest, ActorID: "alice", RecipientIDs: []string{"bob"}, At: t0}
	ctx := context.Background()
	out, err := rig.f.Deliver(ctx, req)
	mustNoErr(t, err)
	if out.Created != 1 || out.Pushed != 1 {
		t.Fatalf("outcome = %+v", out)
	}
	// A withdraw and a new request inside the TTL: the row is still there, so nothing is created and there is no second push.
	ctx = context.Background()
	out, err = rig.f.Deliver(ctx, req)
	mustNoErr(t, err)
	if out.Duplicate != 1 || out.Pushed != 0 {
		t.Fatalf("re-request outcome = %+v", out)
	}
	if n := countDocs(t, client, "users/bob/notifications"); n != 1 {
		t.Errorf("bob has %d notification rows after a re-request, want 1", n)
	}

	ctx = context.Background()
	_, err = rig.f.Deliver(ctx, Event{Type: TypeFollowAccepted, ActorID: "bob", RecipientIDs: []string{"alice"}, At: t0})
	mustNoErr(t, err)

	// Suppression: a post-bearing event from an actor the recipient may not see writes nothing.
	ctx = context.Background()
	out, err = rig.f.Deliver(ctx, Event{Type: TypeMention, ActorID: "alice", RecipientIDs: []string{"bob"}, PostID: postA, At: t0})
	mustNoErr(t, err)
	if out.SuppressedProtected != 1 {
		t.Fatalf("suppressed outcome = %+v", out)
	}

	// The eraser finds the request row through actorIds when the requester is deleted.
	var cp Checkpoint
	for done := false; !done; {
		cp, done, err = repo.PurgeUser(context.Background(), "alice", cp)
		mustNoErr(t, err)
	}
	if docExists(t, client, "users/bob/notifications/follow_request_alice") {
		t.Error("the follow_request row survived the requester's purge")
	}
	if docExists(t, client, "users/alice/notifications/follow_accepted_bob") {
		t.Error("alice's own follow_accepted row survived her purge")
	}
}

// TestIntegration_MessagePushIsPushOnly: a message event writes nothing (no row, no
// badge move) and sends one push per device whose
// data holds the type and the conversation id only. The own limiter bucket throttles the 21st push inside the hour.
func TestIntegration_MessagePushIsPushOnly(t *testing.T) {
	client := newTestClient(t)
	repo := NewFirestoreRepo(client)
	rig := newRig(t, bothOn("alice", "bob"))
	rig.f.d.Repo = repo
	rig.f.d.MessagePushLimit = NewPushLimiter(20)
	rig.f.d.PushLimit = NewPushLimiter(10)
	register(t, repo, "bob", "device-bbbbbbbbbbbb", "tok-b1", t0)
	register(t, repo, "bob", "device-bbbbbbbbbbbc", "tok-b2", t0)

	ctx := context.Background()
	out, err := rig.f.Deliver(ctx, msgEvent())
	mustNoErr(t, err)
	if out.Pushed != 2 || out.Created != 0 {
		t.Fatalf("outcome = %+v", out)
	}
	if n := countDocs(t, client, "users/bob/notifications"); n != 0 {
		t.Errorf("a message left %d notification rows", n)
	}
	for _, s := range rig.sender.sent {
		m := buildMessage(s.Token, s.Push)
		if len(m.Data) != 2 || m.Data["type"] != "message" || m.Data["conversationId"] != convA {
			t.Errorf("data = %v", m.Data)
		}
	}
	if len(rig.dir.forgottenUnread) != 0 {
		t.Errorf("badge moved: %v", rig.dir.forgottenUnread)
	}

	// Worst case devices: 5 rows.
	for i := 3; i <= 5; i++ {
		register(t, repo, "bob", fmt.Sprintf("device-bbbbbbbbbb%02d", i), fmt.Sprintf("tok-b%d", i), t0)
	}
	ctx = context.Background()
	_, err = rig.f.Deliver(ctx, msgEvent())
	mustNoErr(t, err)

	// The 20/h bucket: two messages above were sent; 18 more fit, the 21st delivery is throttled before any push is sent.
	for i := 0; i < 18; i++ {
		_, err = rig.f.Deliver(context.Background(), msgEvent())
		mustNoErr(t, err)
	}
	ctx = context.Background()
	out, err = rig.f.Deliver(ctx, msgEvent())
	mustNoErr(t, err)
	if out.Throttled != 1 || out.Pushed != 0 {
		t.Fatalf("21st message = %+v", out)
	}
}

// TestIntegration_MessagePushFlagMatrix: no push when notifications or messaging is off for the recipient.
func TestIntegration_MessagePushFlagMatrix(t *testing.T) {
	for name, fl := range map[string]FlagChecker{
		"notifications off": flagSet{"bob|" + MessagingFlagName: true},
		"messaging off":     flagSet{"bob|" + FlagName: true},
	} {
		t.Run(name, func(t *testing.T) {
			client := newTestClient(t)
			repo := NewFirestoreRepo(client)
			rig := newRig(t, fl)
			rig.f.d.Repo = repo
			register(t, repo, "bob", "device-bbbbbbbbbbbb", "tok-b1", t0)
			ctx := context.Background()
			out, err := rig.f.Deliver(ctx, msgEvent())
			mustNoErr(t, err)
			if out.Pushed != 0 || len(rig.sender.sent) != 0 {
				t.Fatalf("pushed with a flag off: %+v", out)
			}
		})
	}
}
