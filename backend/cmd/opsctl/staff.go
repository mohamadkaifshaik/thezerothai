// staff.go is opsctl's side of the staff role model and the moderation audit log.
//
// Every moderator command (reports, takedown-post, restore-post, suspend-user, unsuspend-user, clear-profile-fields,
// messages takedown, lists hide|restore, beacon hide|restore, community suspend|restore|archive|hidden|restore-hidden,
// trends hide|unhide) runs as a named staff member: --actor UID (or OPSCTL_ACTOR in the shell). Before anything is read
// or written, opsctl reads staffRoles/{actor} server-side and refuses unless that role holds the command's permission.
// Every write command that ran (not a --dry-run) then appends one ENFORCEMENT audit entry with its outcome; reports
// resolve and every --report resolution also write their REPORT_RESOLVED entry inside the resolve transaction.
//
// opsctl runs with the operator's Application Default Credentials, which can write Firestore directly, so --actor is
// attribution and a guard against acting as the wrong person, not a security boundary against a credential holder. The
// boundary for staff who do not hold production IAM is the admin RPC service, which takes the actor from a verified
// Firebase ID token.
//
//	opsctl staff bootstrap --project P --uid U            (only while no ADMIN exists: makes U the first ADMIN)
//	opsctl staff grant     --project P --uid U --role PLATFORM_MODERATOR|ADMIN --actor ADMIN_UID [--note TEXT]
//	opsctl staff revoke    --project P --uid U --actor ADMIN_UID [--note TEXT]
//	opsctl staff list      --project P --actor ADMIN_UID
//	opsctl audit list      --project P --target TYPE:ID --actor UID [--limit N]
package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"io"
	"os"
	"strings"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/moderation"
)

// actorEnv is the shell variable --actor falls back to.
const actorEnv = "OPSCTL_ACTOR"

const staffUsage = `  opsctl staff bootstrap --project P --uid U   (only while no ADMIN exists: makes U the first ADMIN)
  opsctl staff grant     --project P --uid U --role PLATFORM_MODERATOR|ADMIN --actor ADMIN_UID [--note TEXT]
  opsctl staff revoke    --project P --uid U --actor ADMIN_UID [--note TEXT]
  opsctl staff list      --project P --actor ADMIN_UID
  opsctl audit list      --project P --target TYPE:ID --actor UID [--limit N (default and max 50)]
  Every moderator command needs --actor UID (or OPSCTL_ACTOR): a staff member whose role allows it.
`

// modCommand is the permission a moderator command needs and whether it writes (so it is audited).
type modCommand struct {
	perm  moderation.Permission
	write bool
	// name is the command as the audit entry records it ("beacon hide").
	name string
}

// moderatorCommand classifies cmd/sub. ok=false: not a moderator command (no actor needed).
func moderatorCommand(cmd, sub string) (modCommand, bool) {
	name := cmd
	if sub != "" {
		name = cmd + " " + sub
	}
	switch cmd {
	case "reports":
		switch sub {
		case "resolve":
			return modCommand{moderation.PermResolveReports, true, name}, true
		case "backfill-cases": // a data migration, not a decision: staff only, no ENFORCEMENT entry
			return modCommand{moderation.PermResolveReports, false, name}, true
		case "hold", "release-hold": // SetHold writes its own CASE_HOLD_* entry (and re-checks the role)
			return modCommand{moderation.PermPreservationHold, false, name}, true
		}
		return modCommand{moderation.PermReadReports, false, name}, true
	case "takedown-post", "restore-post":
		return modCommand{moderation.PermEnforceContent, true, name}, true
	case "suspend-user", "unsuspend-user", "clear-profile-fields":
		return modCommand{moderation.PermEnforceAccount, true, name}, true
	case "messages":
		if sub == "takedown" || sub == "takedown-group" {
			return modCommand{moderation.PermEnforceContent, true, name}, true
		}
	case "lists":
		if sub == "hide" || sub == "restore" {
			return modCommand{moderation.PermEnforceContent, true, name}, true
		}
	case "beacon":
		if sub == "hide" || sub == "restore" {
			return modCommand{moderation.PermEnforceContent, true, name}, true
		}
	case "community":
		switch sub {
		case "suspend", "restore", "archive", "restore-hidden":
			return modCommand{moderation.PermEnforceContent, true, name}, true
		case "hidden":
			return modCommand{moderation.PermReadReports, false, name}, true
		}
	case "trends":
		if sub == "hide" || sub == "unhide" {
			return modCommand{moderation.PermEnforceContent, true, name}, true
		}
	}
	return modCommand{}, false
}

// resolveActorFlag is --actor, else OPSCTL_ACTOR; "" when neither is set.
func resolveActorFlag(flagValue string) string {
	if v := strings.TrimSpace(flagValue); v != "" {
		return v
	}
	return strings.TrimSpace(os.Getenv(actorEnv))
}

// authorizeActor reads uid's role server-side and checks it holds perm. It returns the Actor every later write records.
func authorizeActor(ctx context.Context, b *backends, uid string, perm moderation.Permission) (moderation.Actor, error) {
	if b.staff == nil {
		return moderation.Actor{}, errors.New("staff roles are not wired; refusing")
	}
	if !identity.ValidUserID(uid) {
		return moderation.Actor{}, usageErr("--actor must be a valid user id (or set " + actorEnv + ")")
	}
	cctx, cancel := context.WithTimeout(ctx, callTimeout)
	defer cancel()
	role, err := b.staff.StaffRole(cctx, uid)
	if err != nil {
		return moderation.Actor{}, err
	}
	a := moderation.StaffActor(uid, role)
	if err := moderation.Authorize(a, perm); err != nil {
		return moderation.Actor{}, fmt.Errorf("--actor %s (role %q) may not do this: %w", uid, role, err)
	}
	return a, nil
}

// auditTarget is the target an ENFORCEMENT entry of cmd records.
func auditTarget(cmd, sub string, ma modArgs, uid, msgTarget, listID, beaconID, communityID, trendTag string) (moderation.TargetType, string) {
	switch cmd {
	case "reports":
		return "REPORT", ma.id
	case "takedown-post", "restore-post":
		return moderation.TargetPost, ma.post
	case "suspend-user", "unsuspend-user", "clear-profile-fields":
		return moderation.TargetAccount, uid
	case "messages":
		if sub == "takedown-group" {
			return moderation.TargetGroupMessage, msgTarget
		}
		return moderation.TargetMessage, msgTarget
	case "lists":
		return moderation.TargetList, listID
	case "beacon":
		return moderation.TargetBeacon, beaconID
	case "community":
		return moderation.TargetCommunity, communityID
	case "trends":
		return "TREND", trendTag
	}
	return moderation.TargetType(strings.ToUpper(cmd)), sub
}

// appendEnforcementAudit writes the ENFORCEMENT entry of one moderator write command that ran. A failure to write it is
// returned, so the operator sees that the action is unaudited and can re-run (every command is idempotent).
func appendEnforcementAudit(ctx context.Context, b *backends, actor moderation.Actor, mc modCommand, t moderation.TargetType, id string, ma modArgs, runErr error, now time.Time) error {
	if b.audit == nil {
		return errors.New("audit log is not wired")
	}
	if id == "" {
		id = "-"
	}
	outcome := moderation.AuditOutcomeOK
	if runErr != nil {
		outcome = moderation.AuditOutcomeFailed
	}
	cctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), callTimeout)
	defer cancel()
	_, err := b.audit.AppendAudit(cctx, moderation.AuditEntry{
		Actor: actor, Action: moderation.AuditEnforcement, TargetType: t, TargetID: id, ReportID: ma.report, Command: mc.name,
		ReasonCode: strings.ToUpper(ma.resolution), Note: ma.note, Outcome: outcome, At: now,
	})
	if err != nil {
		return fmt.Errorf("the action ran but its audit entry was not written (re-run to record it): %w", err)
	}
	return nil
}

// staffCommand is `opsctl staff <bootstrap|grant|revoke|list>` and `opsctl audit list`, with their own flags.
func staffCommand(ctx context.Context, cmd string, args []string, in io.Reader, out, errOut io.Writer, open opener, now func() time.Time) int {
	sub := ""
	if len(args) > 0 && !strings.HasPrefix(args[0], "-") {
		sub, args = args[0], args[1:]
	}
	fs := flag.NewFlagSet(cmd+" "+sub, flag.ContinueOnError)
	fs.SetOutput(errOut)
	project := fs.String("project", "", "GCP project id (required)")
	uid := fs.String("uid", "", "staff bootstrap|grant|revoke: the staff member's user id")
	roleFlag := fs.String("role", "", "staff grant: PLATFORM_MODERATOR or ADMIN")
	actorFlag := fs.String("actor", "", "the staff member running the command (default $"+actorEnv+")")
	note := fs.String("note", "", "staff grant|revoke: why (kept in the audit log)")
	target := fs.String("target", "", "audit list: TYPE:ID (for example POST:1234567890123456789)")
	limit := fs.Int("limit", 0, "audit list: at most N entries (default and max 50)")
	if err := fs.Parse(args); err != nil {
		return 2
	}
	if fs.NArg() > 0 {
		fmt.Fprintf(errOut, "unexpected argument %q (quote --note values)\n%s", fs.Arg(0), staffUsage)
		return 2
	}
	valid := (cmd == "staff" && (sub == "bootstrap" || sub == "grant" || sub == "revoke" || sub == "list")) || (cmd == "audit" && sub == "list")
	if !valid {
		fmt.Fprintf(errOut, "unknown %s sub-command %q\n%s", cmd, sub, staffUsage)
		return 2
	}
	if *project == "" {
		fmt.Fprintf(errOut, "--project is required (there is no default project)\n%s", staffUsage)
		return 2
	}
	var role moderation.StaffRole
	if cmd == "staff" && sub != "list" && !identity.ValidUserID(*uid) {
		fmt.Fprintf(errOut, "--uid must be a valid user id\n%s", staffUsage)
		return 2
	}
	if sub == "grant" {
		var err error
		if role, err = moderation.ParseStaffRole(strings.ToUpper(*roleFlag)); err != nil {
			fmt.Fprintf(errOut, "--role: %v\n%s", err, staffUsage)
			return 2
		}
	} else if *roleFlag != "" {
		fmt.Fprintf(errOut, "--role is for staff grant only\n%s", staffUsage)
		return 2
	}
	var tType moderation.TargetType
	var tID string
	if cmd == "audit" {
		t, id, ok := strings.Cut(*target, ":")
		if !ok || t == "" || id == "" {
			fmt.Fprintf(errOut, "--target must be TYPE:ID\n%s", staffUsage)
			return 2
		}
		tType, tID = moderation.TargetType(strings.ToUpper(t)), id
	}
	actorUID := resolveActorFlag(*actorFlag)
	if sub != "bootstrap" && actorUID == "" {
		fmt.Fprintf(errOut, "--actor is required (or set %s)\n%s", actorEnv, staffUsage)
		return 2
	}
	if isProd(*project) && !confirmed(in, out, *project) {
		fmt.Fprintln(errOut, "aborted: confirmation did not match")
		return 1
	}
	b, err := open(ctx, *project)
	if err != nil {
		fmt.Fprintf(errOut, "open backends: %v\n", err)
		return 1
	}
	defer b.close()
	if err := runStaff(ctx, b, cmd, sub, actorUID, *uid, role, *note, tType, tID, *limit, out, now); err != nil {
		fmt.Fprintf(errOut, "%s %s: %v\n", cmd, sub, err)
		var ue *usageError
		if errors.As(err, &ue) {
			return 2
		}
		return 1
	}
	return 0
}

func runStaff(ctx context.Context, b *backends, cmd, sub, actorUID, uid string, role moderation.StaffRole, note string, tType moderation.TargetType, tID string, limit int, out io.Writer, now func() time.Time) error {
	if b.staff == nil || b.audit == nil {
		return errors.New("staff roles are not wired; refusing")
	}
	cctx, cancel := context.WithTimeout(ctx, callTimeout)
	defer cancel()
	if sub == "bootstrap" {
		if err := b.staff.BootstrapAdmin(cctx, uid, now()); err != nil {
			return err
		}
		fmt.Fprintf(out, "staff: %s is now ADMIN (bootstrap)\n", uid)
		return nil
	}
	perm := moderation.PermManageStaff
	if cmd == "audit" {
		perm = moderation.PermReadAudit
	}
	actor, err := authorizeActor(ctx, b, actorUID, perm)
	if err != nil {
		return err
	}
	switch {
	case cmd == "audit":
		es, err := b.audit.ListAudit(cctx, tType, tID, limit)
		if err != nil {
			return err
		}
		fmt.Fprintf(out, "%d audit entr(ies) for %s:%s, newest first\n", len(es), tType, tID)
		for _, e := range es {
			who := string(e.Actor.Kind)
			if e.Actor.Kind == moderation.ActorStaff {
				who = e.Actor.UID + "(" + string(e.Actor.Role) + ")"
			}
			fmt.Fprintf(out, "%s  %-18s %-20s %s -> %s  actor=%s report=%s outcome=%s\n", e.At.Format(time.RFC3339), e.Action,
				orDash(e.Command), orDash(e.PriorState), orDash(e.NewState), who, orDash(e.ReportID), orDash(e.Outcome))
		}
		return nil
	case sub == "list":
		ms, err := b.staff.ListStaff(cctx)
		if err != nil {
			return err
		}
		fmt.Fprintf(out, "%d staff member(s)\n", len(ms))
		for _, m := range ms {
			fmt.Fprintf(out, "%s  %-18s granted %s by %s\n", m.UID, m.Role, m.GrantedAt.Format(time.RFC3339), orDash(m.GrantedBy))
		}
		return nil
	case sub == "grant":
		changed, err := b.staff.GrantStaff(cctx, actor, uid, role, note, now())
		if err != nil {
			return err
		}
		fmt.Fprintf(out, "staff: %s role=%s changed=%t\n", uid, role, changed)
		return nil
	default: // revoke
		changed, err := b.staff.RevokeStaff(cctx, actor, uid, note, now())
		if err != nil {
			return err
		}
		fmt.Fprintf(out, "staff: %s revoked changed=%t\n", uid, changed)
		return nil
	}
}
