package messaging

// repo_request_pending_check.go is the read-only walk of `opsctl messages request-pending-check`: before E2EE flag-on,
// confirm that no conversation still in the request state has a requester's own dmInbox entry without requestPending
// (data written before #486, which the inbox would show as ACCEPTED; model.go EntryDoc.RequestPending).
//
// "Pending request" is stored on the conversation: conversations/{id}.state == "REQUEST" (stateRequest, ConvDoc.State),
// with requestFrom the requester and requestTo the recipient. Send creates it so (plan.go decideSend, repo_firestore.go
// Send), the recipient's reply (Send, AcceptNow) or Accept (repo_accept_delete.go) moves it to "ACCEPTED", and nothing
// moves it back. While it is REQUEST, the requester's users/{requestFrom}/dmInbox/{id} carries requestPending = true
// (Send writes it on every requester message), with three legitimate exceptions this walk counts apart:
//   - the requester deleted the conversation for themselves (DeleteConversation): the entry is gone and
//     clearedAt.{requestFrom} is set (a later requester message recreates the entry with the flag);
//   - the recipient was erased: MarkGone deleted the flag on purpose (W7-25, a request whose recipient is gone is
//     read-only, never "waiting");
//   - the requester was erased (or is being erased): their entries are deleted by the eraser.
//
// It never writes. Query: `conversations WHERE state == "REQUEST" ORDER BY __name__ LIMIT 50` (Select of the fields the
// verdict needs). That is one equality filter ordered by document id, served by the automatic single-field index on
// conversations.state (no fieldOverride exempts it, firebase/firestore.indexes.json): no composite index is needed.
// Then one GetAll of the page's requester entries. Worst case per page: 50 conversation reads + 50 entry reads; a
// conversation that cannot be judged costs no entry read.

import (
	"context"
	"errors"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"
)

// RequestPendingCheckPage is the number of REQUEST conversations one CheckRequestPendingPage call reads.
const RequestPendingCheckPage = 50

// requestPendingConvFields is the Select of the walk: what the verdict reads, nothing else (no preview, no key material).
var requestPendingConvFields = []string{"kind", "participants", "state", "requestFrom", "requestTo", "gone", "clearedAt"}

// RequestPendingPage is what one CheckRequestPendingPage call found (counts only, plus the cursor).
type RequestPendingPage struct {
	// Last is the id of the last conversation read (the next call's `after`); More is true when the page was full.
	Last string
	More bool
	// Conversations is how many REQUEST conversations were read.
	Conversations int
	// Fine: the requester's dmInbox entry exists and holds requestPending = true.
	Fine int
	// Missing: the entry exists without requestPending = true (absent, false or not a bool). The inbox reads it as
	// ACCEPTED: the pre-#486 mismatch this check looks for.
	Missing int
	// Absent: no entry, and the requester never deleted the conversation for themselves (no clearedAt.{requestFrom}).
	Absent int
	// Cleared: no entry because the requester deleted the conversation for themselves (expected, not a mismatch).
	Cleared int
	// RecipientGone and RequesterGone: one side is erased or being erased (expected, not judged further).
	RecipientGone, RequesterGone int
	// Unjudged: the conversation cannot be judged (it does not decode, is not a two-party DIRECT conversation, or its
	// requestFrom / requestTo do not name its two participants).
	Unjudged int
}

// Add sums b into p (Last and More are b's: the latest page's).
func (p *RequestPendingPage) Add(b RequestPendingPage) {
	p.Last, p.More = b.Last, b.More
	p.Conversations += b.Conversations
	p.Fine += b.Fine
	p.Missing += b.Missing
	p.Absent += b.Absent
	p.Cleared += b.Cleared
	p.RecipientGone += b.RecipientGone
	p.RequesterGone += b.RequesterGone
	p.Unjudged += b.Unjudged
}

// Mismatches is how many requester entries contradict the conversation state (Missing + Absent).
func (p RequestPendingPage) Mismatches() int { return p.Missing + p.Absent }

// RequestPendingChecker is the operator seam of `opsctl messages request-pending-check`. The FirestoreRepo implements
// it; it is not part of the Repo the service uses.
type RequestPendingChecker interface {
	// CheckRequestPendingPage reads at most RequestPendingCheckPage REQUEST conversations after `after` ("" = from the
	// start) in document id order and judges each requester's dmInbox entry. Read-only; a failed call can be repeated
	// with the same `after`.
	CheckRequestPendingPage(ctx context.Context, after string) (RequestPendingPage, error)
}

var _ RequestPendingChecker = (*FirestoreRepo)(nil)

// pendingVerdict is the conversation-level verdict of the walk.
type pendingVerdict int

const (
	pendingNeedsEntry pendingVerdict = iota // judgeable: the requester's entry decides
	pendingUnjudged
	pendingRequesterGone
	pendingRecipientGone
)

// erasedUID reports whether uid is the eraser's placeholder (current or legacy) or marked gone on c.
func erasedUID(c ConvDoc, uid string) bool {
	return uid == DeletedUID || uid == legacyDeletedUID || c.isGone(uid)
}

// judgeRequestConv is the conversation-level verdict of a REQUEST conversation (the requester's erasure first: an erased
// requester has no entry to judge whatever the recipient's state).
func judgeRequestConv(c ConvDoc) pendingVerdict {
	if c.State != stateRequest || (c.Kind != "" && c.Kind != kindDirect) || len(c.Participants) != 2 {
		return pendingUnjudged
	}
	if c.RequestFrom == "" || c.RequestTo == "" || c.RequestFrom == c.RequestTo || !c.hasParticipant(c.RequestFrom) || !c.hasParticipant(c.RequestTo) {
		return pendingUnjudged
	}
	if erasedUID(c, c.RequestFrom) {
		return pendingRequesterGone
	}
	if erasedUID(c, c.RequestTo) {
		return pendingRecipientGone
	}
	return pendingNeedsEntry
}

// entryVerdict is the verdict on the requester's dmInbox entry of a judgeable REQUEST conversation.
type entryVerdict int

const (
	entryFine    entryVerdict = iota // the entry holds requestPending = true
	entryMissing                     // the entry exists without requestPending = true (a mismatch)
	entryAbsent                      // no entry and no clearedAt.{requestFrom} (a mismatch)
	entryCleared                     // no entry because the requester deleted the conversation for themselves
)

// judgeEntry is the pure requestPending judgement of one requester entry: exists and data are the entry document (data
// is ignored when it does not exist), cleared is whether the conversation holds clearedAt.{requestFrom}.
func judgeEntry(exists bool, data map[string]any, cleared bool) entryVerdict {
	switch {
	case !exists && cleared:
		return entryCleared
	case !exists:
		return entryAbsent
	case isRequestPending(data):
		return entryFine
	default:
		return entryMissing
	}
}

// judgeRequesterEntry adds the verdict of the requester's entry snapshot (missing documents included) to out.
func judgeRequesterEntry(c ConvDoc, snap *firestore.DocumentSnapshot, out *RequestPendingPage) {
	exists := snap != nil && snap.Exists()
	var data map[string]any
	if exists {
		data = snap.Data()
	}
	_, cleared := c.ClearedAt[c.RequestFrom]
	switch judgeEntry(exists, data, cleared) {
	case entryFine:
		out.Fine++
	case entryMissing:
		out.Missing++
	case entryAbsent:
		out.Absent++
	case entryCleared:
		out.Cleared++
	}
}

// codeOnlyErr is a Firestore client error reduced to its gRPC code: the client's own text can carry full document paths
// (GetAll names the missing or duplicate document, `users/{uid}/dmInbox/{convId}`), and redactErr only scrubs the ids it
// is given. For the operator walks whose output must hold no uid, no conversation id and no hash (keyed or not). A context
// cancellation or deadline keeps its code. The result is a gRPC status error whose message is the fixed "messaging: "+what
// (what is a constant phrase of lower-case words), so a caller can still read the code with status.Code.
func codeOnlyErr(what string, err error) error {
	code := status.Code(err)
	if code == codes.Unknown {
		switch {
		case errors.Is(err, context.Canceled):
			code = codes.Canceled
		case errors.Is(err, context.DeadlineExceeded):
			code = codes.DeadlineExceeded
		}
	}
	return status.Error(code, "messaging: "+what)
}

// isRequestPending is the entry-level rule: requestPending is set and is the boolean true. Absent, false or any other
// type reads as not pending (the inbox shows the row as ACCEPTED).
func isRequestPending(data map[string]any) bool {
	v, ok := data["requestPending"].(bool)
	return ok && v
}

// CheckRequestPendingPage implements RequestPendingChecker (see the file comment for the query and its index).
// Errors carry a gRPC code only (codeOnlyErr): no id, path or hash.
func (r *FirestoreRepo) CheckRequestPendingPage(ctx context.Context, after string) (RequestPendingPage, error) {
	q := r.client.Collection(conversationsCollection).Where("state", "==", stateRequest).OrderBy(firestore.DocumentID, firestore.Asc)
	if after != "" {
		q = q.StartAfter(r.convRef(after))
	}
	docs, err := q.Select(requestPendingConvFields...).Limit(RequestPendingCheckPage).Documents(ctx).GetAll()
	if err != nil {
		return RequestPendingPage{}, codeOnlyErr("request-pending list conversations", err)
	}
	out := RequestPendingPage{Last: after, More: len(docs) == RequestPendingCheckPage}
	convs := make([]ConvDoc, 0, len(docs))
	refs := make([]*firestore.DocumentRef, 0, len(docs))
	for _, d := range docs {
		out.Conversations++
		out.Last = d.Ref.ID
		var conv ConvDoc
		if derr := d.DataTo(&conv); derr != nil {
			out.Unjudged++ // counted, not fatal: the check reports what it cannot judge
			continue
		}
		switch judgeRequestConv(conv) {
		case pendingUnjudged:
			out.Unjudged++
		case pendingRequesterGone:
			out.RequesterGone++
		case pendingRecipientGone:
			out.RecipientGone++
		default:
			convs = append(convs, conv)
			refs = append(refs, r.inboxRef(conv.RequestFrom, d.Ref.ID))
		}
	}
	if len(refs) == 0 {
		return out, nil
	}
	snaps, err := r.client.GetAll(ctx, refs)
	if err != nil {
		return RequestPendingPage{}, codeOnlyErr("request-pending read entries", err)
	}
	if len(snaps) != len(refs) {
		return RequestPendingPage{}, status.Error(codes.Internal, "messaging: request-pending read entries count mismatch")
	}
	for i, s := range snaps {
		judgeRequesterEntry(convs[i], s, &out)
	}
	return out, nil
}
