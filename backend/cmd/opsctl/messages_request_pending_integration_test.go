//go:build integration

package main

import (
	"bytes"
	"context"
	"fmt"
	"strings"
	"testing"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/internal/messaging"
)

// End-to-end emulator test of `opsctl messages request-pending-check`: the real run() flag handling and output over the
// real messaging repo, on a fresh emulator project per test.

type reqPendingSeed struct {
	t      *testing.T
	client *firestore.Client
	ids    []string // every uid and conversation id seeded: none may reach the output
}

// conv writes one conversation between requester and recipient and returns its id.
func (s *reqPendingSeed) conv(requester, recipient, state string, extra map[string]any) string {
	s.t.Helper()
	id := messaging.ConversationID(requester, recipient)
	doc := map[string]any{
		"kind": "DIRECT", "participants": []string{requester, recipient}, "state": state,
		"requestFrom": requester, "requestTo": recipient, "requestCount": 1,
		"createdAt": time.Unix(1_700_000_000, 0), "updatedAt": time.Unix(1_700_000_000, 0),
	}
	for k, v := range extra {
		if v == nil {
			delete(doc, k)
			continue
		}
		doc[k] = v
	}
	if _, err := s.client.Collection("conversations").Doc(id).Set(context.Background(), doc); err != nil {
		s.t.Fatal(err)
	}
	s.ids = append(s.ids, id, requester, recipient)
	return id
}

// entry writes uid's dmInbox entry for convID; pending nil leaves requestPending out.
func (s *reqPendingSeed) entry(uid, peer, convID string, pending any) {
	s.t.Helper()
	doc := map[string]any{
		"peerId": peer, "peer": map[string]any{"displayName": "Peer " + peer, "handle": "h" + peer},
		"lastMessageAt": time.Unix(1_700_000_000, 0), "unreadCount": 0, "silent": false,
		"last": map[string]any{"messageId": "m1", "fromSelf": true, "snippet": "hello", "state": "VISIBLE"},
	}
	if pending != nil {
		doc["requestPending"] = pending
	}
	if _, err := s.client.Collection("users").Doc(uid).Collection("dmInbox").Doc(convID).Set(context.Background(), doc); err != nil {
		s.t.Fatal(err)
	}
}

func runRequestPendingCLI(t *testing.T, client *firestore.Client, project string) (code int, stdout, stderr string) {
	t.Helper()
	open := func(context.Context, string) (*backends, error) {
		return &backends{requestPending: messaging.NewFirestoreRepo(client, nil), close: func() {}}, nil
	}
	var out, errOut bytes.Buffer
	code = run(context.Background(), []string{"messages", "request-pending-check", "--project", project}, strings.NewReader(""), &out, &errOut, open, time.Now)
	return code, out.String(), errOut.String()
}

func (s *reqPendingSeed) assertNoIDs(out string) {
	s.t.Helper()
	for _, id := range s.ids {
		if strings.Contains(out, id) {
			s.t.Errorf("seeded id %q reached the output:\n%s", id, out)
		}
	}
	if strings.Contains(out, "Peer ") || strings.Contains(out, "hello") {
		s.t.Errorf("entry content reached the output:\n%s", out)
	}
}

// Every case once, plus 55 fine requests so the walk crosses a page boundary (pages of 50).
func TestRequestPendingCheck_Integration_Mismatches(t *testing.T) {
	client, project := backfillTestClient(t)
	s := &reqPendingSeed{t: t, client: client}
	u := func(name string) string { return fmt.Sprintf("rp%s%s", name, strings.Repeat("x", 24-len(name))) }

	for i := range 55 {
		a, b := u(fmt.Sprintf("fa%02d", i)), u(fmt.Sprintf("fb%02d", i))
		s.entry(a, b, s.conv(a, b, "REQUEST", nil), true)
	}
	// Missing: the entry exists without the field, or with false (both read as ACCEPTED in the inbox).
	s.entry(u("ma"), u("mb"), s.conv(u("ma"), u("mb"), "REQUEST", nil), nil)
	s.entry(u("na"), u("nb"), s.conv(u("na"), u("nb"), "REQUEST", nil), false)
	// Absent: no entry, never deleted by the requester.
	s.conv(u("aa"), u("ab"), "REQUEST", nil)
	// Cleared: no entry, the requester deleted it for themselves.
	s.conv(u("ca"), u("cb"), "REQUEST", map[string]any{"clearedAt": map[string]any{u("ca"): time.Unix(1_700_000_100, 0)}})
	// Recipient erased: MarkGone deleted the flag on purpose.
	s.entry(u("ga"), u("gb"), s.conv(u("ga"), u("gb"), "REQUEST", map[string]any{"gone": []string{u("gb")}}), nil)
	// Requester erased and rewritten: no entry to judge.
	rid := messaging.ConversationID(u("ra"), u("rb"))
	if _, err := client.Collection("conversations").Doc(rid).Set(context.Background(), map[string]any{
		"kind": "DIRECT", "participants": []string{messaging.DeletedUID, u("rb")}, "state": "REQUEST",
		"requestFrom": messaging.DeletedUID, "requestTo": u("rb"), "gone": []string{messaging.DeletedUID},
	}); err != nil {
		t.Fatal(err)
	}
	s.ids = append(s.ids, rid, u("rb"))
	// Unjudged: no requestFrom.
	s.conv(u("ua"), u("ub"), "REQUEST", map[string]any{"requestFrom": nil})
	// Accepted: never read, whatever its entry holds.
	s.entry(u("xa"), u("xb"), s.conv(u("xa"), u("xb"), "ACCEPTED", nil), nil)

	code, out, stderr := runRequestPendingCLI(t, client, project)
	if code != exitFound {
		t.Fatalf("exit %d, want %d (stderr %q):\n%s", code, exitFound, stderr, out)
	}
	want := "conversations=62 fine=55 missing=2 absent=1 cleared=1 recipient_gone=1 requester_gone=1 unjudged=1 mismatches=3"
	if !strings.Contains(out, want) {
		t.Errorf("totals line lacks %q:\n%s", want, out)
	}
	if !strings.Contains(out, "page=2 ") {
		t.Errorf("the walk did not reach a second page:\n%s", out)
	}
	if want := "request-pending-check: found missing=2 absent=1 unjudged=1 (exit 3: look before E2EE flag-on)\n"; !strings.HasSuffix(out, want) {
		t.Errorf("the last line is not %q:\n%s", want, out)
	}
	s.assertNoIDs(out + stderr)
}

// Only expected states: exit 0.
func TestRequestPendingCheck_Integration_Clean(t *testing.T) {
	client, project := backfillTestClient(t)
	s := &reqPendingSeed{t: t, client: client}
	s.entry("rpcleanfinea", "rpcleanfineb", s.conv("rpcleanfinea", "rpcleanfineb", "REQUEST", nil), true)
	s.conv("rpcleanclra", "rpcleanclrb", "REQUEST", map[string]any{"clearedAt": map[string]any{"rpcleanclra": time.Unix(1_700_000_100, 0)}})
	s.entry("rpcleanacca", "rpcleanaccb", s.conv("rpcleanacca", "rpcleanaccb", "ACCEPTED", nil), nil)

	code, out, stderr := runRequestPendingCLI(t, client, project)
	if code != 0 {
		t.Fatalf("exit %d (stderr %q):\n%s", code, stderr, out)
	}
	if want := "conversations=2 fine=1 missing=0 absent=0 cleared=1 recipient_gone=0 requester_gone=0 unjudged=0 mismatches=0"; !strings.Contains(out, want) {
		t.Errorf("totals line lacks %q:\n%s", want, out)
	}
	s.assertNoIDs(out + stderr)
}
