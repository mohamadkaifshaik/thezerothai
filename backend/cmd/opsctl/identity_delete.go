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
)

const identityDeleteUsage = `  opsctl identity delete-account --project P (--uid U | --handle H) --reason "TEXT" [--yes]
                          (starts the same full deletion as Settings > Delete account, for a person who asked by email
                          because they cannot open the app. CANNOT BE UNDONE. First check that the request came from the
                          account's own sign-in address: docs/runbooks/account-deletion-requests.md. --handle takes the
                          handle with or without @, any case. Without --yes it prints the account and writes nothing. It
                          only marks the account as being deleted; the hourly job erases it, starting 1 to 2 hours later.
                          Repeating it writes nothing. The audit line goes to stdout only: paste it into the request record)
`

// deletionStarter is identity.FirestoreRepo's BeginDeletion (the identity module owns users/{uid}; opsctl never writes the
// document itself).
type deletionStarter interface {
	BeginDeletion(ctx context.Context, uid string, now time.Time) (identity.DeletionStart, error)
}

// identityDeleteCommand is `opsctl identity delete-account --project P (--uid U | --handle H) --reason R [--yes]`: the way
// to honour a deletion request that arrives by email. It runs the same one-way transaction as the DeleteAccount call
// (status DELETING plus the job state) and publishes nothing: identity's hourly backstop re-sends the job of every DELETING
// account without progress for an hour, so the normal deletion job does all the erasing and no step is repeated here.
// Flags are checked before anything is opened (exit 2). Without --yes it prints the account and stops (exit 0). With --yes a
// -prod project also asks for the typed confirmation. The audit line names the account only by the keyed uid_hash.
func identityDeleteCommand(ctx context.Context, args []string, in io.Reader, out, errOut io.Writer, open opener, now func() time.Time) int {
	fs := flag.NewFlagSet("identity delete-account", flag.ContinueOnError)
	fs.SetOutput(errOut)
	project := fs.String("project", "", "GCP project id (required)")
	uidFlag := fs.String("uid", "", "the account's user id (this or --handle)")
	handleFlag := fs.String("handle", "", "the account's handle, with or without @, any case (this or --uid)")
	reason := fs.String("reason", "", "why (required): where the request is recorded, for the audit line; no email address")
	yes := fs.Bool("yes", false, "start the deletion (without it the command only prints the account)")
	if err := fs.Parse(args); err != nil {
		return 2
	}
	handleLower := strings.ToLower(strings.TrimPrefix(strings.TrimSpace(*handleFlag), "@"))
	problem := ""
	switch {
	case fs.NArg() > 0:
		problem = fmt.Sprintf("unexpected argument %q", fs.Arg(0))
	case *project == "":
		problem = "--project is required (there is no default project)"
	case (*uidFlag == "") == (*handleFlag == ""):
		problem = "exactly one of --uid or --handle is required"
	case *uidFlag != "" && !identity.ValidUserID(*uidFlag):
		problem = "--uid must be a valid user id"
	case *handleFlag != "" && (handleLower == "" || strings.ContainsAny(handleLower, "/ \t\r\n")):
		problem = "--handle must be a handle"
	case strings.TrimSpace(*reason) == "":
		problem = "--reason is required (where the request is recorded)"
	}
	if problem != "" {
		fmt.Fprintf(errOut, "%s\n%s", problem, identityDeleteUsage)
		return 2
	}
	b, err := open(ctx, *project)
	if err != nil {
		fmt.Fprintf(errOut, "open backends: %v\n", err)
		return 1
	}
	defer b.close()
	if b.deletions == nil || b.profile == nil || (*handleFlag != "" && b.handles == nil) {
		fmt.Fprintln(errOut, "identity delete-account: no identity store configured")
		return 1
	}

	p, err := deletionAccount(ctx, b, *uidFlag, handleLower)
	if err != nil {
		fmt.Fprintln(errOut, err)
		return 1
	}
	fmt.Fprintf(out, "account: @%s (%s), status %s\n", p.Handle, p.DisplayName, statusName(p.Status))
	if !*yes {
		fmt.Fprintln(out, "would delete this account and everything in it; this cannot be undone\nnothing written: re-run with --yes to start the deletion")
		return 0
	}
	if isProd(*project) && !confirmed(in, out, *project) {
		fmt.Fprintln(errOut, "aborted: confirmation did not match")
		return 1
	}

	// A new deadline: the typed confirmation above may take longer than one call is allowed.
	cctx, cancel := context.WithTimeout(ctx, callTimeout)
	defer cancel()
	start, err := b.deletions.BeginDeletion(cctx, p.UserID, now().UTC().Truncate(time.Microsecond))
	switch {
	case errors.Is(err, identity.ErrNotFound):
		fmt.Fprintln(errOut, "no such account (nothing written)")
		return 1
	case err != nil:
		fmt.Fprintln(errOut, err)
		return 1
	}
	hash := uidHashForAudit(p.UserID)
	requested := start.Profile.DeletionRequestedAt.UTC().Format(time.RFC3339)
	if start.Replay {
		fmt.Fprintf(out, "already being deleted since %s; nothing written\n", requested)
	} else {
		fmt.Fprintf(out, "deletion started: uid_hash=%s\nthe account stops working within a minute; the hourly job erases it, starting 1 to 2 hours from now\n", hash)
	}
	fmt.Fprintf(out, "audit: NOTICE identity delete-account project=%s at=%s uid_hash=%s requested_at=%s wrote=%t reason=%q\n",
		*project, now().UTC().Format(time.RFC3339), hash, requested, !start.Replay, strings.TrimSpace(*reason))
	return 0
}

// deletionAccount reads the account named by uid, or by handleLower when uid is empty. Its errors are ready to print.
func deletionAccount(ctx context.Context, b *backends, uid, handleLower string) (identity.Profile, error) {
	cctx, cancel := context.WithTimeout(ctx, callTimeout)
	defer cancel()
	if uid == "" {
		resolved, err := b.handles.ResolveHandle(cctx, handleLower)
		switch {
		case errors.Is(err, identity.ErrNotFound):
			return identity.Profile{}, fmt.Errorf("no such account: no handle @%s (nothing written)", handleLower)
		case err != nil:
			return identity.Profile{}, fmt.Errorf("resolve handle: %w", err)
		}
		uid = resolved
	}
	p, err := b.profile(cctx, uid)
	switch {
	case errors.Is(err, identity.ErrNotFound):
		return identity.Profile{}, errors.New("no such account (nothing written)")
	case err != nil:
		return identity.Profile{}, fmt.Errorf("read account: %w", err)
	}
	p.UserID = uid
	return p, nil
}
