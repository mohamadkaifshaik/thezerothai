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

const identityBrandUsage = `  opsctl identity brand-verify   --project P (--uid U | --handle H) --reason "TEXT" [--yes]
  opsctl identity brand-unverify --project P (--uid U | --handle H) --reason "TEXT" [--yes]
                          (grants or removes the team-verified brand tick, users/{uid}.verified, after the team has
                          checked the brand is real; the brand tick wins over the subscriber tick. --handle takes the
                          handle with or without @, any case. Without --yes it prints the account's handle, display
                          name and the action, and writes nothing. Only an ACTIVE account is verified. Writes only
                          that one field; a repeat writes nothing. The tick updates within a minute (servers cache it
                          for 60 s). The audit line, with the keyed uid_hash and the reason, goes to stdout only: paste
                          it into the verification record)
`

// brandVerifier is identity.FirestoreRepo's SetBrandVerified (the identity module owns users/{uid}; opsctl never writes the
// document itself).
type brandVerifier interface {
	SetBrandVerified(ctx context.Context, uid string, verified bool) (changed bool, err error)
}

// handleResolver is identity.FirestoreRepo's ResolveHandle: handles/{handleLower} to its uid.
type handleResolver interface {
	ResolveHandle(ctx context.Context, handleLower string) (string, error)
}

// identityBrandCommand is `opsctl identity brand-verify|brand-unverify --project P (--uid U | --handle H) --reason R [--yes]`:
// the team's lever for the brand tick (users/{uid}.verified). Its flags are parsed and checked here before anything is
// opened (a usage error is exit 2). It reads the account and prints what it would do; without --yes it stops there (exit 0).
// With --yes, a -prod project then asks for the typed confirmation, and the write is identity's one-field Update in a
// transaction that re-checks the account. Verifying needs an ACTIVE account; an unknown account is exit 1 with nothing
// written; a repeat writes nothing. The audit line is fixed-shape and NOTICE-labelled and names the account only by the
// keyed uid_hash, never the uid; the reason is quoted, so it stays one line.
func identityBrandCommand(ctx context.Context, cmd string, args []string, in io.Reader, out, errOut io.Writer, open opener, now func() time.Time) int {
	verify := cmd == "brand-verify"
	action := "unverify"
	if verify {
		action = "verify"
	}
	fs := flag.NewFlagSet("identity "+cmd, flag.ContinueOnError)
	fs.SetOutput(errOut)
	project := fs.String("project", "", "GCP project id (required)")
	uidFlag := fs.String("uid", "", "the account's user id (this or --handle)")
	handleFlag := fs.String("handle", "", "the account's handle, with or without @, any case (this or --uid)")
	reason := fs.String("reason", "", "why (required): what the team checked, for the audit line")
	yes := fs.Bool("yes", false, "write (without it the command only prints what it would do)")
	if err := fs.Parse(args); err != nil {
		return 2
	}
	handleLower := strings.ToLower(strings.TrimPrefix(strings.TrimSpace(*handleFlag), "@"))
	switch {
	case fs.NArg() > 0:
		fmt.Fprintf(errOut, "unexpected argument %q\n%s", fs.Arg(0), identityBrandUsage)
		return 2
	case *project == "":
		fmt.Fprintf(errOut, "--project is required (there is no default project)\n%s", identityBrandUsage)
		return 2
	case (*uidFlag == "") == (*handleFlag == ""):
		fmt.Fprintf(errOut, "exactly one of --uid or --handle is required\n%s", identityBrandUsage)
		return 2
	case *uidFlag != "" && !identity.ValidUserID(*uidFlag):
		fmt.Fprintf(errOut, "--uid must be a valid user id\n%s", identityBrandUsage)
		return 2
	case *handleFlag != "" && (handleLower == "" || strings.ContainsAny(handleLower, "/ \t\r\n")):
		fmt.Fprintf(errOut, "--handle must be a handle\n%s", identityBrandUsage)
		return 2
	case strings.TrimSpace(*reason) == "":
		fmt.Fprintf(errOut, "--reason is required (what the team checked)\n%s", identityBrandUsage)
		return 2
	}
	b, err := open(ctx, *project)
	if err != nil {
		fmt.Fprintf(errOut, "open backends: %v\n", err)
		return 1
	}
	defer b.close()
	if b.brandVerifier == nil || b.profile == nil || (*handleFlag != "" && b.handles == nil) {
		fmt.Fprintf(errOut, "identity %s: no identity store configured\n", cmd)
		return 1
	}

	cctx, cancel := context.WithTimeout(ctx, callTimeout)
	defer cancel()
	uid := *uidFlag
	if uid == "" {
		uid, err = b.handles.ResolveHandle(cctx, handleLower)
		switch {
		case errors.Is(err, identity.ErrNotFound):
			fmt.Fprintf(errOut, "no such account: no handle @%s (nothing written)\n", handleLower)
			return 1
		case err != nil:
			fmt.Fprintf(errOut, "resolve handle: %v\n", err)
			return 1
		}
	}
	p, err := b.profile(cctx, uid)
	switch {
	case errors.Is(err, identity.ErrNotFound):
		fmt.Fprintln(errOut, "no such account (nothing written)")
		return 1
	case err != nil:
		fmt.Fprintf(errOut, "read account: %v\n", err)
		return 1
	}
	fmt.Fprintf(out, "account: @%s (%s)\n", p.Handle, p.DisplayName)
	if verify && p.Status != identity.AccountStatusActive {
		fmt.Fprintf(errOut, "account is not ACTIVE (status %s): only an active account is verified (nothing written)\n", statusName(p.Status))
		return 1
	}
	hash := uidHashForAudit(uid)
	if p.Verified == verify {
		fmt.Fprintf(out, "%s; nothing written\n", alreadyText(verify))
		if *yes {
			printBrandAudit(out, cmd, *project, now, hash, action, false, *reason)
		}
		return 0
	}
	if !*yes {
		fmt.Fprintf(out, "would %s: verified %t -> %t (the brand tick)\nnothing written: re-run with --yes to %s\n", action, !verify, verify, action)
		return 0
	}
	if isProd(*project) && !confirmed(in, out, *project) {
		fmt.Fprintln(errOut, "aborted: confirmation did not match")
		return 1
	}

	changed, err := b.brandVerifier.SetBrandVerified(cctx, uid, verify)
	switch {
	case errors.Is(err, identity.ErrNotFound):
		fmt.Fprintln(errOut, "no such account (nothing written)")
		return 1
	case errors.Is(err, identity.ErrStatusConflict):
		fmt.Fprintln(errOut, "account is not ACTIVE: only an active account is verified (nothing written)")
		return 1
	case err != nil:
		fmt.Fprintln(errOut, err)
		return 1
	}
	if changed {
		fmt.Fprintf(out, "%s: uid_hash=%s\nthe tick updates within a minute (servers cache ticks for 60 s)\n", doneText(verify), hash)
	} else {
		fmt.Fprintf(out, "%s; nothing written\n", alreadyText(verify))
	}
	printBrandAudit(out, cmd, *project, now, hash, action, changed, *reason)
	return 0
}

func printBrandAudit(out io.Writer, cmd, project string, now func() time.Time, hash, action string, wrote bool, reason string) {
	fmt.Fprintf(out, "audit: NOTICE identity %s project=%s at=%s uid_hash=%s action=%s wrote=%t reason=%q\n",
		cmd, project, now().UTC().Format(time.RFC3339), hash, action, wrote, strings.TrimSpace(reason))
}

func alreadyText(verify bool) string {
	if verify {
		return "already verified"
	}
	return "not verified"
}

func doneText(verify bool) string {
	if verify {
		return "verified"
	}
	return "unverified"
}
