// moderation.go holds the moderator commands: reports list|show|resolve, takedown-post,
// restore-post, suspend-user, unsuspend-user. There is no admin console at Stage 0; the founder runs these from
// their machine with Application Default Credentials, with the same --project / typed-prod-confirmation rules as
// every other opsctl command.
//
// suspend-user reads and writes one document per post of the user, once, in batches of 250. Each hidden post is two writes
// (the post and its postRemovals entry); unsuspend-user and restore-post write a RESTORED entry the same way. It then waits
// out the instance cache TTL and runs one settle pass over the posts of the last suspendSkew, then sweeps the notification
// rows other users hold about the suspended account (security audit N-4: one collection-group array-contains query on
// actorIds, 500 rows a page; one delete or update per row).
package main

import (
	"context"
	"errors"
	"fmt"
	"io"
	"regexp"
	"strings"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/moderation"
	"github.com/dzeroth/dzeroth/backend/internal/notifications"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
)

const (
	// settleWait is how long suspend-user waits before the settle pass: every warm instance caches the account
	// status for at most CACHE_TTL (capped at config.MaxCacheTTL), so after this a post can no
	// longer be accepted from the suspended account. The margin covers in-flight requests (Cloud Run's 10 s).
	settleWait = config.MaxCacheTTL + 15*time.Second
	// suspendSkew moves the settle pass's lower bound before the moment suspension started, so server/operator
	// clock skew and a post created while the status write was in flight are still inside it.
	suspendSkew = 2 * time.Minute
)

// usageError marks a command-line mistake (exit code 2, like the flag errors) as opposed to a runtime failure.
type usageError struct{ msg string }

func (e *usageError) Error() string { return e.msg }

func usageErr(msg string) error { return &usageError{msg: msg} }

// accountStatusSetter is identity.FirestoreRepo's moderation write (the existing identity module, never Auth).
type accountStatusSetter interface {
	SetAccountStatus(ctx context.Context, uid string, from, to identity.AccountStatus, now time.Time) (bool, error)
}

var (
	postIDRe   = regexp.MustCompile(`^[0-9]{19}$`)
	reportIDRe = regexp.MustCompile(`^[0-9a-f]{32}$`)
)

// modArgs are the flag values the moderator commands use.
type modArgs struct {
	id, post, report, status, resolution, note string
	// list is recount-list-follows' --list id.
	list string
	// fields is clear-profile-fields' --fields list (parsed by identity.ParseProfileFields).
	fields string
	limit  int
	dryRun bool
	// since and pageToken are the flags of community restore-hidden and hidden.
	since, pageToken string
}

const modUsage = `  opsctl reports list     --project P [--status OPEN|RESOLVED] [--limit N (default 20, max 50)]
  opsctl reports clusters --project P [--limit N (default 20, max 50)]   (anti-brigading cluster view by target)
  opsctl reports show     --project P --id REPORT
  opsctl reports resolve  --project P --id REPORT --resolution NO_ACTION|DISMISSED [--note TEXT]
                          (TAKEDOWN, SUSPENDED and PROFILE_CLEARED are set by takedown-post / suspend-user / clear-profile-fields --report;
                          resolving a case's last open report closes the case)
  opsctl reports backfill-cases --project P   (one-off after the cases deploy: folds OPEN reports filed before it into
                          their moderation cases; re-running is safe, a report with a case is skipped)
  opsctl reports hold          --project P --id CASE --note TEXT   (ADMIN: preservation hold, e.g. a law-enforcement request;
                          nothing of the case expires and the target's account deletion keeps it)
  opsctl reports release-hold  --project P --id CASE --note TEXT   (ADMIN: the hold no longer applies; the case's reports
                          and evidence expire again, counted from now. Re-running either one repairs an interrupted run)
  opsctl takedown-post    --project P --post POSTID [--report REPORT] [--note TEXT]
  opsctl restore-post     --project P --post POSTID
  opsctl lockdown-post    --project P --post POSTID [--note TEXT] [--dry-run]   (24h content lockdown)
  opsctl unlock-post      --project P --post POSTID [--dry-run]                 (lift content lockdown)
  opsctl suspend-user     --project P --uid U [--report REPORT] [--dry-run]   (hides every post, waits ~75 s, settle pass)
  opsctl unsuspend-user   --project P --uid U [--dry-run]                    (restores only suspension-hidden posts)
  opsctl messages takedown CONVERSATION_ID:MESSAGE_ID --project P [--report REPORT] [--note TEXT] [--dry-run]
                          (tombstones one direct message as REMOVED: text cleared, both inbox previews rewritten)
  opsctl messages takedown-group GROUP_ID:MESSAGE_ID --project P [--report REPORT] [--note TEXT] [--dry-run]
                          (removes one group text message for every member: text and ciphertext cleared, preview rewritten)
  opsctl messages loghash CONVERSATION_ID   (no --project, no Firestore: prints the keyed conversation_hash of the request logs; needs CURSOR_HMAC_KEY in the environment)
  opsctl polls loghash POST_ID   (no --project, no Firestore: prints the keyed post_hash of the VotePoll request line and the poll_vote_contention WARN; needs CURSOR_HMAC_KEY in the environment)
  opsctl messages migrate-placeholder --project P [--dry-run]   (DEV ONLY, one-off: placeholder "deleted" -> "_deleted" in conversations, messages and entries; refuses *-prod)
  opsctl messages plaintext-count --project P   (read-only, allowed on prod: counts the plaintext DMs that still hold readable text)
  opsctl messages request-pending-check --project P   (read-only, allowed on prod: counts REQUEST conversations whose
                          requester's dmInbox entry lacks requestPending (pre-#486 data); counts only, no ids;
                          exit 0 = none, 3 = missing, absent or unjudged entries found, look before E2EE flag-on)
  opsctl messages purge-plaintext --project P --confirm YYYY-MM-DD [--dry-run] [--checkpoint FILE] [--resume | --force]
                          (IRREVERSIBLE: deletes the text, request digest and shared post id of every plaintext DM and
                          rewrites the inbox previews that showed them; --confirm must be today's date in IST, so a
                          pasted old command fails. Prints page numbers and counts only. The resume point lives in the
                          checkpoint file (default ./purge-plaintext.checkpoint.json, 0600, written after every page):
                          it holds a conversation id, so do not share it or paste it anywhere; --resume continues it,
                          --force starts over; an existing file is never overwritten without one of them. --dry-run
                          writes nothing, not even a checkpoint. Confirm the result with messages plaintext-count)
`

// reportsCommand dispatches `opsctl reports <list|show|resolve|backfill-cases|hold|release-hold>`. sub is the first positional argument.
func reportsCommand(ctx context.Context, b *backends, sub string, a modArgs, out io.Writer, now func() time.Time) error {
	cctx, cancel := context.WithTimeout(ctx, callTimeout)
	defer cancel()
	switch sub {
	case "clusters":
		lister, ok := b.reports.(interface {
			ListOpenClusters(context.Context, int) ([]moderation.Case, error)
		})
		if !ok {
			return errors.New("opsctl: reports backend does not support cluster listing")
		}
		cases, err := lister.ListOpenClusters(cctx, a.limit)
		if err != nil {
			return err
		}
		if len(cases) == 0 {
			fmt.Fprintln(out, "no open report clusters")
			return nil
		}
		fmt.Fprintln(out, "CASE_ID\tTARGET\tREPORTERS\tWEIGHTED\tDEVICES\tSUBNETS\tBURST_5M\tYOUNG\tLOCKED\tLAST_BURST")
		for _, c := range cases {
			burst := "-"
			if c.Cluster.LastBurstAt != nil && !c.Cluster.LastBurstAt.IsZero() {
				burst = c.Cluster.LastBurstAt.UTC().Format(time.RFC3339)
			}
			fmt.Fprintf(out, "%s\t%s:%s\t%d\t%.2f\t%d\t%d\t%d\t%d\t%v\t%s\n",
				c.ID, c.TargetType, c.TargetID, c.ReporterCount, c.Weighted,
				c.Cluster.UniqueDevices, c.Cluster.UniqueSubnets, c.Cluster.BurstCount5m,
				c.Cluster.YoungAccountCount, c.Cluster.LockedDown, burst)
		}
		return nil
	case "list":
		st := moderation.Status(strings.ToUpper(a.status))
		if st == "" {
			st = moderation.StatusOpen
		}
		if st != moderation.StatusOpen && st != moderation.StatusResolved {
			return usageErr("--status must be OPEN or RESOLVED")
		}
		rs, err := b.reports.List(cctx, st, a.limit)
		if err != nil {
			return err
		}
		fmt.Fprintf(out, "%d %s report(s), oldest first\n", len(rs), st)
		for _, r := range rs {
			fmt.Fprintf(out, "%s  %s  %-7s %-13s target=%s owner=%s\n", r.ID, r.CreatedAt.Format(time.RFC3339), r.TargetType, r.Reason, r.TargetID, r.TargetOwnerID)
		}
		return nil
	case "show":
		if !reportIDRe.MatchString(a.id) {
			return usageErr("--id must be a 32-character report id")
		}
		r, err := b.reports.Get(cctx, a.id)
		if err != nil {
			return err
		}
		printReport(out, r)
		return nil
	case "resolve":
		if !reportIDRe.MatchString(a.id) {
			return usageErr("--id must be a 32-character report id")
		}
		res := moderation.Resolution(strings.ToUpper(a.resolution))
		if res != moderation.ResolutionNoAction && res != moderation.ResolutionDismissed {
			return usageErr("--resolution must be NO_ACTION or DISMISSED (TAKEDOWN, SUSPENDED and PROFILE_CLEARED are set by takedown-post / suspend-user / clear-profile-fields --report)")
		}
		r, err := b.reports.Resolve(cctx, b.actor, a.id, res, a.note, now())
		if err != nil {
			return err
		}
		fmt.Fprintf(out, "report %s: %s (%s); evidence expires %s\n", r.ID, r.Status, r.Resolution, r.ExpireAt.Format(time.RFC3339))
		return nil
	case "backfill-cases":
		return backfillCases(ctx, b, out)
	case "hold", "release-hold":
		if !reportIDRe.MatchString(a.id) {
			return usageErr("--id must be a 32-character case id")
		}
		if strings.TrimSpace(a.note) == "" {
			return usageErr("--note is required: the request or the reason the hold no longer applies")
		}
		if b.cases == nil {
			return errors.New("reports " + sub + ": no case store configured")
		}
		c, err := b.cases.SetHold(ctx, b.actor, a.id, sub == "hold", strings.TrimSpace(a.note), now())
		if err != nil {
			return err
		}
		fmt.Fprintf(out, "case %s: hold=%t (%s)\n", c.ID, c.Hold, c.HoldReason)
		return nil
	}
	return fmt.Errorf("unknown reports subcommand %q (list, show, resolve, backfill-cases, hold, release-hold)", sub)
}

// banRule is the rule code of the BAN that suspend-user records.
const banRule = "ACCOUNT_SUSPENDED"

// banRecorder is moderation.FirestoreRepo's ban records.
type banRecorder interface {
	RecordBan(ctx context.Context, actor moderation.Actor, uid, rule string, now time.Time) (moderation.Enforcement, error)
	LiftBans(ctx context.Context, actor moderation.Actor, uid string, now time.Time) (int, error)
}

// caseStore is moderation.FirestoreRepo's case backfill and preservation hold.
type caseStore interface {
	BackfillCases(ctx context.Context, after string, limit int) (next string, folded int, err error)
	SetHold(ctx context.Context, actor moderation.Actor, id string, hold bool, note string, now time.Time) (moderation.Case, error)
}

// backfillCases pages through the OPEN reports, folding each one that has no case into its case. Each page has its
// own timeout; the run stops at the first error with the resume point printed (re-running from the start is also safe).
func backfillCases(ctx context.Context, b *backends, out io.Writer) error {
	if b.cases == nil {
		return errors.New("reports backfill-cases: no case store configured")
	}
	after, total := "", 0
	for {
		cctx, cancel := context.WithTimeout(ctx, callTimeout)
		next, folded, err := b.cases.BackfillCases(cctx, after, 100)
		cancel()
		total += folded
		if err != nil {
			return fmt.Errorf("backfill-cases stopped after %d folded (resume after report %s): %w", total, checkpointOrDash(after), err)
		}
		if next == "" {
			fmt.Fprintf(out, "backfill-cases: complete: folded=%d\n", total)
			return nil
		}
		after = next
	}
}

// encryptedVerdictLine is the one verdict line of an encrypted message's report, printed by `reports show` and by every
// command that acts on a report (checkReport), so an operator never acts on reporter-supplied text unawares.
func encryptedVerdictLine(e *moderation.Evidence) string {
	switch {
	case e.MessageUndecodable:
		return "evidence ENCRYPTED message: content could not be decoded; the sender's device sent malformed content (verified against the sender's commitment)"
	case e.MessageVerified:
		return "evidence ENCRYPTED message: verified against the sender's commitment"
	}
	return "evidence ENCRYPTED message: NOT verified (supplied by the reporter)"
}

// printReportVerdict is checkReport's line for a MESSAGE report: the verdict of an encrypted message, or that it is gone
// with the expired evidence (the verdict lived in the same child document). A plaintext message prints nothing.
func printReportVerdict(out io.Writer, r moderation.Report) {
	if r.TargetType != moderation.TargetMessage || r.Evidence == nil {
		return
	}
	switch {
	case r.Evidence.TextExpired:
		fmt.Fprintln(out, "evidence expired (verdict, if any, no longer available)") // plaintext or encrypted: the child said which
	case r.Evidence.MessageEncrypted:
		fmt.Fprintln(out, encryptedVerdictLine(r.Evidence))
	}
}

// printEncryptedMessageEvidence prints the evidence of an end-to-end encrypted message: the server never held its text,
// the reporter disclosed it. The verdict line comes first so an unverified text is never read without it.
func printEncryptedMessageEvidence(out io.Writer, e *moderation.Evidence) {
	fmt.Fprintln(out, encryptedVerdictLine(e))
	if e.MessageUndecodable {
		fmt.Fprintf(out, "evidence message from @%s sent %s (no text kept)\n", e.AuthorHandle, e.PostCreatedAt.Format(time.RFC3339))
	} else {
		fmt.Fprintf(out, "evidence message from @%s sent %s (PRIVATE text, disclosed by the reporter): %q\n",
			e.AuthorHandle, e.PostCreatedAt.Format(time.RFC3339), e.Text)
	}
	if e.SharedPostID != "" {
		fmt.Fprintf(out, "evidence shared post %s\n", e.SharedPostID)
	}
	for i, m := range e.MessageEdits {
		verdict, sent := "NOT verified (supplied by the reporter)", "at an unknown time"
		if m.Verified {
			verdict = "verified against the sender's commitment"
		}
		if m.Undecodable {
			verdict = "verified, but the content could not be decoded"
		}
		if !m.SentAt.IsZero() {
			sent = m.SentAt.Format(time.RFC3339)
		}
		fmt.Fprintf(out, "evidence edit %d sent %s, %s (PRIVATE text): %q\n", i+1, sent, verdict, m.Text)
	}
}

func setPostLockdown(ctx context.Context, b *backends, a modArgs, locked bool, out io.Writer, now func() time.Time) error {
	if !postIDRe.MatchString(a.post) {
		return usageErr("--post must be a 19-digit post id")
	}
	locker, ok := b.moderator.(interface {
		SetPostLockdown(context.Context, string, bool, string, time.Time) error
	})
	if !ok {
		return errors.New("opsctl: posts backend does not support lockdown")
	}
	var expiresAt time.Time
	if locked {
		expiresAt = now().UTC().Add(posts.DefaultLockdownDuration)
	}
	if a.dryRun {
		fmt.Fprintf(out, "dry-run: lockdown=%v post=%s expires=%s\n", locked, a.post, expiresAt.Format(time.RFC3339))
		return nil
	}
	cctx, cancel := context.WithTimeout(ctx, callTimeout)
	defer cancel()
	if err := locker.SetPostLockdown(cctx, a.post, locked, a.note, expiresAt); err != nil {
		return err
	}
	if locked {
		fmt.Fprintf(out, "post %s locked down until %s\n", a.post, expiresAt.Format(time.RFC3339))
	} else {
		fmt.Fprintf(out, "post %s lockdown lifted\n", a.post)
	}
	return nil
}

func printReport(out io.Writer, r moderation.Report) {
	fmt.Fprintf(out, "report   %s\nstatus   %s", r.ID, r.Status)
	if r.Resolution != "" {
		fmt.Fprintf(out, " (%s at %s)", r.Resolution, r.ResolvedAt.Format(time.RFC3339))
	}
	fmt.Fprintf(out, "\ncreated  %s\nreporter %s\ntarget   %s %s (owner %s)\nreason   %s\nnote     %q\n",
		r.CreatedAt.Format(time.RFC3339), orDash(r.ReporterID), r.TargetType, r.TargetID, r.TargetOwnerID, r.Reason, r.Note)
	switch {
	case r.Evidence != nil && r.TargetType == moderation.TargetAccount:
		// The profile as the reporter saw it. No website here while profile_extras was
		// globally off at report time; a reopened report refreshes all of it.
		e := r.Evidence
		fmt.Fprintf(out, "evidence profile @%s: display name %q, bio %q, location %q, website %q\nevidence avatar %q\n",
			e.AuthorHandle, e.DisplayName, e.Bio, e.Location, e.Website, e.AvatarURL)
	case r.TargetType == moderation.TargetAccount:
		fmt.Fprintln(out, "evidence none (an account report filed before profile evidence was kept; look at the live profile)")
	case r.TargetType == moderation.TargetList && r.Evidence != nil:
		// Plan: the list as the reporter saw it (public text once the list is public; no member ids). Hide it with
		// `opsctl lists hide LIST_ID --report R` (the target id above; it resolves this report as TAKEDOWN).
		fmt.Fprintf(out, "evidence list by @%s created %s: name %q, description %q\n",
			r.Evidence.AuthorHandle, r.Evidence.PostCreatedAt.Format(time.RFC3339), r.Evidence.ListName, r.Evidence.ListDescription)
	case r.TargetType == moderation.TargetList:
		fmt.Fprintln(out, "evidence none")
	case r.TargetType == moderation.TargetBeacon && r.Evidence != nil:
		// The beacon as the reporter saw it (organiser handle, title, details, venue, creation time; no participant ids).
		// Hide it with `opsctl beacon hide BEACON_ID --report R` (the target id above; it resolves this report as TAKEDOWN).
		e := r.Evidence
		fmt.Fprintf(out, "evidence beacon by @%s created %s: title %q, details %q, venue %q\n",
			e.AuthorHandle, e.PostCreatedAt.Format(time.RFC3339), e.BeaconTitle, e.BeaconDetails, e.BeaconVenue)
	case r.TargetType == moderation.TargetBeacon:
		fmt.Fprintln(out, "evidence none")
	case r.TargetType == moderation.TargetCommunity && r.Evidence != nil:
		// The community as the reporter saw it (public text; no member ids). The owner's handle is empty when the
		// community was ARCHIVED. Suspend it with `opsctl community suspend CID --report R` (the target id above; it resolves this report as TAKEDOWN).
		e := r.Evidence
		fmt.Fprintf(out, "evidence community owned by @%s created %s: name %q, description %q\n", e.AuthorHandle, e.PostCreatedAt.Format(time.RFC3339), e.CommunityName, e.CommunityDescription)
		for i, ru := range e.CommunityRules {
			fmt.Fprintf(out, "evidence rule %d: title %q, text %q\n", i+1, ru.Title, ru.Text)
		}
	case r.TargetType == moderation.TargetCommunity:
		fmt.Fprintln(out, "evidence none")
	case r.TargetType == moderation.TargetMessage && r.Evidence != nil:
		// One private message, copied at report time. owner above is the sender's uid; the handle is "" when
		// the sender was not ACTIVE then. takedown with `opsctl messages takedown <target>`.
		if r.Evidence.TextExpired {
			// The copied text lives in reports/{id}/evidence/message and its TTL deleted it (180 days after filing, or
			// resolved + 90 days); the report itself is kept.
			fmt.Fprintf(out, "evidence expired: the copied message text was deleted by its retention limit (message from @%s sent %s)\n",
				r.Evidence.AuthorHandle, r.Evidence.PostCreatedAt.Format(time.RFC3339))
			break
		}
		if r.Evidence.MessageEncrypted {
			printEncryptedMessageEvidence(out, r.Evidence)
			break
		}
		fmt.Fprintf(out, "evidence message from @%s sent %s (PRIVATE text, copied at report time): %q\n",
			r.Evidence.AuthorHandle, r.Evidence.PostCreatedAt.Format(time.RFC3339), r.Evidence.Text)
	case r.TargetType == moderation.TargetMessage:
		fmt.Fprintln(out, "evidence none")
	case r.Evidence != nil:
		fmt.Fprintf(out, "evidence post by @%s at %s: %q\n", r.Evidence.AuthorHandle, r.Evidence.PostCreatedAt.Format(time.RFC3339), r.Evidence.Text)
		if len(r.Evidence.PollChoices) > 0 {
			fmt.Fprintf(out, "evidence poll choices: %q\n", r.Evidence.PollChoices)
		}
		if r.Evidence.OriginalPostID != "" {
			fmt.Fprintf(out, "evidence is the ORIGINAL post %s (the reported post is a repost; owner above is the reposter)\n", r.Evidence.OriginalPostID)
		}
		if len(r.Evidence.MediaIDs) > 0 {
			fmt.Fprintf(out, "evidence media: %s\n", strings.Join(r.Evidence.MediaIDs, ", "))
		}
		if e := r.Evidence; e.ArticleID != "" {
			// The article behind the reported root post, as plain text copied at report time (revision 0: only the
			// post's frozen preview could be kept).
			fmt.Fprintf(out, "evidence article %s revision %d: title %q, body %q", e.ArticleID, e.ArticleRevision, e.ArticleTitle, e.ArticleBody)
			if e.ArticleBodyTruncated {
				fmt.Fprint(out, " (truncated)")
			}
			fmt.Fprintln(out)
		}
	}
	if r.ResolutionNote != "" {
		fmt.Fprintf(out, "resolution note %q\n", r.ResolutionNote)
	}
	if !r.ExpireAt.IsZero() {
		fmt.Fprintf(out, "expires  %s\n", r.ExpireAt.Format(time.RFC3339))
	}
}

func orDash(s string) string {
	if s == "" {
		return "- (reporter deleted)"
	}
	return s
}

// resolveReport closes report id with res (a no-op for an already resolved one) and prints the outcome.
func resolveReport(ctx context.Context, b *backends, id string, res moderation.Resolution, note string, out io.Writer, now func() time.Time) error {
	cctx, cancel := context.WithTimeout(ctx, callTimeout)
	defer cancel()
	r, err := b.reports.Resolve(cctx, b.actor, id, res, note, now())
	if errors.Is(err, moderation.ErrResolutionConflict) {
		// The action above applied; the report already carries another moderator's decision, which stands.
		fmt.Fprintf(out, "warning: report %s was already resolved as %s; it keeps that resolution (not %s)\n", r.ID, r.Resolution, res)
		return nil
	}
	if err != nil {
		return fmt.Errorf("resolve report %s: %w", id, err)
	}
	fmt.Fprintf(out, "report %s: %s (%s)\n", r.ID, r.Status, r.Resolution)
	return nil
}

// checkReport is the guard in front of takedown-post / suspend-user --report: the report must exist and be about
// this very post (wantType POST, id) or about this user (wantOwner: an account report, or a report of one of their
// posts), so a typo cannot close an unrelated report with a TAKEDOWN. An already RESOLVED report only warns: the
// action still applies and the second resolve is a no-op.
func checkReport(ctx context.Context, b *backends, id string, wantType moderation.TargetType, wantTarget, wantOwner string, out io.Writer) error {
	r, err := b.reports.Get(ctx, id)
	if err != nil {
		return fmt.Errorf("--report %s: %w", id, err)
	}
	switch {
	case wantOwner != "" && r.TargetOwnerID != wantOwner:
		return fmt.Errorf("--report %s is about another user's content; refusing (nothing written)", id)
	case wantOwner == "" && (r.TargetType != wantType || r.TargetID != wantTarget):
		return fmt.Errorf("--report %s is about %s %s, not %s %s; refusing (nothing written)", id, r.TargetType, r.TargetID, wantType, wantTarget)
	}
	if r.Status == moderation.StatusResolved {
		fmt.Fprintf(out, "warning: report %s is already RESOLVED (%s); the action still applies, the report stays as is\n", id, r.Resolution)
	}
	printReportVerdict(out, r)
	return nil
}

// takedownPost is takedown-post: the post is hidden from every read path within CACHE_TTL (60 s).
func takedownPost(ctx context.Context, b *backends, a modArgs, out io.Writer, now func() time.Time) error {
	if !postIDRe.MatchString(a.post) {
		return usageErr("--post must be a 19-digit post id")
	}
	if a.report != "" && !reportIDRe.MatchString(a.report) {
		return usageErr("--report must be a 32-character report id")
	}
	cctx, cancel := context.WithTimeout(ctx, callTimeout)
	defer cancel()
	if a.report != "" {
		if err := checkReport(cctx, b, a.report, moderation.TargetPost, a.post, "", out); err != nil {
			return err
		}
	}
	r, err := b.moderator.Takedown(cctx, a.post, now())
	if err != nil {
		return err
	}
	fmt.Fprintf(out, "post %s: %s -> %s (hidden from GetPost, profile and Home within 60 s)\n", a.post, stateName(r.Before), stateName(r.After))
	if r.RepostReleased {
		fmt.Fprintln(out, "note: a REPOST is removed, not hidden: its reposts record and counters are released, so restore-post cannot bring it back and the user can repost again")
	}
	if err := cleanupCopies(cctx, b, a.post, out); err != nil {
		return err
	}
	if b.answers != nil {
		n, err := b.answers.AnswerDeleted(cctx, a.post)
		if err != nil {
			return fmt.Errorf("take the post out of its Full Story: %w (re-run takedown-post to finish)", err)
		}
		if n > 0 {
			fmt.Fprintln(out, "full story: the post no longer stands under the post it answered; restore-post does not bring that back")
		}
	}
	if r.CommunityID != "" {
		// A community post also goes into that community's recentRemovals, so a cached community feed drops it. Also when the
		// takedown changed nothing (a re-run finishes a crashed one); a post already listed writes nothing. A missing community is only a note.
		var tot removalTotals
		if err := appendCommunityRemovals(cctx, b, map[string][]string{r.CommunityID: {a.post}}, now(), &tot); err != nil {
			return fmt.Errorf("%w (re-run takedown-post to finish)", err)
		}
		printRemovalTotals(out, tot)
	}
	if a.report != "" {
		if err := resolveReport(ctx, b, a.report, moderation.ResolutionTakedown, a.note, out, now); err != nil {
			return err
		}
	}
	return nil
}

// cleanupPageBudget bounds the pages one takedown processes of each kind (100 per page): a post with more copies
// than that is finished by running takedown-post again, which is idempotent.
const cleanupPageBudget = 50

// cleanupCopies makes a taken-down post's copies disappear too (follow-up): REPOST
// posts of it are removed (with their reposts docs, the reposters' postsCount and the post's repostCount, because
// the post still exists and the counter must stay exact) and the embeds of its quotes become a tombstone. Likes
// stay. restore-post does not bring the copies back.
func cleanupCopies(ctx context.Context, b *backends, postID string, out io.Writer) error {
	if b.cleanup == nil {
		return nil
	}
	reposts, quotes, moreReposts, moreQuotes, err := cleanupCopiesOf(ctx, b, postID)
	if err != nil {
		return err
	}
	if moreReposts {
		fmt.Fprintf(out, "note: more reposts remain; run takedown-post again to finish\n")
	}
	if moreQuotes {
		fmt.Fprintf(out, "note: more quotes remain; run takedown-post again to finish\n")
	}
	fmt.Fprintf(out, "copies: reposts removed=%d quote embeds tombstoned=%d\n", reposts, quotes)
	return nil
}

// cleanupCopiesOf is the paging core of cleanupCopies, with no output: it returns what it removed and whether the
// page budget ran out with reposts or quotes still remaining. b.cleanup must not be nil.
func cleanupCopiesOf(ctx context.Context, b *backends, postID string) (reposts, quotes int, moreReposts, moreQuotes bool, err error) {
	for page := 0; ; page++ {
		if page >= cleanupPageBudget {
			moreReposts = true
			break
		}
		n, more, err := b.cleanup.RemoveReposts(ctx, postID, true, posts.CleanupPage)
		if err != nil {
			return reposts, quotes, false, false, fmt.Errorf("remove reposts: %w", err)
		}
		reposts += n
		if !more {
			break
		}
	}
	for page := 0; ; page++ {
		if page >= cleanupPageBudget {
			moreQuotes = true
			break
		}
		n, more, err := b.cleanup.TombstoneQuotes(ctx, postID, posts.CleanupPage)
		if err != nil {
			return reposts, quotes, moreReposts, false, fmt.Errorf("tombstone quotes: %w", err)
		}
		quotes += n
		if !more {
			break
		}
	}
	return reposts, quotes, moreReposts, moreQuotes, nil
}

// copyCheckpoint resumes the suspend-user copy cleanup. Totals are across calls; a post whose copies did not all
// fit in one call's page budget is counted in Unfinished and finished by re-running suspend-user.
type copyCheckpoint struct {
	After      *posts.Position
	Posts      int
	Reposts    int
	Quotes     int
	Unfinished int
}

// suspendCopyCleanup removes the copies other accounts hold of a suspended author's posts (issue #151):
// REPOSTs of them are deleted with their counters and the embeds of quotes become a tombstone. Like
// takedown-post's cleanup it is permanent: unsuspend-user restores the author's own posts, not the copies.
func suspendCopyCleanup(ctx context.Context, b *backends, uid string, out io.Writer) error {
	if b.cleanup == nil || b.copied == nil {
		return nil
	}
	var last copyCheckpoint
	err := driveLoop(ctx, out, copyCheckpoint{},
		func(ctx context.Context, cp copyCheckpoint) (copyCheckpoint, bool, error) {
			ids, next, done, err := b.copied.ListCopied(ctx, uid, cp.After)
			if err != nil {
				return cp, false, err
			}
			// The page is committed to the checkpoint only when every post of it was handled, so a failed call
			// repeats the whole page (the removals are idempotent).
			out2 := cp
			out2.After = next
			for _, id := range ids {
				r, q, moreR, moreQ, err := cleanupCopiesOf(ctx, b, id)
				out2.Reposts += r
				out2.Quotes += q
				if err != nil {
					return cp, false, err
				}
				if moreR || moreQ {
					out2.Unfinished++
				}
			}
			out2.Posts += len(ids)
			last = out2
			return out2, done, nil
		},
		func(cp copyCheckpoint) string {
			return fmt.Sprintf("posts-with-copies=%d reposts=%d quotes=%d", cp.Posts, cp.Reposts, cp.Quotes)
		}, "copy cleanup")
	if err != nil {
		return err
	}
	if last.Unfinished > 0 {
		fmt.Fprintf(out, "note: %d post(s) have more copies than one run handles; re-run suspend-user to finish\n", last.Unfinished)
	}
	fmt.Fprintf(out, "copies: posts with copies=%d reposts removed=%d quote embeds tombstoned=%d\n", last.Posts, last.Reposts, last.Quotes)
	return nil
}

// restorePost is restore-post: it clears TAKEN_DOWN only.
func restorePost(ctx context.Context, b *backends, a modArgs, out io.Writer, now func() time.Time) error {
	if !postIDRe.MatchString(a.post) {
		return usageErr("--post must be a 19-digit post id")
	}
	if a.report != "" {
		return usageErr("--report is not supported by restore-post (a restore does not resolve a report)")
	}
	cctx, cancel := context.WithTimeout(ctx, callTimeout)
	defer cancel()
	r, err := b.moderator.Restore(cctx, a.post, now())
	if err != nil {
		return err
	}
	fmt.Fprintf(out, "post %s: %s -> %s\n", a.post, stateName(r.Before), stateName(r.After))
	if r.Before == posts.ModerationSuspendedAuthor {
		fmt.Fprintln(out, "note: hidden because the author is suspended; unsuspend-user restores it")
	}
	return nil
}

func stateName(m posts.Moderation) string {
	if m == posts.ModerationNone {
		return "VISIBLE"
	}
	return string(m)
}

// suspendUser is suspend-user. Order: status first, then every post (resumable), so a
// crash leaves a suspended user with some posts still visible and re-running finishes the job.
func suspendUser(ctx context.Context, b *backends, uid string, a modArgs, out io.Writer, now func() time.Time) error {
	if a.dryRun {
		cctx, cancel := context.WithTimeout(ctx, callTimeout)
		defer cancel()
		// The same guard as the real run (it writes nothing): the dry run shows the report's verdict before anyone acts.
		if a.report != "" {
			if err := checkReport(cctx, b, a.report, "", "", uid, out); err != nil {
				return err
			}
		}
		p, err := b.profile(cctx, uid)
		if err != nil {
			return fmt.Errorf("read profile: %w", err)
		}
		plan, err := b.postsPlanner.PlanPurge(cctx, uid)
		if err != nil {
			return err
		}
		fmt.Fprintf(out, "dry-run: status=%s posts=%d -> would set SUSPENDED and hide up to %d post(s), wait %s, then run the settle pass (nothing written)\n",
			statusName(p.Status), plan.Posts, plan.Posts, settleWait)
		fmt.Fprintf(out, "  then deletes the notification rows other users hold about the account, 500 a page\n")
		fmt.Fprintf(out, "  then removes other users' reposts and quote embeds of those posts (PERMANENT: unsuspend-user does not bring them back)\n")
		fmt.Fprintf(out, "  then, per page of hidden posts, one recentRemovals append per community that holds any of them, skipped when already listed\n")
		printResetWarning(out, "suspend-user", plan.Posts)
		return nil
	}
	if a.report != "" {
		cctx, cancel := context.WithTimeout(ctx, callTimeout)
		err := checkReport(cctx, b, a.report, "", "", uid, out)
		cancel()
		if err != nil {
			return err
		}
	}
	// Every page also appends its community posts to each community's recentRemovals (once per community per page).
	var removals removalTotals
	suspendedAt := now()
	cctx, cancel := context.WithTimeout(ctx, callTimeout)
	changed, err := b.accounts.SetAccountStatus(cctx, uid, identity.AccountStatusActive, identity.AccountStatusSuspended, suspendedAt)
	cancel()
	switch {
	case errors.Is(err, identity.ErrStatusConflict):
		return errors.New("the account is DELETING (or not ACTIVE/SUSPENDED): refusing to change it")
	case errors.Is(err, identity.ErrNotFound):
		return errors.New("no such user")
	case err != nil:
		return err
	}
	if changed {
		fmt.Fprintln(out, "status: ACTIVE -> SUSPENDED (callers see ACCOUNT_RESTRICTED within the 60 s cache TTL)")
	} else {
		fmt.Fprintln(out, "status: already SUSPENDED; continuing with the posts")
	}
	if b.bans != nil {
		cctx, cancel := context.WithTimeout(ctx, callTimeout)
		e, err := b.bans.RecordBan(cctx, b.actor, uid, banRule, suspendedAt)
		cancel()
		if err != nil {
			return fmt.Errorf("record the ban (re-run suspend-user to resume): %w", err)
		}
		fmt.Fprintf(out, "enforcement: BAN %s recorded (the account sees it and can appeal it)\n", e.ID)
	}
	if err := driveLoop(ctx, out, posts.ModerationCheckpoint{},
		func(ctx context.Context, cp posts.ModerationCheckpoint) (posts.ModerationCheckpoint, bool, error) {
			return hideAuthorPage(ctx, b, uid, cp, now, &removals)
		},
		func(cp posts.ModerationCheckpoint) string { return fmt.Sprintf("hidden=%d", cp.Changed) }, "hidden"); err != nil {
		return fmt.Errorf("%w (re-run suspend-user to resume)", err)
	}
	// Settle pass. Instances that cached the account as ACTIVE keep accepting its posts for up to CACHE_TTL, so a
	// post can be created after the pass above read its page. Wait the cache out, then hide whatever was created
	// since just before suspension began (Q-E with a createdAt lower bound: reads only that window).
	fmt.Fprintf(out, "waiting %s for instance caches to see the suspension, then one settle pass\n", settleWait)
	if err := b.wait(ctx, settleWait); err != nil {
		return fmt.Errorf("settle wait: %w (re-run suspend-user to finish)", err)
	}
	// suspendedAt (and so since) comes from this machine's clock: the skew allowance assumes it is NTP-synced.
	since := suspendedAt.Add(-suspendSkew)
	if err := driveLoop(ctx, out, posts.ModerationCheckpoint{Since: since},
		func(ctx context.Context, cp posts.ModerationCheckpoint) (posts.ModerationCheckpoint, bool, error) {
			return hideAuthorPage(ctx, b, uid, cp, now, &removals)
		},
		func(cp posts.ModerationCheckpoint) string { return fmt.Sprintf("hidden=%d", cp.Changed) }, "settle pass"); err != nil {
		return fmt.Errorf("%w (re-run suspend-user to resume)", err)
	}
	printRemovalTotals(out, removals)
	// N-4: after the settle wait no instance accepts new activity from the account, so the rows it left in other
	// users' notification lists (spam likes, follows) can be removed for good. Re-running is safe.
	if b.actorSweeper != nil {
		if err := driveLoop(ctx, out, notifications.Checkpoint{Step: 2},
			func(ctx context.Context, cp notifications.Checkpoint) (notifications.Checkpoint, bool, error) {
				return b.actorSweeper.SweepActorRows(ctx, uid, cp)
			},
			func(cp notifications.Checkpoint) string { return fmt.Sprintf("swept=%d", cp.Deleted) }, "notification sweep"); err != nil {
			return fmt.Errorf("%w (re-run suspend-user to resume)", err)
		}
	}
	// Issue #151: the copies other users hold of the hidden posts. After the settle pass, so a
	// post created while instance caches still saw the account as ACTIVE is covered too.
	if err := suspendCopyCleanup(ctx, b, uid, out); err != nil {
		return fmt.Errorf("%w (re-run suspend-user to resume)", err)
	}
	if a.report != "" {
		if err := resolveReport(ctx, b, a.report, moderation.ResolutionSuspended, a.note, out, now); err != nil {
			return err
		}
	}
	return nil
}

// printResetWarning prints the P >= 50 warning for a command that logs P removals at once (suspend-user,
// unsuspend-user). The removal log is scoped per feed (amendment 2026-10-18 (b)): only the feeds that
// show this account (its followers' Home, its profile) are affected, so the cost is those clients' cold opens.
func printResetWarning(out io.Writer, cmd string, p int64) {
	if p < int64(posts.RemovalMaxIDs) {
		return
	}
	fmt.Fprintf(out, "WARNING: %d posts >= %d: the removal log cannot list them in one response, so the followers of this account\n"+
		"  (and anyone viewing its profile) will have their since_token rejected once and cold-open that feed.\n"+
		"  Other users are not affected. A token issued before the burst, or up to %s after it,\n"+
		"  is rejected. Usually ~0 for a spam account; check the follower count and run %s off-peak.\n", p, posts.RemovalMaxIDs, posts.RemovalLag, cmd)
}

// unsuspendUser is unsuspend-user: ACTIVE again, then restore only the posts the suspension hid. With dryRun it
// prints the P >= 50 reset warning and writes nothing (reads: the post count, 1 per 1,000 posts, minimum 1; the
// count is of all the user's posts, an upper bound of the restores).
func unsuspendUser(ctx context.Context, b *backends, uid string, dryRun bool, out io.Writer, now func() time.Time) error {
	if dryRun {
		cctx, cancel := context.WithTimeout(ctx, callTimeout)
		defer cancel()
		p, err := b.profile(cctx, uid)
		if err != nil {
			return fmt.Errorf("read profile: %w", err)
		}
		plan, err := b.postsPlanner.PlanPurge(cctx, uid)
		if err != nil {
			return err
		}
		fmt.Fprintf(out, "dry-run: status=%s posts=%d -> would set ACTIVE and restore up to %d suspension-hidden post(s) (nothing written)\n",
			statusName(p.Status), plan.Posts, plan.Posts)
		printResetWarning(out, "unsuspend-user", plan.Posts)
		return nil
	}
	cctx, cancel := context.WithTimeout(ctx, callTimeout)
	changed, err := b.accounts.SetAccountStatus(cctx, uid, identity.AccountStatusSuspended, identity.AccountStatusActive, now())
	cancel()
	switch {
	case errors.Is(err, identity.ErrStatusConflict):
		return errors.New("the account is DELETING (or not ACTIVE/SUSPENDED): refusing to change it")
	case errors.Is(err, identity.ErrNotFound):
		return errors.New("no such user")
	case err != nil:
		return err
	}
	if changed {
		fmt.Fprintln(out, "status: SUSPENDED -> ACTIVE")
	} else {
		fmt.Fprintln(out, "status: already ACTIVE; continuing with the posts")
	}
	if b.bans != nil {
		cctx, cancel := context.WithTimeout(ctx, callTimeout)
		n, err := b.bans.LiftBans(cctx, b.actor, uid, now())
		cancel()
		if err != nil {
			return fmt.Errorf("lift the ban record (re-run unsuspend-user to resume): %w", err)
		}
		fmt.Fprintf(out, "enforcement: %d BAN record(s) lifted (a pending appeal is closed as overturned)\n", n)
	}
	if err := driveLoop(ctx, out, posts.ModerationCheckpoint{},
		func(ctx context.Context, cp posts.ModerationCheckpoint) (posts.ModerationCheckpoint, bool, error) {
			return b.moderator.RestoreAuthor(ctx, uid, cp, now())
		},
		func(cp posts.ModerationCheckpoint) string { return fmt.Sprintf("restored=%d", cp.Changed) }, "restored"); err != nil {
		return fmt.Errorf("%w (re-run unsuspend-user to resume)", err)
	}
	return nil
}

// wait sleeps d (b.sleep in tests), returning ctx.Err() when ctx ends first.
func (b *backends) wait(ctx context.Context, d time.Duration) error {
	if b.sleep != nil {
		return b.sleep(ctx, d)
	}
	t := time.NewTimer(d)
	defer t.Stop()
	select {
	case <-ctx.Done():
		return ctx.Err()
	case <-t.C:
		return nil
	}
}

func statusName(s identity.AccountStatus) string {
	switch s {
	case identity.AccountStatusActive:
		return "ACTIVE"
	case identity.AccountStatusSuspended:
		return "SUSPENDED"
	case identity.AccountStatusDeleting:
		return "DELETING"
	}
	return "UNKNOWN"
}

// hideAuthorPage is one HideAuthor call of suspend-user plus the community removal-log appends for the page it processed.
// An append failure fails the call, so driveLoop repeats the same page: the hide is idempotent and an append of a post already listed
// writes nothing.
func hideAuthorPage(ctx context.Context, b *backends, uid string, cp posts.ModerationCheckpoint, now func() time.Time, tot *removalTotals) (posts.ModerationCheckpoint, bool, error) {
	next, done, err := b.moderator.HideAuthor(ctx, uid, cp, now())
	if err != nil {
		return next, done, err
	}
	if err := appendCommunityRemovals(ctx, b, groupCommunityPosts(next.PageCommunityPosts), now(), tot); err != nil {
		return cp, false, err
	}
	return next, done, nil
}
