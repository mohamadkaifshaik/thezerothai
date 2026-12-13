package main

import (
	"context"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"log/slog"
	"os"
	"regexp"
	"slices"
	"strings"
	"time"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
)

const identityAuthBaselineUsage = `  opsctl identity auth-baseline backfill --project P [--dry-run] [--checkpoint FILE] [--limit N]
                          (scans users by document id, batches up to 100 UIDs per Firebase Admin GetUsers call, and
                          writes a v2 authBaseline ONLY where absent or v1; idempotent and resumable via --checkpoint;
                          never prints raw UIDs or hashes to stdout/stderr; prod requires typed confirmation)
  opsctl identity auth-baseline rebaseline --project P --user U
                          (sets users/{uid}.authBaseline to a fresh v2 snapshot from Firebase Admin GetUser after
                          support verifies the user; audited at NOTICE with keyed uid_hash; prod requires typed
                          confirmation)
`

const (
	authBaselineCheckpointVersion = 1
	authBaselineCheckpointCmd     = "identity auth-baseline backfill"
)

// authBaselineCheckpointFile is the 0600 JSON file written when --checkpoint is given. After is a raw uid; it lives
// only on disk and is never printed to stdout or stderr.
type authBaselineCheckpointFile struct {
	Version int    `json:"version"`
	Command string `json:"command"`
	Project string `json:"project"`
	After   string `json:"after"`
	State   string `json:"state"`
	SavedAt string `json:"saved_at"`
}

func identityAuthBaselineCommand(ctx context.Context, args []string, in io.Reader, out, errOut io.Writer, open opener, now func() time.Time) int {
	if len(args) < 1 {
		fmt.Fprintf(errOut, "usage:\n%s", identityAuthBaselineUsage)
		return 2
	}
	switch args[0] {
	case "backfill":
		return identityAuthBaselineBackfillCommand(ctx, args[1:], in, out, errOut, open, now)
	case "rebaseline":
		return identityAuthBaselineRebaselineCommand(ctx, args[1:], in, out, errOut, open, now)
	default:
		fmt.Fprintf(errOut, "usage:\n%s", identityAuthBaselineUsage)
		return 2
	}
}

func loadAuthBaselineCheckpoint(path, project string) (string, error) {
	if path == "" {
		return "", nil
	}
	if _, err := os.Stat(path); errors.Is(err, os.ErrNotExist) {
		return "", nil
	} else if err != nil {
		return "", fmt.Errorf("checkpoint %s: %w", path, err)
	}
	data, err := os.ReadFile(path) //nolint:gosec // G304: operator-chosen checkpoint file
	if err != nil {
		return "", fmt.Errorf("read checkpoint: %w", err)
	}
	var cp authBaselineCheckpointFile
	if err := json.Unmarshal(data, &cp); err != nil {
		return "", fmt.Errorf("decode checkpoint %s: %w", path, err)
	}
	if cp.Version != authBaselineCheckpointVersion || cp.Command != authBaselineCheckpointCmd {
		return "", fmt.Errorf("checkpoint %s is not an %s v%d file", path, authBaselineCheckpointCmd, authBaselineCheckpointVersion)
	}
	if cp.Project != project {
		return "", fmt.Errorf("checkpoint %s is for project %q, not %q", path, cp.Project, project)
	}
	if cp.After != "" && !identity.ValidUserID(cp.After) {
		return "", fmt.Errorf("checkpoint %s has an invalid resume user id", path)
	}
	return cp.After, nil
}

func identityAuthBaselineBackfillCommand(ctx context.Context, args []string, in io.Reader, out, errOut io.Writer, open opener, now func() time.Time) int {
	fs := flag.NewFlagSet("identity auth-baseline backfill", flag.ContinueOnError)
	fs.SetOutput(errOut)
	project := fs.String("project", "", "GCP project id (required)")
	dryRun := fs.Bool("dry-run", false, "read and classify without writing Firestore or checkpoint")
	checkpoint := fs.String("checkpoint", "", "checkpoint file for resuming (0600, optional)")
	limit := fs.Int("limit", 0, "maximum users to scan in this run (0 = unlimited)")
	if err := fs.Parse(args); err != nil {
		return 2
	}
	switch {
	case fs.NArg() > 0:
		fmt.Fprintf(errOut, "unexpected argument %q\n%s", fs.Arg(0), identityAuthBaselineUsage)
		return 2
	case *project == "":
		fmt.Fprintf(errOut, "--project is required (there is no default project)\n%s", identityAuthBaselineUsage)
		return 2
	case *limit < 0:
		fmt.Fprintf(errOut, "--limit must be >= 0\n%s", identityAuthBaselineUsage)
		return 2
	}
	after, err := loadAuthBaselineCheckpoint(*checkpoint, *project)
	if err != nil {
		fmt.Fprintf(errOut, "%v\n", err)
		return 2
	}
	if isProd(*project) && !confirmed(in, out, *project) {
		fmt.Fprintln(errOut, "aborted: confirmation did not match")
		return 1
	}
	b, err := open(ctx, *project)
	if err != nil {
		fmt.Fprintf(errOut, "open backends: %v\n", baselinePageErr("backfill", err))
		return 1
	}
	defer b.close()
	if err := runAuthBaselineBackfill(ctx, b, *project, *dryRun, *checkpoint, after, *limit, out, now); err != nil {
		fmt.Fprintln(errOut, err)
		return 1
	}
	return 0
}

// safeBaselineMsg matches only fixed lower-case identity error phrases (never a path, uid, email, or hash).
var safeBaselineMsg = regexp.MustCompile(`^identity: [a-z][a-z 0-9-]*$`)

// baselinePageErr strips any potentially-sensitive details from an auth-baseline error, printing only a fixed phrase
// and gRPC code.
func baselinePageErr(label string, err error) error {
	code := status.Code(err)
	if code == codes.Unknown {
		switch {
		case errors.Is(err, context.Canceled):
			code = codes.Canceled
		case errors.Is(err, context.DeadlineExceeded):
			code = codes.DeadlineExceeded
		}
	}
	if s, ok := status.FromError(err); ok && safeBaselineMsg.MatchString(s.Message()) {
		return fmt.Errorf("%s (%s)", s.Message(), code)
	}
	return fmt.Errorf("%s call failed (%s)", label, code)
}

func authBaselineCountsStr(c identity.AuthBaselineBackfillCounts, dryRun bool) string {
	absentLabel, v1Label := "backfilled_absent", "upgraded_v1"
	if dryRun {
		absentLabel, v1Label = "would_backfill_absent", "would_upgrade_v1"
	}
	return fmt.Sprintf("scanned=%d already_v2=%d %s=%d %s=%d auth_not_found=%d skipped_race=%d gone=%d",
		c.Scanned, c.AlreadyV2, absentLabel, c.BackfilledAbsent, v1Label, c.UpgradedV1,
		c.AuthNotFound, c.SkippedRace, c.Gone)
}

const (
	// authBaselineDefaultMaxWrites caps writes per non-dry-run backfill when --limit is not set.
	authBaselineDefaultMaxWrites = 5000
	// authBaselinePagePace pauses between write pages so large backfills stay well under Firestore/Auth quotas.
	authBaselinePagePace = 100 * time.Millisecond
)

func runAuthBaselineBackfill(ctx context.Context, b *backends, project string, dryRun bool, checkpoint, after string, limit int, out io.Writer, now func() time.Time) error {
	if b.authBaselineStore == nil || b.authBaselineClient == nil {
		return errors.New("identity auth-baseline backfill: store or auth client not configured")
	}
	save := func(state string) error {
		if dryRun || checkpoint == "" {
			return nil
		}
		return writeCheckpointFile(checkpoint, authBaselineCheckpointFile{
			Version: authBaselineCheckpointVersion,
			Command: authBaselineCheckpointCmd,
			Project: project,
			After:   after,
			State:   state,
			SavedAt: now().UTC().Format(time.RFC3339),
		})
	}

	// Discard slog output from the confined auth wrapper so no uid_hash ever reaches stdout/stderr during backfill.
	discardLog := slog.New(slog.NewJSONHandler(io.Discard, nil))
	var total identity.AuthBaselineBackfillCounts
	reachedLimit := false
	finished := false

	for page := 1; page <= maxPurgeCalls; page++ {
		if err := ctx.Err(); err != nil {
			_ = save("interrupted")
			return fmt.Errorf("interrupted at page=%d: %w", page, baselinePageErr("backfill", err))
		}
		pageLimit := identity.AuthBaselineBackfillPage
		if limit > 0 {
			rem := limit - total.Scanned
			if rem <= 0 {
				reachedLimit = true
				finished = true
				break
			}
			if rem < pageLimit {
				pageLimit = rem
			}
		}
		res, err := identity.BackfillAuthBaselinesPage(ctx, b.authBaselineStore, b.authBaselineClient, after, identity.AuthBaselineBackfillOptions{
			DryRun:      dryRun,
			Limit:       pageLimit,
			CallTimeout: callTimeout,
			Log:         discardLog,
		})
		total = total.Add(res.Counts)
		fmt.Fprintf(out, "audit: NOTICE identity auth-baseline backfill project=%s page=%d dry_run=%t %s\n",
			project, page, dryRun, authBaselineCountsStr(res.Counts, dryRun))
		if err != nil {
			if serr := save("failed"); serr != nil {
				return fmt.Errorf("page=%d failed and checkpoint not saved: %w", page, baselinePageErr("backfill", err))
			}
			return fmt.Errorf("page=%d failed: %w", page, baselinePageErr("backfill", err))
		}
		if res.Last != "" {
			after = res.Last
		}
		if limit > 0 && total.Scanned >= limit {
			reachedLimit = true
			finished = true
			if err := save("limit"); err != nil {
				return errors.New("checkpoint not saved")
			}
			break
		}
		if !dryRun && limit == 0 && (total.BackfilledAbsent+total.UpgradedV1) >= authBaselineDefaultMaxWrites {
			reachedLimit = true
			finished = true
			if err := save("limit"); err != nil {
				return errors.New("checkpoint not saved")
			}
			break
		}
		if !res.More {
			finished = true
			break
		}
		if err := save("running"); err != nil {
			return errors.New("checkpoint not saved")
		}
		if !dryRun && (res.Counts.BackfilledAbsent+res.Counts.UpgradedV1) > 0 {
			if b.sleep != nil {
				if err := b.sleep(ctx, authBaselinePagePace); err != nil {
					_ = save("interrupted")
					return fmt.Errorf("interrupted at page=%d: %w", page, baselinePageErr("backfill", err))
				}
			} else {
				select {
				case <-ctx.Done():
					_ = save("interrupted")
					return fmt.Errorf("interrupted at page=%d: %w", page, baselinePageErr("backfill", ctx.Err()))
				case <-time.After(authBaselinePagePace):
				}
			}
		}
	}

	if !finished {
		_ = save("failed")
		return errors.New("auth-baseline backfill: did not finish within the call limit")
	}
	if !reachedLimit {
		if err := save("complete"); err != nil {
			return errors.New("checkpoint not saved")
		}
	}
	fmt.Fprintf(out, "audit: NOTICE identity auth-baseline backfill project=%s at=%s dry_run=%t reached_limit=%t %s\n",
		project, now().UTC().Format(time.RFC3339), dryRun, reachedLimit, authBaselineCountsStr(total, dryRun))
	return nil
}

func identityAuthBaselineRebaselineCommand(ctx context.Context, args []string, in io.Reader, out, errOut io.Writer, open opener, now func() time.Time) int {
	fs := flag.NewFlagSet("identity auth-baseline rebaseline", flag.ContinueOnError)
	fs.SetOutput(errOut)
	project := fs.String("project", "", "GCP project id (required)")
	user := fs.String("user", "", "the account's user id (required)")
	if err := fs.Parse(args); err != nil {
		return 2
	}
	switch {
	case fs.NArg() > 0:
		fmt.Fprintf(errOut, "unexpected argument %q\n%s", fs.Arg(0), identityAuthBaselineUsage)
		return 2
	case *project == "":
		fmt.Fprintf(errOut, "--project is required (there is no default project)\n%s", identityAuthBaselineUsage)
		return 2
	case !identity.ValidUserID(*user):
		fmt.Fprintf(errOut, "--user must be a valid user id\n%s", identityAuthBaselineUsage)
		return 2
	}
	if isProd(*project) && !confirmed(in, out, *project) {
		fmt.Fprintln(errOut, "aborted: confirmation did not match")
		return 1
	}
	b, err := open(ctx, *project)
	if err != nil {
		fmt.Fprintf(errOut, "open backends: %v\n", baselinePageErr("rebaseline", err))
		return 1
	}
	defer b.close()
	if err := runAuthBaselineRebaseline(ctx, b, *project, *user, out, now); err != nil {
		fmt.Fprintln(errOut, err)
		return 1
	}
	return 0
}

func baselineProviderSummary(b identity.AuthBaseline) string {
	var provs []string
	for p, hashes := range b.Subjects {
		if len(hashes) > 0 {
			provs = append(provs, p)
		}
	}
	if b.Password {
		provs = append(provs, authn.SignInProviderPassword)
	}
	slices.Sort(provs)
	if len(provs) == 0 {
		return "none"
	}
	return strings.Join(provs, ",")
}

func runAuthBaselineRebaseline(ctx context.Context, b *backends, project, uid string, out io.Writer, now func() time.Time) error {
	if b.authBaselineStore == nil || b.authBaselineClient == nil {
		return errors.New("identity auth-baseline rebaseline: store or auth client not configured")
	}
	cctx, cancel := context.WithTimeout(ctx, callTimeout)
	defer cancel()
	discardLog := slog.New(slog.NewJSONHandler(io.Discard, nil))
	bl, err := identity.RebaselineUser(cctx, b.authBaselineStore, b.authBaselineClient, uid, now(), discardLog)
	switch {
	case errors.Is(err, identity.ErrNotFound):
		return errors.New("no such user (nothing written)")
	case errors.Is(err, identity.ErrAuthUserNotFound):
		return errors.New("no such auth user (nothing written)")
	case err != nil:
		return baselinePageErr("rebaseline", err)
	}
	hash := uidHashForAudit(uid)
	providers := baselineProviderSummary(bl)
	fmt.Fprintf(out, "rebaselined: uid_hash=%s v=%d providers=%s\n", hash, bl.Version(), providers)
	fmt.Fprintf(out, "audit: NOTICE identity auth-baseline rebaseline project=%s at=%s uid_hash=%s v=%d providers=%s\n",
		project, now().UTC().Format(time.RFC3339), hash, bl.Version(), providers)
	return nil
}
