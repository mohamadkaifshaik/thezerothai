package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"io"
	"strings"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/moderation"
)

const challengesUsage = `  opsctl challenges list    --project P [--limit N (default 20, max 50)]   (read-only: challenges awaiting operator review; prints challenge/post ids, category, votes, never challenger/voter uids)
  opsctl challenges resolve --project P --id CHALLENGE_ID --resolution UPHELD|REJECTED [--note N]   (resolves a challenge, applies proposed content label if UPHELD, appends sanitized modLog entry)
`

type challengeOperator interface {
	ListOperatorChallenges(ctx context.Context, limit int) ([]moderation.Challenge, error)
	ResolveChallengeByOperator(ctx context.Context, challengeID string, upheld bool, note string, now time.Time) (moderation.Challenge, error)
}

var _ challengeOperator = (*moderation.FirestoreRepo)(nil)

type challengesArgs struct {
	sub        string
	project    string
	id         string
	resolution string
	note       string
	limit      int
}

func parseChallengesArgs(args []string, errOut io.Writer) (challengesArgs, error) {
	if len(args) == 0 {
		return challengesArgs{}, usageErr("challenges needs a sub-command: list or resolve")
	}
	a := challengesArgs{sub: args[0]}
	rest := args[1:]
	switch a.sub {
	case "list", "resolve":
	default:
		return a, usageErr("challenges needs a sub-command: list or resolve")
	}
	fs := flag.NewFlagSet("challenges "+a.sub, flag.ContinueOnError)
	fs.SetOutput(errOut)
	fs.StringVar(&a.project, "project", "", "GCP project id (required)")
	fs.StringVar(&a.id, "id", "", "resolve: challenge id (required)")
	fs.StringVar(&a.resolution, "resolution", "", "resolve: UPHELD or REJECTED (required)")
	fs.StringVar(&a.note, "note", "", "resolve: optional operator resolution note")
	fs.IntVar(&a.limit, "limit", 0, "list: at most N challenges (default 20, max 50)")
	if err := fs.Parse(rest); err != nil {
		return a, err
	}
	if fs.NArg() > 0 {
		return a, usageErr(fmt.Sprintf("unexpected argument %q", fs.Arg(0)))
	}
	if a.project == "" {
		return a, usageErr("--project is required (there is no default project)")
	}
	if a.sub == "resolve" {
		if strings.TrimSpace(a.id) == "" {
			return a, usageErr("challenges resolve requires --id")
		}
		res := strings.ToUpper(strings.TrimSpace(a.resolution))
		if res != "UPHELD" && res != "REJECTED" {
			return a, usageErr("challenges resolve requires --resolution UPHELD or REJECTED")
		}
		a.resolution = res
	}
	return a, nil
}

func challengesCommand(ctx context.Context, args []string, in io.Reader, out, errOut io.Writer, open opener, now func() time.Time) int {
	a, err := parseChallengesArgs(args, errOut)
	if err != nil {
		if !errors.Is(err, flag.ErrHelp) {
			fmt.Fprintf(errOut, "%v\n", err)
		}
		fmt.Fprintf(errOut, "usage:\n%s", challengesUsage)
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
	if err = runChallenges(ctx, b.challenges, a, out, now); err != nil {
		fmt.Fprintln(errOut, err)
		return 1
	}
	return 0
}

func runChallenges(ctx context.Context, op challengeOperator, a challengesArgs, out io.Writer, now func() time.Time) error {
	if op == nil {
		return errors.New("challenges: no challenge operator configured")
	}
	cctx, cancel := context.WithTimeout(ctx, callTimeout)
	defer cancel()
	switch a.sub {
	case "list":
		items, err := op.ListOperatorChallenges(cctx, a.limit)
		if err != nil {
			return err
		}
		for _, c := range items {
			fmt.Fprintf(out, "id=%s post=%s current_label=%s proposed_label=%s stage=%s status=%s uphold=%d reject=%d links=%d created=%s\n",
				c.ID, c.PostID, c.CurrentLabel, c.ProposedLabel, c.Stage, c.Status,
				c.UpholdVotes, c.RejectVotes, len(c.EvidenceLinks), c.CreatedAt.UTC().Format(time.RFC3339))
		}
		fmt.Fprintf(out, "operator_queue: %d challenge(s)\n", len(items))
		return nil
	case "resolve":
		upheld := a.resolution == "UPHELD"
		updated, err := op.ResolveChallengeByOperator(cctx, a.id, upheld, a.note, now())
		if err != nil {
			return err
		}
		fmt.Fprintf(out, "audit: challenges resolve project=%s at=%s id=%s post=%s status=%s stage=%s\n",
			a.project, now().UTC().Format(time.RFC3339), updated.ID, updated.PostID, updated.Status, updated.Stage)
		return nil
	default:
		return usageErr("challenges needs a sub-command: list or resolve")
	}
}
