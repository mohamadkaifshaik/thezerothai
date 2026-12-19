//go:build integration

package apiserver

// Export privacy and access over the real Build chain (Firestore, Auth, Storage and Pub/Sub emulators).
//   - TestAccountLifecycle_ExportContentsGolden: the whole export of an account with relationships to six other
//     accounts, uids/handles/emails/ids/times normalized, compared with testdata/account_export_golden.json; plus the
//     privacy greps (who blocked the subject is never listed; no third party's email, muted[] or     blocked[] data, no internal field).
//   - TestAccountLifecycle_ExportQuotaRollover: the daily exports quota resets at the IST day boundary.
//   - TestAccountLifecycle_ExportWhileDeleting: an export that is still PENDING when the deletion starts is FAILED
//     with no object; a DELETING caller can neither request nor poll one.
//   - TestAccountLifecycle_FlagOffRPCs: with account_lifecycle off, both export RPCs answer FEATURE_DISABLED
//     (DeleteAccount is never flag-gated).
// Run `go test -tags=integration ./internal/apiserver -run ExportContentsGolden -update-golden` to rewrite the golden.

import (
	"bytes"
	"context"
	"encoding/json"
	"flag"
	"fmt"
	"io"
	"math/rand"
	"net/http"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"testing"
	"time"

	"cloud.google.com/go/firestore"
	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	graphv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/graph/v1"
	identityv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1"
	postsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

var updateGolden = flag.Bool("update-golden", false, "rewrite testdata/account_export_golden.json")

// emailUser is newUser with a password-provider account whose email is verified (CreateProfile requires it), so the
// Auth record, and with it the export's account section, has an email. The Auth emulator hands out unverified
// accounts, so the test verifies the address through the admin API and signs in again for a token that carries the
// claim.
func (e *lifecycleEnv) emailUser(t *testing.T) (testUser, string) {
	t.Helper()
	email := fmt.Sprintf("t17-%d@example.test", rand.Int63())
	_, uid := mintToken(t, email)
	post := func(url string, body map[string]any, auth bool) []byte {
		raw, _ := json.Marshal(body)
		req, _ := http.NewRequest(http.MethodPost, url, bytes.NewReader(raw))
		req.Header.Set("Content-Type", "application/json")
		if auth {
			req.Header.Set("Authorization", "Bearer owner")
		}
		resp, err := http.DefaultClient.Do(req)
		if err != nil {
			t.Fatal(err)
		}
		defer resp.Body.Close()
		out, _ := io.ReadAll(resp.Body)
		if resp.StatusCode != http.StatusOK {
			t.Fatalf("%s: status %d: %s", url, resp.StatusCode, out)
		}
		return out
	}
	host := os.Getenv("FIREBASE_AUTH_EMULATOR_HOST")
	post(fmt.Sprintf("http://%s/identitytoolkit.googleapis.com/v1/projects/%s/accounts:update", host, e.cfg.ProjectID), map[string]any{"localId": uid, "emailVerified": true}, true)
	out := post(fmt.Sprintf("http://%s/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake-api-key", host), map[string]any{"email": email, "password": "correct horse battery staple", "returnSecureToken": true}, false)
	var signedIn struct {
		IDToken string `json:"idToken"`
	}
	if err := json.Unmarshal(out, &signedIn); err != nil || signedIn.IDToken == "" {
		t.Fatalf("sign in: %v: %s", err, out)
	}
	e.createProfile(t, signedIn.IDToken)
	return testUser{signedIn.IDToken, uid}, email
}

func (e *lifecycleEnv) profileOf(t *testing.T, u testUser) (handle, displayName string) {
	t.Helper()
	me, err := e.identity.GetMe(context.Background(), authed(u.token, &identityv1.GetMeRequest{}))
	if err != nil {
		t.Fatal(err)
	}
	return me.Msg.GetProfile().GetHandle(), me.Msg.GetProfile().GetDisplayName()
}

// exportOf requests an export for u, runs the job and returns the object bytes.
func (e *lifecycleEnv) exportOf(t *testing.T, u testUser, key string) (id string, raw []byte) {
	t.Helper()
	ctx := context.Background()
	exp, err := e.identity.RequestAccountExport(ctx, authed(u.token, &identityv1.RequestAccountExportRequest{IdempotencyKey: key}))
	if err != nil {
		t.Fatalf("RequestAccountExport: %v", err)
	}
	id = exp.Msg.GetExportId()
	for _, m := range e.pull(t) {
		if m["kind"] == "account_export" && m["exportId"] == id {
			if code := e.deliver(t, m); code != http.StatusNoContent {
				t.Fatalf("export delivery = %d", code)
			}
		}
	}
	rd, err := e.bucket.Object(id + ".json").NewReader(ctx)
	if err != nil {
		t.Fatalf("export object: %v", err)
	}
	defer rd.Close()
	raw, _ = io.ReadAll(rd)
	return id, raw
}

// normalizeExport replaces every value that varies between runs with a stable placeholder: known uids, handles and
// emails by the role of their owner, post ids by their position, every timestamp by "<time>".
func normalizeExport(t *testing.T, raw []byte, repl map[string]string) []byte {
	t.Helper()
	var doc any
	if err := json.Unmarshal(raw, &doc); err != nil {
		t.Fatalf("export is not valid JSON: %v\n%s", err, raw)
	}
	rfc3339 := regexp.MustCompile(`^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}`)
	var walk func(parent string, v any) any
	walk = func(parent string, v any) any {
		switch v := v.(type) {
		case map[string]any:
			for k, x := range v {
				if k == "id" && parent == "posts" {
					v[k] = "<post-id>"
					continue
				}
				if k == "id" && parent == "scheduled" { // 32 hex derived from the random uid
					v[k] = "<scheduled-id>"
					continue
				}
				v[k] = walk(k, x)
			}
			return v
		case []any:
			for i, x := range v {
				v[i] = walk(parent, x)
			}
			return v
		case string:
			if rfc3339.MatchString(v) {
				return "<time>"
			}
			s := v
			for from, to := range repl {
				s = strings.ReplaceAll(s, from, to)
			}
			return s
		}
		return v
	}
	var buf bytes.Buffer
	enc := json.NewEncoder(&buf)
	enc.SetEscapeHTML(false) // keep the <uid:A> placeholders readable
	enc.SetIndent("", "  ")
	if err := enc.Encode(walk("", doc)); err != nil {
		t.Fatal(err)
	}
	return buf.Bytes()
}

func TestAccountLifecycle_ExportContentsGolden(t *testing.T) {
	ctx := context.Background()
	e := newLifecycleEnvCfg(t, nil, relaxLimits)

	a, aEmail := e.emailUser(t)
	f, fEmail := e.emailUser(t) // A follows f
	g, _ := e.emailUser(t)      // g follows A
	x, xEmail := e.emailUser(t) // A blocks x
	y, yEmail := e.emailUser(t) // y blocks A: the blockedBy case
	z, zEmail := e.emailUser(t) // A mutes z
	w, wEmail := e.emailUser(t) // a stranger who blocks and mutes others
	v, _ := e.emailUser(t)

	key := func(s string) string { return "t17-" + s + "-" + a.uid[:10] }
	must := func(what string, err error) {
		t.Helper()
		if err != nil {
			t.Fatalf("%s: %v", what, err)
		}
	}
	e.follow(t, a, f)
	e.follow(t, g, a)
	_, err := e.graph.Block(ctx, authed(a.token, &graphv1.BlockRequest{IdempotencyKey: key("blk-x"), UserId: x.uid}))
	must("A blocks x", err)
	_, err = e.graph.Block(ctx, authed(y.token, &graphv1.BlockRequest{IdempotencyKey: key("blk-y"), UserId: a.uid}))
	must("y blocks A", err)
	_, err = e.graph.Mute(ctx, authed(a.token, &graphv1.MuteRequest{IdempotencyKey: key("mute-z"), UserId: z.uid}))
	must("A mutes z", err)
	_, err = e.graph.Block(ctx, authed(w.token, &graphv1.BlockRequest{IdempotencyKey: key("blk-v"), UserId: v.uid}))
	must("w blocks v", err)
	_, err = e.graph.Mute(ctx, authed(w.token, &graphv1.MuteRequest{IdempotencyKey: key("mute-f"), UserId: f.uid}))
	must("w mutes f", err)

	// One pending (draft held) and one cancelled (draft cleared) scheduled post in the `scheduled` section.
	e.seedScheduled(t, a.uid, key("sched-pending"), "PENDING")
	e.seedScheduled(t, a.uid, key("sched-cancelled"), "CANCELLED")

	// Two bookmarks in the `bookmarks` section, newest first; the section never carries the post's content.
	for i, at := range []time.Time{time.Date(2026, 10, 1, 8, 0, 0, 0, time.UTC), time.Date(2026, 10, 2, 8, 0, 0, 0, time.UTC)} {
		if _, err := e.fs.Doc(fmt.Sprintf("users/%s/bookmarks/%019d", a.uid, 701+i)).Set(ctx, map[string]any{"createdAt": at}); err != nil {
			t.Fatalf("seed bookmark: %v", err)
		}
	}

	// The `lists` section carries the account's OWN list with its members by handle and public id (f has one, g none),
	// never by uid; a list that another user owns and A is only a member of belongs to its owner and is absent. Fixed ids
	// keep the golden stable.
	e.seedList(t, "0000000000000000604", a.uid, []string{f.uid, g.uid})
	e.seedList(t, "0000000000000000605", f.uid, []string{a.uid, g.uid})
	// `lists_member_of` lists A's public membership (606: id, owner handle, name) and only counts the private (605) and moderator-hidden
	// (607) ones; no member other than A appears anywhere in it.
	e.seedListWith(t, "0000000000000000606", f.uid, []string{a.uid, g.uid}, false, false)
	e.seedListWith(t, "0000000000000000607", f.uid, []string{a.uid, g.uid}, false, true)

	// An accepted conversation with f and a request from g in the `messages` section. A's own messages
	// are exported in full; f's and g's only as a time and "received"; neither uid appears.
	e.seedConversation(t, a.uid, f.uid, "ACCEPTED", "", "", dmMsg{a.uid, "hello f, from A"}, dmMsg{f.uid, "SECRET-RECEIVED-REPLY from f"}, dmMsg{a.uid, "second message from A"})
	gReq := e.seedConversation(t, g.uid, a.uid, "REQUEST", a.uid, "", dmMsg{g.uid, "SECRET-RECEIVED-REQUEST from g"})
	// Conversations are exported newest first by creation: a distinct createdAt keeps the order independent of the random ids.
	must("order the request after the accepted conversation", func() error {
		_, err := e.fs.Doc("conversations/"+gReq).Update(ctx, []firestore.Update{{Path: "createdAt", Value: dmSeedBase.Add(time.Hour)}})
		return err
	}())

	// The `location` section: A's chosen area (the whole area doc, resolved through the catalogue) and the consent log.
	// No other user's data is involved; fixed ids and times keep the golden stable.
	locAt := time.Date(2026, 11, 15, 9, 0, 0, 0, time.UTC)
	must("seed location area", func() error {
		_, err := e.fs.Doc("users/"+a.uid+"/locationArea/current").Set(ctx, map[string]any{
			"areaId": "in.blr.indiranagar", "purposes": []string{"plans_nearby"}, "consentCopyVersion": 1,
			"adultConfirmedAt": locAt, "consentedAt": locAt, "updatedAt": locAt,
		})
		return err
	}())
	must("seed location consent", func() error {
		_, err := e.fs.Doc("users/"+a.uid+"/locationConsents/0000000000000000608").Set(ctx, map[string]any{
			"purpose": "plans_nearby", "action": "granted", "copyVersion": 1, "adultConfirmed": true, "at": locAt,
		})
		return err
	}())

	fHandle, _ := e.profileOf(t, f)
	for i, text := range []string{
		"plain ascii post #golden",
		"unicode ünïcödé 日本語 \U0001F600 emoji and RTL שלום مرحبا",
		"hello @" + fHandle + " from A",
	} {
		_, err = e.posts.CreatePost(ctx, authed(a.token, &postsv1.CreatePostRequest{IdempotencyKey: fmt.Sprintf("%s-%d", key("post"), i), Text: text}))
		must("CreatePost", err)
		time.Sleep(2 * time.Millisecond) // distinct createdAt, so the newest-first order is stable
	}

	// The profile section carries the extras. Fixed literals, because the golden normalizer only rewrites
	// post ids under `posts`. The legacy banner fields (the removed feature) are still on the document and must stay out
	// of the export: the golden has no bannerUrl.
	if _, err := e.fs.Doc("users/"+a.uid).Update(ctx, []firestore.Update{
		{Path: "bannerUrl", Value: "https://media.example/m/0000000000000000601.webp"},
		{Path: "bannerThumbUrl", Value: "https://media.example/m/0000000000000000601_t.webp"},
		{Path: "location", Value: "Pune"}, {Path: "website", Value: "https://example.com/me"},
		{Path: "pinnedPostId", Value: "0000000000000000602"},
		// The account's own public id is exported in the profile section (a fixed literal; this env mints none).
		{Path: "publicId", Value: "u0123456789abcdefghjkmnpqrs"},
		{Path: "homeTabs", Value: []map[string]any{{"kind": "LIST", "id": "0000000000000000603", "title": "Golden list"}}},
		// The session cut (a REMOTE device removal with device_sign_out on) is the account's own data: exported in the
		// profile section. In the past, so A's own token (signed in just now) still passes the cut check.
		{Path: "sessionsValidAfter", Value: locAt},
	}); err != nil {
		t.Fatalf("seed profile extras: %v", err)
	}
	// Other people are exported by handle and public id, never by uid (exportVersion 2): f (followed) and x (blocked)
	// have one, fixed literals like A's; g (follower) and z (muted) have none, so their rows carry the handle only.
	for _, u := range []struct {
		who testUser
		pub string
	}{{f, "u1fffffffffffffffffffffffff"}, {x, "u2xxxxxxxxxxxxxxxxxxxxxxxxx"}} {
		if _, err := e.fs.Doc("users/"+u.who.uid).Update(ctx, []firestore.Update{{Path: "publicId", Value: u.pub}}); err != nil {
			t.Fatalf("seed public id: %v", err)
		}
	}
	// The `reports` section: A reported x's account. The reported person is named by handle and public id, never by uid
	// (the stored targetId is x's uid). Seeded directly with a fixed id: ReportID hashes the random uids.
	must("seed an account report", func() error {
		_, err := e.fs.Doc("reports/00000000000000000000000000000609").Set(ctx, map[string]any{
			"reporterId": a.uid, "targetType": "ACCOUNT", "targetId": x.uid, "targetOwnerId": x.uid,
			"reason": "HARASSMENT", "note": "golden report", "status": "OPEN", "createdAt": locAt,
		})
		return err
	}())

	_, raw := e.exportOf(t, a, key("export"))

	// --- who is who ---
	repl := map[string]string{}
	role := func(name string, u testUser, email string) {
		h, d := e.profileOf(t, u)
		repl[u.uid], repl[h], repl[email] = "<uid:"+name+">", "<handle:"+name+">", "<email:"+name+">"
		_ = d
	}
	role("A", a, aEmail)
	role("f", f, fEmail)
	role("g", g, "g-has-no-email-in-the-export")
	role("x", x, xEmail)
	role("z", z, zEmail)
	golden := normalizeExport(t, raw, repl)

	path := filepath.Join("testdata", "account_export_golden.json")
	if *updateGolden {
		if err := os.MkdirAll("testdata", 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(path, golden, 0o644); err != nil {
			t.Fatal(err)
		}
	}
	want, err := os.ReadFile(path)
	if err != nil {
		t.Fatalf("golden missing (run with -update-golden): %v", err)
	}
	if strings.ReplaceAll(string(want), "\r\n", "\n") != string(golden) {
		t.Errorf("export differs from %s.\n--- got\n%s\n--- want\n%s", path, golden, want)
	}

	// --- privacy greps over the RAW bytes (not the normalized form) ---
	// No other person's uid appears anywhere in the archive, in any section, present or future: every seeded account but
	// A is named by handle and public id at most.
	for _, u := range []struct {
		role string
		who  testUser
	}{{"f (followed, list member, DM peer, list owner)", f}, {"g (follower, list member, DM peer)", g}, {"x (blocked, reported)", x}, {"y (blocks A)", y}, {"z (muted)", z}, {"w (stranger)", w}, {"v (blocked by the stranger)", v}} {
		if strings.Contains(string(raw), u.who.uid) {
			t.Errorf("the export contains the uid of %s", u.role)
		}
	}
	yHandle, _ := e.profileOf(t, y)
	wHandle, _ := e.profileOf(t, w)
	vHandle, _ := e.profileOf(t, v)
	for _, leak := range []struct{ what, needle string }{
		{"the uid of the user who blocked the subject (ADR-0008 D12)", y.uid},
		{"a private list the subject is only a member of (W5-46)", "list 605"},
		{"a moderator-hidden list the subject is only a member of (W5-46)", "list 607"},
		{"the handle of the user who blocked the subject", yHandle},
		{"the email of the user who blocked the subject", yEmail},
		{"the uid of an unrelated user who blocks others", w.uid},
		{"the handle of an unrelated user", wHandle},
		{"an unrelated user's email", wEmail},
		{"the uid of someone the stranger blocks", v.uid},
		{"the uid of a blocked user (exported by handle and public id)", x.uid},
		{"the uid of a muted user (exported by handle only)", z.uid},
		{"the handle of someone the stranger blocks", vHandle},
		{"the email of a followed user", fEmail},
		{"the email of a blocked user", xEmail},
		{"the email of a muted user", zEmail},
		{"the text of a message A received (ADR-0027 F5)", "SECRET-RECEIVED"},
		{"the key blockedBy", `"blockedBy"`},
		{"snapshotVersion", `"snapshotVersion"`},
		{"deletionJob", `"deletionJob"`},
		{"handleLower", `"handleLower"`},
		{"a password hash", `"passwordHash"`},
		{"a password salt", `"passwordSalt"`},
	} {
		if strings.Contains(string(raw), leak.needle) {
			t.Errorf("the export contains %s (%q)", leak.what, leak.needle)
		}
	}
	// The account's own status (users/{uid}.status) is internal and no section may carry a `status` key, except the
	// `scheduled` section, whose items legitimately report PENDING, PUBLISHED, CANCELLED or FAILED, and the `reports`
	// section, whose rows report the state (OPEN or RESOLVED) of a report A filed. The ban therefore runs over everything
	// except those two sections, and the account values are banned everywhere.
	var sections map[string]json.RawMessage
	if err := json.Unmarshal(raw, &sections); err != nil {
		t.Fatalf("export is not a JSON object: %v", err)
	}
	if _, ok := sections["scheduled"]; !ok {
		t.Error("the export has no scheduled section")
	}
	delete(sections, "scheduled")
	if _, ok := sections["reports"]; !ok {
		t.Error("the export has no reports section")
	}
	delete(sections, "reports")
	rest, err := json.Marshal(sections)
	if err != nil {
		t.Fatal(err)
	}
	if strings.Contains(string(rest), `"status"`) {
		t.Errorf("the export contains an internal status field outside the scheduled section: %s", rest)
	}
	if m := regexp.MustCompile(`"status"\s*:\s*"(ACTIVE|SUSPENDED|DELETING)"`).Find(raw); m != nil {
		t.Errorf("the export contains the account status (%s)", m)
	}
	// The subject's OWN relationships are in it: the blocked and muted users by public id (when they have one) and
	// handle, never by uid.
	var doc struct {
		Lists struct {
			Lists []map[string]any `json:"lists"`
		} `json:"lists"`
		Reports struct {
			Reports []map[string]any `json:"reports"`
		} `json:"reports"`
		Graph struct {
			Blocked   []map[string]any `json:"blocked"`
			Muted     []map[string]any `json:"muted"`
			Following []map[string]any `json:"following"`
			Followers []map[string]any `json:"followers"`
		} `json:"graph"`
	}
	if err := json.Unmarshal(raw, &doc); err != nil {
		t.Fatal(err)
	}
	xHandle, _ := e.profileOf(t, x)
	zHandle, _ := e.profileOf(t, z)
	if len(doc.Graph.Blocked) != 1 || doc.Graph.Blocked[0]["publicId"] != "u2xxxxxxxxxxxxxxxxxxxxxxxxx" || doc.Graph.Blocked[0]["handle"] != xHandle ||
		len(doc.Graph.Muted) != 1 || doc.Graph.Muted[0]["handle"] != zHandle ||
		len(doc.Graph.Following) != 1 || len(doc.Graph.Followers) != 1 {
		t.Errorf("the subject's own graph is wrong: %+v", doc.Graph)
	}
	// A's own list names its members by handle (and public id when they have one), one row per member; A's report on x
	// names x the same way.
	gHandle, _ := e.profileOf(t, g)
	if len(doc.Lists.Lists) != 1 || fmt.Sprint(doc.Lists.Lists[0]["members"]) != fmt.Sprint([]any{
		map[string]any{"handle": fHandle, "publicId": "u1fffffffffffffffffffffffff"}, map[string]any{"handle": gHandle},
	}) || doc.Lists.Lists[0]["memberIds"] != nil {
		t.Errorf("the subject's own list members are wrong: %+v", doc.Lists.Lists)
	}
	if len(doc.Reports.Reports) != 1 || doc.Reports.Reports[0]["targetPublicId"] != "u2xxxxxxxxxxxxxxxxxxxxxxxxx" ||
		doc.Reports.Reports[0]["targetHandle"] != xHandle || doc.Reports.Reports[0]["targetId"] != nil {
		t.Errorf("the account report is wrong: %+v", doc.Reports.Reports)
	}
	for _, rows := range [][]map[string]any{doc.Graph.Blocked, doc.Graph.Muted, doc.Graph.Following, doc.Graph.Followers} {
		for _, r := range rows {
			if _, has := r["userId"]; has {
				t.Errorf("a graph row names a person by uid: %v", r)
			}
			if _, has := r["publicId"]; has && r["publicId"] == "" {
				t.Errorf("an empty publicId is written instead of omitted: %v", r)
			}
		}
	}
}

// TestAccountLifecycle_ExportWhileDeleting: DeleteAccount arrives while an export is PENDING. The export job refuses
// to compose (FAILED, no object, no Auth call that reveals anything), a DELETING caller can no longer request or poll
// an export (ACCOUNT_RESTRICTED), and the deletion still erases the failed export doc.
func TestAccountLifecycle_ExportWhileDeleting(t *testing.T) {
	ctx := context.Background()
	e := newLifecycleEnv(t)
	a := e.newUser(t)
	exp, err := e.identity.RequestAccountExport(ctx, authed(a.token, &identityv1.RequestAccountExportRequest{IdempotencyKey: "while-deleting-export-01"}))
	if err != nil {
		t.Fatal(err)
	}
	exportMsgs := e.pull(t)
	if _, err := e.identity.DeleteAccount(ctx, authed(a.token, &identityv1.DeleteAccountRequest{IdempotencyKey: "while-deleting-delete-001"})); err != nil {
		t.Fatal(err)
	}
	e.restoreAuthSession(t, a.uid) // keep a's token usable, as it is in production (see the helper)
	deleteMsgs := e.pull(t)

	for _, m := range exportMsgs {
		if code := e.deliver(t, m); code != http.StatusNoContent {
			t.Fatalf("export delivery while DELETING = %d, want 204 (acked, not retried forever)", code)
		}
	}
	snap, err := e.fs.Doc("exports/" + exp.Msg.GetExportId()).Get(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if st, _ := snap.DataAt("status"); st != "FAILED" {
		t.Errorf("export status = %v, want FAILED", st)
	}
	if _, err := e.bucket.Object(exp.Msg.GetExportId() + ".json").Attrs(ctx); err == nil {
		t.Error("an object exists for an export of a DELETING account")
	}

	_, err = e.identity.RequestAccountExport(ctx, authed(a.token, &identityv1.RequestAccountExportRequest{IdempotencyKey: "while-deleting-export-02"}))
	if d := wireError(t, err, connect.CodePermissionDenied); d.GetReason() != commonv1.ErrorReason_ERROR_REASON_ACCOUNT_RESTRICTED {
		t.Errorf("RequestAccountExport while DELETING: reason %v", d.GetReason())
	}
	_, err = e.identity.GetAccountExport(ctx, authed(a.token, &identityv1.GetAccountExportRequest{ExportId: exp.Msg.GetExportId()}))
	if d := wireError(t, err, connect.CodePermissionDenied); d.GetReason() != commonv1.ErrorReason_ERROR_REASON_ACCOUNT_RESTRICTED {
		t.Errorf("GetAccountExport while DELETING: reason %v", d.GetReason())
	}
	if docs, err := e.fs.Collection("exports").Where("uid", "==", a.uid).Limit(5).Documents(ctx).GetAll(); err != nil || len(docs) != 1 {
		t.Errorf("exports docs for the account = %d (%v), want only the FAILED one", len(docs), err)
	}

	e.pastGate(t, a.uid)
	for _, m := range deleteMsgs {
		for code := 0; code != http.StatusNoContent; {
			code = e.deliver(t, m)
		}
	}
	if fsDocExists(t, e.fs, "exports/"+exp.Msg.GetExportId()) || fsDocExists(t, e.fs, "users/"+a.uid) {
		t.Error("the deletion left the export doc or the user doc")
	}
	e.requireNoResidue(t, a.uid)
}

// TestAccountLifecycle_FlagOffRPCs: with the account_lifecycle flag off, the two export RPCs answer FEATURE_DISABLED
// before any Firestore access, and nothing is written. DeleteAccount is not behind the flag (identity.AccountLifecycleFlag).
func TestAccountLifecycle_FlagOffRPCs(t *testing.T) {
	ctx := context.Background()
	on := newLifecycleEnv(t)
	u := on.newUser(t)
	off := &lifecycleEnv{chainEnv: newChain(t, func(c *config.Config) {
		c.FeatureAccountLifecycle = flags.Spec{Name: "account_lifecycle", Mode: flags.Off}
		c.JobsTopic, c.ExportBucket = on.cfg.JobsTopic, on.cfg.ExportBucket
	}), cfg: on.cfg}

	const svc = "/dzeroth.identity.v1.IdentityService/"
	calls := map[string]func() error{
		"RequestAccountExport": func() error {
			_, err := off.identity.RequestAccountExport(ctx, authed(u.token, &identityv1.RequestAccountExportRequest{IdempotencyKey: "flag-off-export-key-001"}))
			return err
		},
		"GetAccountExport": func() error {
			_, err := off.identity.GetAccountExport(ctx, authed(u.token, &identityv1.GetAccountExportRequest{ExportId: strings.Repeat("0", 64)}))
			return err
		},
	}
	for name, call := range calls {
		d := wireError(t, call(), connect.CodeFailedPrecondition)
		if d.GetReason() != commonv1.ErrorReason_ERROR_REASON_FEATURE_DISABLED {
			t.Errorf("%s with the flag off: reason %v", name, d.GetReason())
		}
		lines := off.requestLinesFor(svc + name)
		if len(lines) != 1 {
			t.Errorf("%s with the flag off: request lines %v, want exactly one line", name, lines)
		}
	}
	snap, _ := on.fs.Doc("users/" + u.uid).Get(ctx)
	if st, _ := snap.DataAt("status"); st != "ACTIVE" {
		t.Errorf("a flagged-off export call changed status to %v", st)
	}
}
