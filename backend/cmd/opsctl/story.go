package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"io"
	"strings"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/moderation"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/internal/stories"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
)

const storyUsage = `  opsctl story queue      --project P [--limit N (default 50, max 200)]   (read-only: nodes waiting for an operator, flagged, frozen or reported; prints node and story ids, counts and the source's domain, never an author or voter)
  opsctl story counts     --project P   (read-only: aggregate counts only)
  opsctl story review     NODE_ID publish|reject|pending --project P   (reject also counts against every account that rated it helpful; re-running a reject finishes a fan-out that stopped)
  opsctl story scam       STORY_ID --link URL_OR_DOMAIN [--link ...] [--title T] --project P   (SCAM_WARNING; new posts carrying a link are linked at creation, existing ones by a backfill; --title only for a new story)
  opsctl story clear-scam STORY_ID --project P
  opsctl story misleading STORY_ID on|off --project P   (on: Explore leaves its posts out of non-follower sources)
  opsctl story title      STORY_ID [--title T] --project P   (approves the story's title, replacing it first with --title; until approved, posts show a neutral "Full Story" label)
  opsctl story unlink     POST_ID --project P   (takes one post out of its story; the story and its context stay)
  opsctl story mute-voter --user U on|off --project P   (shadow-mute: the account's votes are recorded but never counted; off also resets its count)
  Every story command needs --actor UID (or OPSCTL_ACTOR): a staff member whose role allows it (queue and counts: read
  reports; mute-voter: enforce on accounts; every other write: enforce on content). Every write appends an ENFORCEMENT
  entry to the moderation audit log (opsctl audit list --target STORY:ID, STORY_NODE:ID, POST:ID or ACCOUNT:UID).
`

// storyOperator is the Full Story operator lever (*stories.Operator).
type storyOperator interface {
	Queue(ctx context.Context, limit int) ([]stories.QueueItem, error)
	Counts(ctx context.Context) (stories.Counts, error)
	ReviewNode(ctx context.Context, nodeID string, r stories.Review) (int, error)
	MarkScam(ctx context.Context, storyID, title string, links []string) ([]string, error)
	BackfillScam(ctx context.Context, storyID string) (stories.BackfillResult, error)
	RejectScamSources(ctx context.Context, storyID string) (int, error)
	ClearScam(ctx context.Context, storyID string) error
	SetMisleading(ctx context.Context, storyID string, on bool) error
	SetTitle(ctx context.Context, storyID, title string) error
	Unlink(ctx context.Context, postID string) (string, error)
	MuteVoter(ctx context.Context, uid string, on bool) error
}

var _ storyOperator = (*stories.Operator)(nil)

// multiFlag is a repeatable string flag (--link).
type multiFlag []string

func (m *multiFlag) String() string     { return strings.Join(*m, ",") }
func (m *multiFlag) Set(v string) error { *m = append(*m, v); return nil }

// storyArgs is one parsed `opsctl story` call.
type storyArgs struct {
	sub, id, decision string
	project, title    string
	// actor is --actor (else OPSCTL_ACTOR): the staff member the command runs as.
	actor string
	user  string
	links []string
	limit int
}

// parseStoryArgs validates `opsctl story ...` before anything is opened or confirmed: the positional id (and on|off or
// the review decision) come first, then the flags.
func parseStoryArgs(args []string, errOut io.Writer) (storyArgs, error) {
	if len(args) == 0 {
		return storyArgs{}, usageErr("story needs a sub-command: queue, counts, review, scam, clear-scam, misleading, title, unlink or mute-voter")
	}
	a := storyArgs{sub: args[0]}
	rest := args[1:]
	positional := func(n int) []string {
		var out []string
		for len(out) < n && len(rest) > 0 && !strings.HasPrefix(rest[0], "-") {
			out, rest = append(out, rest[0]), rest[1:]
		}
		return out
	}
	var pos []string
	switch a.sub {
	case "queue", "counts":
	case "review", "misleading":
		pos = positional(2)
	case "scam", "clear-scam", "title", "unlink":
		pos = positional(1)
	case "mute-voter":
		pos = positional(1)
	default:
		return a, usageErr("story needs a sub-command: queue, counts, review, scam, clear-scam, misleading, title, unlink or mute-voter")
	}
	fs := flag.NewFlagSet("story "+a.sub, flag.ContinueOnError)
	fs.SetOutput(errOut)
	fs.StringVar(&a.project, "project", "", "GCP project id (required)")
	fs.StringVar(&a.actor, "actor", "", "the staff member running the command (default $"+actorEnv+")")
	fs.StringVar(&a.title, "title", "", "scam (new story only), title: the story's title")
	fs.StringVar(&a.user, "user", "", "mute-voter: the account's user id")
	fs.IntVar(&a.limit, "limit", 0, "queue: at most N nodes (default 50, max 200)")
	var links multiFlag
	fs.Var(&links, "link", "scam: a link or bare domain to flag (repeatable)")
	if err := fs.Parse(rest); err != nil {
		return a, err
	}
	if fs.NArg() > 0 {
		return a, usageErr(fmt.Sprintf("unexpected argument %q (the id comes right after the sub-command)", fs.Arg(0)))
	}
	a.links = links
	if a.project == "" {
		return a, usageErr("--project is required (there is no default project)")
	}
	only := func(allowed ...string) error {
		set := map[string]bool{}
		for _, f := range allowed {
			set[f] = true
		}
		var bad error
		fs.Visit(func(f *flag.Flag) {
			if f.Name != "project" && f.Name != "actor" && !set[f.Name] && bad == nil {
				bad = usageErr(fmt.Sprintf("story %s takes no --%s", a.sub, f.Name))
			}
		})
		return bad
	}
	idOK := func(what string) error {
		if len(pos) == 0 || !ids.ValidPostID(pos[0]) {
			return usageErr(fmt.Sprintf("story %s needs the %s id (19 digits) as its first argument", a.sub, what))
		}
		a.id = pos[0]
		return nil
	}
	onOff := func(i int) error {
		if len(pos) <= i || (pos[i] != "on" && pos[i] != "off") {
			return usageErr(fmt.Sprintf("story %s needs on or off", a.sub))
		}
		a.decision = pos[i]
		return nil
	}
	switch a.sub {
	case "queue":
		if a.limit < 0 || a.limit > 200 {
			return a, usageErr("--limit must be between 1 and 200")
		}
		return a, only("limit")
	case "counts":
		return a, only()
	case "review":
		if err := idOK("node"); err != nil {
			return a, err
		}
		if len(pos) < 2 {
			return a, usageErr("story review needs a decision: publish, reject or pending")
		}
		if _, err := stories.ParseReview(pos[1]); err != nil {
			return a, usageErr("story review needs a decision: publish, reject or pending")
		}
		a.decision = pos[1]
		return a, only()
	case "scam":
		if err := idOK("story"); err != nil {
			return a, err
		}
		if len(a.links) == 0 {
			return a, usageErr("story scam needs at least one --link")
		}
		return a, only("link", "title")
	case "clear-scam":
		if err := idOK("story"); err != nil {
			return a, err
		}
		return a, only()
	case "misleading":
		if err := idOK("story"); err != nil {
			return a, err
		}
		if err := onOff(1); err != nil {
			return a, err
		}
		return a, only()
	case "title":
		if err := idOK("story"); err != nil {
			return a, err
		}
		return a, only("title")
	case "unlink":
		if err := idOK("post"); err != nil {
			return a, err
		}
		return a, only()
	default: // mute-voter
		if err := onOff(0); err != nil {
			return a, err
		}
		if !identity.ValidUserID(a.user) {
			return a, usageErr("story mute-voter needs --user with a valid user id")
		}
		return a, only("user")
	}
}

// storyCommand is `opsctl story ...`: the operator levers of Full Story (no in-app moderator surface). It has its own
// flags (validated before anything is opened or confirmed: a usage error is exit 2) and the usual typed confirmation for
// a -prod project, read-only sub-commands included. Every write prints a fixed-shape audit line, the moderation trail
// (the documents record no actor), naming accounts only by the keyed uid_hash the API logs.
func storyCommand(ctx context.Context, args []string, in io.Reader, out, errOut io.Writer, open opener, now func() time.Time) int {
	a, err := parseStoryArgs(args, errOut)
	if err != nil {
		if !errors.Is(err, flag.ErrHelp) {
			fmt.Fprintf(errOut, "%v\n", err)
		}
		fmt.Fprintf(errOut, "usage:\n%s", storyUsage)
		return 2
	}
	actorUID := resolveActorFlag(a.actor)
	if actorUID == "" {
		fmt.Fprintf(errOut, "--actor is required for story %s (or set %s)\nusage:\n%s", a.sub, actorEnv, storyUsage)
		return 2
	}
	if isProd(a.project) && !confirmed(in, out, a.project) {
		fmt.Fprintln(errOut, "aborted: confirmation did not match")
		return 1
	}
	b, err := open(ctx, a.project)
	if err != nil {
		fmt.Fprintf(errOut, "open backends: %v\n", err)
		return 1
	}
	defer b.close()
	mc := storyModCommand(a.sub)
	// Server-side role check before anything is read or written; the actor is what every audit entry records.
	actor, err := authorizeActor(ctx, b, actorUID, mc.perm)
	if err != nil {
		fmt.Fprintf(errOut, "story %s: %v\n", a.sub, err)
		var ue *usageError
		if errors.As(err, &ue) {
			return 2
		}
		return 1
	}
	err = runStory(ctx, b.stories, a, out, now)
	if mc.write {
		// Success or failure, the attempt is recorded in the moderation audit log (the story documents record no actor).
		t, id := storyAuditTarget(a)
		ma := modArgs{resolution: a.decision, note: storyAuditNote(a)}
		if aerr := appendEnforcementAudit(ctx, b, actor, mc, t, id, ma, err, now()); aerr != nil && err == nil {
			err = aerr
		}
	}
	if err != nil {
		fmt.Fprintln(errOut, err)
		return 1
	}
	return 0
}

// The audit targets of the story commands (moderation.TargetPost and TargetAccount are shared with other commands).
const (
	auditTargetStory     moderation.TargetType = "STORY"
	auditTargetStoryNode moderation.TargetType = "STORY_NODE"
)

// storyModCommand is the permission a story sub-command needs and whether it writes (so it is audited).
func storyModCommand(sub string) modCommand {
	name := "story " + sub
	switch sub {
	case "queue", "counts":
		return modCommand{moderation.PermReadReports, false, name}
	case "mute-voter":
		return modCommand{moderation.PermEnforceAccount, true, name}
	}
	return modCommand{moderation.PermEnforceContent, true, name}
}

// storyAuditTarget is the target an ENFORCEMENT entry of a story write records.
func storyAuditTarget(a storyArgs) (moderation.TargetType, string) {
	switch a.sub {
	case "review":
		return auditTargetStoryNode, a.id
	case "unlink":
		return moderation.TargetPost, a.id
	case "mute-voter":
		return moderation.TargetAccount, a.user
	}
	return auditTargetStory, a.id
}

// storyAuditNote is the entry's note: what the command was asked to do, never a link or a title in full (links are
// counted; the flagged links themselves are on the story document).
func storyAuditNote(a storyArgs) string {
	switch a.sub {
	case "scam":
		return fmt.Sprintf("links=%d title_set=%t", len(a.links), strings.TrimSpace(a.title) != "")
	case "title":
		return fmt.Sprintf("title_replaced=%t", strings.TrimSpace(a.title) != "")
	}
	return ""
}

func runStory(ctx context.Context, op storyOperator, a storyArgs, out io.Writer, now func() time.Time) error {
	if op == nil {
		return errors.New("story: no Full Story operator configured")
	}
	cctx, cancel := context.WithTimeout(ctx, callTimeout)
	defer cancel()
	audit := func(detail string) {
		fmt.Fprintf(out, "audit: story %s project=%s at=%s %s\n", a.sub, a.project, now().UTC().Format(time.RFC3339), detail)
	}
	switch a.sub {
	case "queue":
		items, err := op.Queue(cctx, a.limit)
		if err != nil {
			return err
		}
		for _, q := range items {
			fmt.Fprintf(out, "node=%s story=%s why=%s status=%s phase=%s helpful=%d unhelpful=%d no_context=%d reports=%d source=%s updated=%s\n",
				q.NodeID, q.StoryID, q.Why(), q.Status, q.Phase, q.Helpful, q.Unhelpful, q.NoContext, q.Reports, q.SourceDomain,
				q.UpdatedAt.UTC().Format(time.RFC3339))
		}
		fmt.Fprintf(out, "queue: %d node(s)\n", len(items))
		return nil
	case "counts":
		c, err := op.Counts(cctx)
		if err != nil {
			return err
		}
		_, err = fmt.Fprintf(out, "stories=%d\nstories_scam=%d\nstories_disputed=%d\nstories_misleading=%d\nnodes=%d\nnodes_pending=%d\nnodes_published=%d\nnodes_flagged=%d\nnodes_rejected=%d\nnodes_frozen=%d\nnodes_reported=%d\nvoters_muted=%d\n",
			c.Stories, c.Scam, c.Disputed, c.Misleading, c.Nodes, c.Pending, c.Published, c.Flagged, c.Rejected, c.Frozen, c.Reported, c.MutedVoters)
		return err
	case "review":
		r, _ := stories.ParseReview(a.decision)
		muted, err := op.ReviewNode(cctx, a.id, r)
		if errors.Is(err, stories.ErrNodeNotFound) {
			return errors.New("no such context node (nothing written)")
		}
		if err != nil {
			return err
		}
		fmt.Fprintf(out, "reviewed: node=%s decision=%s accounts_muted=%d\n", a.id, a.decision, muted)
		audit(fmt.Sprintf("node=%s decision=%s accounts_muted=%d", a.id, a.decision, muted))
		return nil
	case "scam":
		bad, err := op.MarkScam(cctx, a.id, a.title, a.links)
		if err != nil {
			return err
		}
		if len(bad) > 0 {
			return fmt.Errorf("not links or domains (nothing written): %s", strings.Join(bad, ", "))
		}
		fmt.Fprintf(out, "scam warning: story=%s links=%d\nnew posts carrying one of the links are linked to it at creation\n", a.id, len(a.links))
		audit(fmt.Sprintf("story=%s links=%d", a.id, len(a.links)))
		// Existing posts that already carry a flagged link are linked too: a post in another (non-scam) story is moved
		// into the warning, and the reposts and quotes of every linked post carry it on their embed.
		r, err := op.BackfillScam(cctx, a.id)
		if err != nil {
			return fmt.Errorf("scam warning set, but linking existing posts stopped (re-run to continue): %w", err)
		}
		fmt.Fprintf(out, "existing posts linked: %d, moved from another story: %d, reposts and quotes marked: %d (skipped %d: reposts or already in another scam warning)\n",
			r.Linked, r.Relinked, r.Copies, r.Skipped)
		audit(fmt.Sprintf("story=%s backfill_linked=%d backfill_relinked=%d backfill_copies=%d backfill_skipped=%d", a.id, r.Linked, r.Relinked, r.Copies, r.Skipped))
		// Notes anywhere that cite a flagged link as their source leave the timeline (a scam link is never evidence).
		rejected, err := op.RejectScamSources(cctx, a.id)
		if err != nil {
			return fmt.Errorf("scam warning set, but rejecting notes that cite its links stopped (re-run to continue): %w", err)
		}
		fmt.Fprintf(out, "notes citing a flagged link rejected: %d\n", rejected)
		audit(fmt.Sprintf("story=%s scam_source_notes_rejected=%d", a.id, rejected))
		return nil
	case "clear-scam":
		if err := op.ClearScam(cctx, a.id); err != nil {
			return notFoundStory(err)
		}
		fmt.Fprintf(out, "scam warning cleared: story=%s (posts already linked keep the story)\n", a.id)
		audit("story=" + a.id)
		return nil
	case "misleading":
		if err := op.SetMisleading(cctx, a.id, a.decision == "on"); err != nil {
			return notFoundStory(err)
		}
		fmt.Fprintf(out, "misleading %s: story=%s\n", a.decision, a.id)
		audit(fmt.Sprintf("story=%s misleading=%s", a.id, a.decision))
		return nil
	case "title":
		if err := op.SetTitle(cctx, a.id, a.title); err != nil {
			return notFoundStory(err)
		}
		if strings.TrimSpace(a.title) == "" {
			fmt.Fprintf(out, "title approved: story=%s\n", a.id)
		} else {
			fmt.Fprintf(out, "title replaced and approved: story=%s\n", a.id)
		}
		audit("story=" + a.id)
		return nil
	case "unlink":
		was, err := op.Unlink(cctx, a.id)
		if errors.Is(err, posts.ErrNotFound) {
			return errors.New("no such post (nothing written)")
		}
		if err != nil {
			return err
		}
		if was == "" {
			fmt.Fprintf(out, "post=%s is in no story; nothing written\n", a.id)
		} else {
			fmt.Fprintf(out, "unlinked: post=%s from story=%s (the posts cache keeps the old link until it turns over)\n", a.id, was)
		}
		story := was
		if story == "" {
			story = "-"
		}
		audit(fmt.Sprintf("post=%s story=%s wrote=%t", a.id, story, was != ""))
		return nil
	default: // mute-voter
		if err := op.MuteVoter(cctx, a.user, a.decision == "on"); err != nil {
			return err
		}
		hash := uidHashForAudit(a.user)
		fmt.Fprintf(out, "voter mute %s: uid_hash=%s\n", a.decision, hash)
		audit(fmt.Sprintf("uid_hash=%s muted=%s", hash, a.decision))
		return nil
	}
}

func notFoundStory(err error) error {
	if errors.Is(err, stories.ErrStoryNotFound) {
		return errors.New("no such story (nothing written)")
	}
	return err
}
