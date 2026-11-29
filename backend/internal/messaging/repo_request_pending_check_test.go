package messaging

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"testing"
	"time"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"
)

func TestJudgeRequestConv(t *testing.T) {
	t.Parallel()
	base := func() ConvDoc {
		return ConvDoc{Kind: kindDirect, State: stateRequest, Participants: []string{"ua", "ub"}, RequestFrom: "ua", RequestTo: "ub"}
	}
	tests := []struct {
		name string
		mod  func(c *ConvDoc)
		want pendingVerdict
	}{
		{"judgeable", func(*ConvDoc) {}, pendingNeedsEntry},
		{"kind absent reads as direct", func(c *ConvDoc) { c.Kind = "" }, pendingNeedsEntry},
		{"accepted", func(c *ConvDoc) { c.State = stateAccepted }, pendingUnjudged},
		{"other kind", func(c *ConvDoc) { c.Kind = "GROUP" }, pendingUnjudged},
		{"three participants", func(c *ConvDoc) { c.Participants = append(c.Participants, "uc") }, pendingUnjudged},
		{"no requestFrom", func(c *ConvDoc) { c.RequestFrom = "" }, pendingUnjudged},
		{"no requestTo", func(c *ConvDoc) { c.RequestTo = "" }, pendingUnjudged},
		{"requestFrom not a participant", func(c *ConvDoc) { c.RequestFrom = "uz" }, pendingUnjudged},
		{"self request", func(c *ConvDoc) { c.RequestTo = "ua" }, pendingUnjudged},
		{"requester gone", func(c *ConvDoc) { c.Gone = []string{"ua"} }, pendingRequesterGone},
		{"requester rewritten", func(c *ConvDoc) { c.Participants[0], c.RequestFrom = DeletedUID, DeletedUID }, pendingRequesterGone},
		{"requester legacy placeholder", func(c *ConvDoc) { c.Participants[0], c.RequestFrom = legacyDeletedUID, legacyDeletedUID }, pendingRequesterGone},
		{"recipient gone", func(c *ConvDoc) { c.Gone = []string{"ub"} }, pendingRecipientGone},
		{"recipient rewritten", func(c *ConvDoc) { c.Participants[1], c.RequestTo = DeletedUID, DeletedUID }, pendingRecipientGone},
		{"both gone: requester first", func(c *ConvDoc) { c.Gone = []string{"ub", "ua"} }, pendingRequesterGone},
	}
	for _, tt := range tests {
		c := base()
		tt.mod(&c)
		if got := judgeRequestConv(c); got != tt.want {
			t.Errorf("%s: got %d, want %d", tt.name, got, tt.want)
		}
	}
}

func TestIsRequestPending(t *testing.T) {
	t.Parallel()
	tests := []struct {
		name string
		data map[string]any
		want bool
	}{
		{"true", map[string]any{"requestPending": true}, true},
		{"false", map[string]any{"requestPending": false}, false},
		{"not a bool", map[string]any{"requestPending": "true"}, false},
		{"an int", map[string]any{"requestPending": int64(1)}, false},
		{"absent", map[string]any{"peerId": "ub"}, false},
		{"no data", nil, false},
	}
	for _, tt := range tests {
		if got := isRequestPending(tt.data); got != tt.want {
			t.Errorf("%s: got %v, want %v", tt.name, got, tt.want)
		}
	}
}

// judgeEntry is the whole requestPending judgement of one requester entry.
func TestJudgeEntry(t *testing.T) {
	t.Parallel()
	tests := []struct {
		name    string
		exists  bool
		data    map[string]any
		cleared bool
		want    entryVerdict
	}{
		{"pending", true, map[string]any{"requestPending": true}, false, entryFine},
		{"pending, also cleared earlier", true, map[string]any{"requestPending": true}, true, entryFine},
		{"field absent", true, map[string]any{"peerId": "ub"}, false, entryMissing},
		{"false", true, map[string]any{"requestPending": false}, false, entryMissing},
		{"not a bool", true, map[string]any{"requestPending": "true"}, false, entryMissing},
		{"exists, no data", true, nil, false, entryMissing},
		{"exists without the flag, cleared earlier", true, map[string]any{}, true, entryMissing},
		{"no entry", false, nil, false, entryAbsent},
		{"no entry, cleared", false, nil, true, entryCleared},
		{"no entry, stale data ignored", false, map[string]any{"requestPending": true}, false, entryAbsent},
	}
	for _, tt := range tests {
		if got := judgeEntry(tt.exists, tt.data, tt.cleared); got != tt.want {
			t.Errorf("%s: got %d, want %d", tt.name, got, tt.want)
		}
	}
}

// A client error naming a document path keeps only its code: no uid, no conversation id, no hash.
func TestCodeOnlyErr(t *testing.T) {
	t.Parallel()
	const uid, conv = "LeakUid0000000000000000000ab", "feedfacefeedfacefeedfacefeedface"
	tests := []struct {
		name string
		err  error
		code codes.Code
	}{
		{"status", status.Error(codes.NotFound, "documents/users/"+uid+"/dmInbox/"+conv), codes.NotFound},
		{"wrapped status", fmt.Errorf("getAll %s: %w", conv, status.Error(codes.Unavailable, uid)), codes.Unavailable},
		{"plain", errors.New("firestore: " + uid + "/" + conv), codes.Unknown},
		{"cancelled", fmt.Errorf("x %s: %w", conv, context.Canceled), codes.Canceled},
		{"deadline", context.DeadlineExceeded, codes.DeadlineExceeded},
	}
	for _, tt := range tests {
		got := codeOnlyErr("request-pending read entries", tt.err)
		if status.Code(got) != tt.code || got.Error() != "rpc error: code = "+tt.code.String()+" desc = messaging: request-pending read entries" {
			t.Errorf("%s: got %q (code %s), want code %s", tt.name, got, status.Code(got), tt.code)
		}
		if strings.Contains(got.Error(), uid) || strings.Contains(got.Error(), conv) {
			t.Errorf("%s: an id survived: %q", tt.name, got)
		}
	}
}

// A nil snapshot is a missing entry: Cleared when the requester deleted the conversation for themselves, else Absent.
func TestJudgeRequesterEntry_Missing(t *testing.T) {
	t.Parallel()
	c := ConvDoc{RequestFrom: "ua"}
	var out RequestPendingPage
	judgeRequesterEntry(c, nil, &out)
	c.ClearedAt = map[string]time.Time{"ua": time.Unix(1, 0)}
	judgeRequesterEntry(c, nil, &out)
	if out.Absent != 1 || out.Cleared != 1 || out.Mismatches() != 1 {
		t.Errorf("got %+v", out)
	}
}

func TestRequestPendingPage_Add(t *testing.T) {
	t.Parallel()
	var p RequestPendingPage
	p.Add(RequestPendingPage{Last: "a", More: true, Conversations: 3, Fine: 1, Missing: 1, Absent: 1})
	p.Add(RequestPendingPage{Last: "b", Conversations: 4, Cleared: 1, RecipientGone: 1, RequesterGone: 1, Unjudged: 1})
	want := RequestPendingPage{Last: "b", Conversations: 7, Fine: 1, Missing: 1, Absent: 1, Cleared: 1, RecipientGone: 1, RequesterGone: 1, Unjudged: 1}
	if p != want || p.Mismatches() != 2 {
		t.Errorf("got %+v", p)
	}
}
