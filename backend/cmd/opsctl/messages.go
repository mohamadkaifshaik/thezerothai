package main

import (
	"context"
	"errors"
	"fmt"
	"io"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/messaging"
	"github.com/dzeroth/dzeroth/backend/internal/moderation"
)

// parseTakedownMessageArgs validates `opsctl messages takedown <convId:msgId> [--report R] [--note N]` before anything is
// opened or confirmed: the sub-command, the one target id (the moderation package's parser, the same one ReportContent
// uses), --report (a 32-character report id) and --note (only meaningful with --report). A mistake is a usage error.
//
// `messages takedown-group <groupId:msgId>` takes the same flags; its target is a group and a message id.
func parseTakedownMessageArgs(sub, target string, a modArgs) (convID, msgID string, err error) {
	if sub != "takedown" && sub != "takedown-group" {
		return "", "", usageErr("messages needs the sub-command takedown or takedown-group")
	}
	convID, msgID, ok := moderation.ParseMessageTarget(target)
	if !ok && sub == "takedown-group" {
		return "", "", usageErr("messages takedown-group needs GROUP_ID:MESSAGE_ID as its first argument (32 lower-case hex characters each, joined by a colon: the target of the report)")
	}
	if !ok {
		return "", "", usageErr("messages takedown needs CONVERSATION_ID:MESSAGE_ID as its first argument (32 lower-case hex characters each, joined by a colon: the target of the report)")
	}
	if a.report != "" && !reportIDRe.MatchString(a.report) {
		return "", "", usageErr("--report must be a 32-character report id")
	}
	if a.note != "" && a.report == "" {
		return "", "", usageErr("--note is the report resolution note: it needs --report")
	}
	return convID, msgID, nil
}

// takedownMessage is `opsctl messages takedown`: it tombstones one direct message (state REMOVED,
// text and request digest cleared, field-level updates only) and rewrites the inbox preview of each participant whose last
// message it was, in one transaction. It also bumps the conversation's revision and stamps the rewritten entries, so both
// participants' devices that cached the thread or the inbox drop the text at their next poll or inbox refresh (the thread
// token is retired and the client cold-opens). The usual prod confirmation (the typed project id) already ran in run().
//
// --dry-run reads the same documents and writes nothing. --report R (checked first: R must be a MESSAGE report of exactly
// this message) resolves R as TAKEDOWN after the write; a report that is already RESOLVED only warns. A message that is
// already REMOVED, or tombstoned by its sender's account deletion, is left alone (nothing is written) and --report still resolves.
// An unknown message, or one whose conversation is gone, is an error (exit 1).
//
// Output never contains the message text or a uid. Ids are printed only as one-way hashes (conversation_hash and
// message_hash, the same fields messaging logs; conversation_hash is the keyed hash and needs CURSOR_HMAC_KEY in the shell); the last line is a fixed-shape audit line.
//
// One transaction reads the message and, for a VISIBLE one, the conversation and each participant's entry that still exists, then writes
// the message, the conversation revision and each preview that named it. --report checks the report first, then resolves it.
func takedownMessage(ctx context.Context, b *backends, project, convID, msgID string, a modArgs, out io.Writer, now func() time.Time) error {
	if b.messages == nil {
		return errors.New("messages takedown: no message moderator configured")
	}
	cctx, cancel := context.WithTimeout(ctx, callTimeout)
	defer cancel()
	if a.report != "" {
		if err := checkReport(cctx, b, a.report, moderation.TargetMessage, moderation.MessageTargetID(convID, msgID), "", out); err != nil {
			return err
		}
	}
	res, err := b.messages.TakedownMessage(cctx, convID, msgID, a.dryRun)
	if errors.Is(err, messaging.ErrNotFound) {
		return errors.New("no such message (unknown, or its conversation was deleted)")
	}
	if err != nil {
		return err
	}

	switch {
	case res.Before == messaging.MessageStateVisible && a.dryRun:
		fmt.Fprintf(out, "dry-run: would set the message REMOVED (text cleared), bump the conversation revision and rewrite %d inbox preview(s): %d writes (nothing written)\n", res.Entries, res.Entries+2)
	case res.Before == messaging.MessageStateVisible:
		fmt.Fprintf(out, "message: VISIBLE -> REMOVED (text cleared); %d inbox preview(s) rewritten\n", res.Entries)
		fmt.Fprintln(out, "both participants see \"This message was removed\": a device that cached the thread or the inbox drops the text at its next poll or inbox refresh")
	case res.Before == messaging.MessageStateRemoved:
		fmt.Fprintln(out, "message: already REMOVED; nothing written")
	default:
		fmt.Fprintf(out, "message: already %s (its sender deleted the account and the text was cleared then); nothing written\n", res.Before)
	}
	report := "-"
	if a.report != "" {
		report = a.report
	}
	fmt.Fprintf(out, "audit: messages takedown project=%s at=%s conversation_hash=%s message_hash=%s before=%s after=%s previews=%d wrote=%t dry_run=%t report=%s\n",
		project, now().UTC().Format(time.RFC3339), conversationHashForAudit(convID), uidHashForAudit(msgID), res.Before, res.After, res.Entries, res.Wrote, a.dryRun, report)

	if a.report != "" {
		if a.dryRun {
			fmt.Fprintf(out, "dry-run: would resolve report %s as %s\n", a.report, moderation.ResolutionTakedown)
		} else if err := resolveReport(ctx, b, a.report, moderation.ResolutionTakedown, a.note, out, now); err != nil {
			return err
		}
	}
	return nil
}

// takedownGroupMessage is `opsctl messages takedown-group GROUP_ID:MESSAGE_ID`: it removes one group text message for
// everyone (text, ciphertext and report commitment cleared, the message marked unsent and removed, the group preview
// rewritten when it showed it) in one transaction; members' devices drop it at their next sync. --report R (checked
// first: a GROUP_MESSAGE report of exactly this message) is resolved as TAKEDOWN after the write. A message already
// unsent or removed is left alone and --report still resolves. Output never holds the text or a uid.
func takedownGroupMessage(ctx context.Context, b *backends, project, gid, msgID string, a modArgs, out io.Writer, now func() time.Time) error {
	if b.messages == nil {
		return errors.New("messages takedown-group: no message moderator configured")
	}
	cctx, cancel := context.WithTimeout(ctx, callTimeout)
	defer cancel()
	if a.report != "" {
		if err := checkReport(cctx, b, a.report, moderation.TargetGroupMessage, moderation.MessageTargetID(gid, msgID), "", out); err != nil {
			return err
		}
	}
	res, err := b.messages.TakedownGroupMessage(cctx, gid, msgID, now(), a.dryRun)
	if errors.Is(err, messaging.ErrNotFound) {
		return errors.New("no such group text message (unknown group or message, or a system line)")
	}
	if err != nil {
		return err
	}
	switch {
	case res.Before == res.After:
		fmt.Fprintf(out, "message: already %s; nothing written\n", res.Before)
	case a.dryRun:
		fmt.Fprintf(out, "dry-run: would set the message %s -> %s (text cleared) (nothing written)\n", res.Before, res.After)
	default:
		fmt.Fprintf(out, "message: %s -> %s (text cleared); members see \"Removed by moderators\" at their next sync\n", res.Before, res.After)
	}
	report := "-"
	if a.report != "" {
		report = a.report
	}
	fmt.Fprintf(out, "audit: messages takedown-group project=%s at=%s group_hash=%s message_hash=%s before=%s after=%s wrote=%t dry_run=%t report=%s\n",
		project, now().UTC().Format(time.RFC3339), conversationHashForAudit(gid), uidHashForAudit(msgID), res.Before, res.After, res.Wrote, a.dryRun, report)
	if a.report != "" {
		if a.dryRun {
			fmt.Fprintf(out, "dry-run: would resolve report %s as %s\n", a.report, moderation.ResolutionTakedown)
		} else if err := resolveReport(ctx, b, a.report, moderation.ResolutionTakedown, a.note, out, now); err != nil {
			return err
		}
	}
	return nil
}
