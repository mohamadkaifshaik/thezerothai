package main

// messages_request_pending.go is `opsctl messages request-pending-check`: the read-only check, before E2EE flag-on, that
// no conversation still in the request state (conversations/{id}.state == "REQUEST") has a requester's own dmInbox entry
// without requestPending = true (pre-#486 data, which the inbox would show as ACCEPTED). The walk and its verdicts are
// messaging.FirestoreRepo.CheckRequestPendingPage (internal/messaging/repo_request_pending_check.go).
//
// It never writes and needs no --confirm (a -prod project still asks for the typed project id, as every command does).
// Output: page numbers and counts only, as fixed-shape NOTICE audit lines (one per page, one with the totals): never a
// uid, a conversation id, a handle or a hash, keyed or not. A failed page prints only its gRPC code and, when the repo
// returned one, a fixed lower-case phrase (pageErr); the repo's errors are code-only (codeOnlyErr), never redactErr's
// keyed hashes. It keeps no checkpoint: the walk reads only REQUEST conversations (at most
// 100 reads per page of 50), so a failed run is simply run again from the start; the resume point stays in memory.
//
// Exit codes: 0 when every REQUEST conversation was judged and none mismatches; 3 when missing, absent or unjudged is
// above 0 (the flag-on gate is not met: look before flag-on); 1 on a runtime failure; 2 on a usage error.

import (
	"context"
	"errors"
	"fmt"
	"io"
	"regexp"
	"time"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/internal/messaging"
)

// exitFound is the exit code of a read-only check that ran and found something to look at.
const exitFound = 3

// errFound marks a check that ran to the end and found something (run maps it to exitFound, not 1).
var errFound = errors.New("found")

// requestPendingCheck is `opsctl messages request-pending-check`: the read-only walk of every REQUEST conversation.
func requestPendingCheck(ctx context.Context, b *backends, project string, out io.Writer, now func() time.Time) error {
	if b.requestPending == nil {
		return errors.New("messages request-pending-check: no checker configured")
	}
	var sum messaging.RequestPendingPage
	last := ""
	err := driveLoop(ctx, out, 0,
		func(ctx context.Context, n int) (int, bool, error) {
			p, err := b.requestPending.CheckRequestPendingPage(ctx, last)
			if err != nil {
				return n, false, pageErr(err) // read-only: the retry reads the same page again, nothing was added
			}
			sum.Add(p)
			if p.Last != "" {
				last = p.Last
			}
			fmt.Fprintf(out, "audit: NOTICE messages request-pending-check project=%s page=%d %s\n", project, n+1, requestPendingCounts(p))
			return n + 1, !p.More, nil
		}, func(n int) string { return fmt.Sprintf("page=%d", n) }, "request-pending-check")
	if err != nil {
		return err
	}
	fmt.Fprintf(out, "audit: NOTICE messages request-pending-check project=%s at=%s %s mismatches=%d\n",
		project, now().UTC().Format(time.RFC3339), requestPendingCounts(sum), sum.Mismatches())
	if sum.Mismatches() == 0 && sum.Unjudged == 0 {
		fmt.Fprintln(out, "request-pending-check: every pending request's requester entry carries requestPending (exit 0)")
		return nil
	}
	fmt.Fprintf(out, "request-pending-check: found missing=%d absent=%d unjudged=%d (exit %d: look before E2EE flag-on)\n",
		sum.Missing, sum.Absent, sum.Unjudged, exitFound)
	return errFound
}

// safePageMsg is the shape of the fixed messages the messaging operator walks put on a code-only error
// ("messaging: request-pending read entries"): lower-case words, spaces and dashes, never an id, a path or a hash.
var safePageMsg = regexp.MustCompile(`^messaging: [a-z][a-z -]*$`)

// pageErr is what the id-free walks (request-pending-check, plaintext-count, purge-plaintext) print and return for a
// failed repo call: the gRPC code, plus the repo's message only when it is one of the fixed code-only phrases. Anything
// else (a client error naming a document path, a redacted error carrying keyed hashes) is reduced to its code, so no uid,
// conversation id or hash reaches stdout or stderr whatever the repo returns.
func pageErr(err error) error {
	code := status.Code(err)
	if code == codes.Unknown {
		switch {
		case errors.Is(err, context.Canceled):
			code = codes.Canceled
		case errors.Is(err, context.DeadlineExceeded):
			code = codes.DeadlineExceeded
		}
	}
	if s, ok := status.FromError(err); ok && safePageMsg.MatchString(s.Message()) {
		return fmt.Errorf("%s (%s)", s.Message(), code)
	}
	return fmt.Errorf("repo call failed (%s)", code)
}

// requestPendingCounts is the fixed-shape counts part of an audit line.
func requestPendingCounts(p messaging.RequestPendingPage) string {
	return fmt.Sprintf("conversations=%d fine=%d missing=%d absent=%d cleared=%d recipient_gone=%d requester_gone=%d unjudged=%d",
		p.Conversations, p.Fine, p.Missing, p.Absent, p.Cleared, p.RecipientGone, p.RequesterGone, p.Unjudged)
}
