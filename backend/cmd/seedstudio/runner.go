package main

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"time"

	"connectrpc.com/connect"
	"google.golang.org/protobuf/types/known/timestamppb"

	articlesv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/articles/v1"
	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	communitiesv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/communities/v1"
	engagementv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/engagement/v1"
	graphv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/graph/v1"
	identityv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1"
	listsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/lists/v1"
	mediav1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/media/v1"
	postsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

// Runner executes Excel syncs, Quick Composer actions, and drip queue items against Dzeroth's Connect-RPC API.
type Runner struct {
	vault *Vault
	auth  *AuthManager
	queue *DripQueue
}

func NewRunner(vault *Vault, auth *AuthManager, queue *DripQueue) *Runner {
	r := &Runner{vault: vault, auth: auth, queue: queue}
	queue.SetExecutor(r.ExecuteQueueItem)
	return r
}

// maxPreUploadedQueueDelay bounds how far ahead the local drip queue may hold media that the Quick Composer already
// uploaded: MediaService sweeps unattached media as orphans after 7 days (internal/media.OrphanAfter), so a queued
// post due later would fail when it finally runs. A day of margin is left for the sweep's grace and clock skew.
const maxPreUploadedQueueDelay = 6 * 24 * time.Hour

// nativeScheduleMinLead and nativeScheduleHorizon keep native SchedulePost inside the server's bounds
// (SCHEDULED_MIN_LEAD 2m and SCHEDULED_HORIZON 60 days by default) with room for network delay and clock skew;
// a time outside them goes to the local drip queue instead.
const (
	nativeScheduleMinLead = 3 * time.Minute
	nativeScheduleHorizon = 60*24*time.Hour - time.Hour
)

// localValidationError marks an error detected locally by Seed Studio before contacting the upstream API,
// so HTTP handlers can distinguish deterministic 400 validation rejections from 502/504 upstream failures.
type localValidationError struct {
	err error
}

func (e localValidationError) Error() string { return e.err.Error() }
func (e localValidationError) Unwrap() error { return e.err }

func wrapValidationError(err error) error {
	if err == nil {
		return nil
	}
	return localValidationError{err: err}
}

// isArticlePublishLockedError reports ArticleService's FailedPrecondition error returned when
// an article publication is already in progress or complete (articles.locked()).
func isArticlePublishLockedError(err error) bool {
	var cerr *connect.Error
	if !errors.As(err, &cerr) || cerr.Code() != connect.CodeFailedPrecondition {
		return false
	}
	msg := strings.ToLower(cerr.Message())
	return strings.Contains(msg, "publication") ||
		strings.Contains(msg, "in progress") ||
		strings.Contains(msg, "already published")
}

var errPreUploadedTooFar = fmt.Errorf("media uploaded in the dashboard can only be scheduled up to 6 days ahead (unattached media expires after 7 days); schedule it from Excel with media_files instead")

func (r *Runner) pace(prof EnvProfile) {
	if prof.PaceMillis > 0 {
		time.Sleep(time.Duration(prof.PaceMillis) * time.Millisecond)
	}
}

const uploadCallsPerMediaFile = 2 // CreateUpload + FinalizeUpload

func sortedUniqueKeys(items []string) []string {
	seen := make(map[string]struct{}, len(items))
	out := make([]string, 0, len(items))
	for _, s := range items {
		s = strings.TrimSpace(s)
		if s == "" {
			continue
		}
		if _, ok := seen[s]; ok {
			continue
		}
		seen[s] = struct{}{}
		out = append(out, s)
	}
	sort.Strings(out)
	return out
}

func communityRowHash(c *CommunityRow) string {
	h := sha256.New()
	write := func(s string) {
		_, _ = h.Write([]byte(strings.TrimSpace(s)))
		_, _ = h.Write([]byte{0})
	}
	write(c.CommunityKey)
	write(c.Name)
	write(c.Description)
	write(strings.ReplaceAll(c.RulesRaw, "\r\n", "\n"))
	write(c.AvatarFile)
	write(strings.ToUpper(strings.TrimSpace(c.Visibility)))
	write(c.OwnerKey)
	write(strings.Join(sortedUniqueKeys(c.ModeratorKeys), ","))
	write(strings.Join(sortedUniqueKeys(c.MemberKeys), ","))
	return hex.EncodeToString(h.Sum(nil)[:16])
}

func listRowHash(l *ListRow) string {
	h := sha256.New()
	write := func(s string) {
		_, _ = h.Write([]byte(strings.TrimSpace(s)))
		_, _ = h.Write([]byte{0})
	}
	write(l.ListKey)
	write(l.OwnerKey)
	write(l.Name)
	write(l.Description)
	if l.IsPrivate {
		write("1")
	} else {
		write("0")
	}
	write(strings.Join(sortedUniqueKeys(l.MemberKeys), ","))
	return hex.EncodeToString(h.Sum(nil)[:16])
}

func countCommunityNonOwnerMembers(c *CommunityRow) int {
	seen := map[string]bool{strings.TrimSpace(c.OwnerKey): true}
	n := 0
	for _, mk := range c.MemberKeys {
		mk = strings.TrimSpace(mk)
		if mk == "" || seen[mk] {
			continue
		}
		seen[mk] = true
		n++
	}
	for _, mk := range c.ModeratorKeys {
		mk = strings.TrimSpace(mk)
		if mk == "" || seen[mk] {
			continue
		}
		seen[mk] = true
		n++
	}
	return n
}

func countCommunityNonOwnerMods(c *CommunityRow) int {
	owner := strings.TrimSpace(c.OwnerKey)
	seen := map[string]bool{owner: true}
	n := 0
	for _, mk := range c.ModeratorKeys {
		mk = strings.TrimSpace(mk)
		if mk == "" || seen[mk] {
			continue
		}
		seen[mk] = true
		n++
	}
	return n
}

func (r *Runner) accountRowSkipReason(env EnvName, a *AccountRow, overwriteProfiles bool) (reason, existingUID string) {
	if !a.Enabled {
		return "disabled in sheet", ""
	}
	acc, ok := r.vault.GetAccount(env, a.AccountKey)
	if !ok || acc.UID == "" || acc.ProfilePending || overwriteProfiles {
		return "", ""
	}
	if strings.EqualFold(strings.TrimSpace(acc.Email), strings.TrimSpace(a.Email)) &&
		strings.TrimSpace(acc.Handle) == strings.TrimSpace(a.Handle) &&
		strings.TrimSpace(acc.DisplayName) == strings.TrimSpace(a.DisplayName) &&
		strings.TrimSpace(acc.Niche) == strings.TrimSpace(a.Niche) {
		return fmt.Sprintf("already synced (uid=%s; unchanged)", acc.UID), acc.UID
	}
	return "", ""
}

func (r *Runner) communityRowSkipReason(env EnvName, c *CommunityRow) (reason, existingID string) {
	commID := c.CommunityID
	if commID == "" {
		commID = r.vault.GetCommunityID(env, c.CommunityKey)
	}
	if commID == "" {
		return "", ""
	}
	storedHash := r.vault.GetCommunitySyncHash(env, c.CommunityKey)
	if storedHash != "" && storedHash == communityRowHash(c) {
		return fmt.Sprintf("already synced (id=%s; unchanged)", commID), commID
	}
	// Legacy vaults without a stored hash still need no work if there is no avatar, non-owner member, or moderator to sync.
	if storedHash == "" && strings.TrimSpace(c.AvatarFile) == "" &&
		countCommunityNonOwnerMembers(c) == 0 && countCommunityNonOwnerMods(c) == 0 {
		return fmt.Sprintf("already synced (id=%s; unchanged)", commID), commID
	}
	return "", ""
}

func (r *Runner) listRowSkipReason(env EnvName, l *ListRow) (reason, existingID string) {
	listID := l.ListID
	if listID == "" {
		listID = r.vault.GetListID(env, l.ListKey)
	}
	if listID == "" {
		return "", ""
	}
	storedHash := r.vault.GetListSyncHash(env, l.ListKey)
	if storedHash != "" && storedHash == listRowHash(l) {
		return fmt.Sprintf("already synced (id=%s; unchanged)", listID), listID
	}
	if storedHash == "" && len(sortedUniqueKeys(l.MemberKeys)) == 0 {
		return fmt.Sprintf("already synced (id=%s; unchanged)", listID), listID
	}
	return "", ""
}

func (r *Runner) postRowSkipReason(env EnvName, p *PostRow) string {
	if p.Status == "published" || p.Status == "already published" || p.Status == "scheduled" || p.Status == "already scheduled" || p.Status == "queued" {
		return "already " + strings.TrimPrefix(p.Status, "already ")
	}
	if p.RowID != "" {
		if existingID := r.vault.GetPostID(env, p.RowID); existingID != "" {
			return fmt.Sprintf("already published (post %s)", existingID)
		}
		if existingSchedID := r.vault.GetScheduledPostID(env, p.RowID); existingSchedID != "" {
			return fmt.Sprintf("already scheduled (scheduled %s)", existingSchedID)
		}
	}
	return ""
}

func (r *Runner) articleRowSkipReason(env EnvName, a *ArticleRow) string {
	if a.Status == "published" || a.Status == "already published" || a.Status == "queued" {
		return "already " + strings.TrimPrefix(a.Status, "already ")
	}
	if a.RowID != "" {
		if existingArtID := r.vault.GetArticleID(env, a.RowID); existingArtID != "" {
			return fmt.Sprintf("already published (article %s)", existingArtID)
		}
	}
	return ""
}

func (r *Runner) estimateAccountCalls(env EnvName, a *AccountRow, overwriteProfiles bool) int {
	// EnsureFirebaseUser (lookup + create/update = 2) + CreateProfile (1).
	calls := 3
	acc, ok := r.vault.GetAccount(env, a.AccountKey)
	willFillProfile := !ok || acc.UID == "" || acc.ProfilePending || overwriteProfiles
	if willFillProfile {
		hasAvatar := strings.TrimSpace(a.AvatarFile) != ""
		if hasAvatar {
			calls += uploadCallsPerMediaFile
		}
		if a.Bio != "" || a.Location != "" || a.Website != "" || hasAvatar {
			calls++ // UpdateProfile
		}
	}
	return calls
}

func (r *Runner) estimateCommunityCalls(env EnvName, c *CommunityRow) int {
	calls := 0
	if c.CommunityID == "" && r.vault.GetCommunityID(env, c.CommunityKey) == "" {
		calls++ // CreateCommunity
	}
	if strings.TrimSpace(c.AvatarFile) != "" {
		calls += uploadCallsPerMediaFile + 1 // upload + UpdateCommunity
	}
	calls += countCommunityNonOwnerMembers(c) // JoinCommunity per member
	calls += countCommunityNonOwnerMods(c)    // SetMemberRole per moderator
	return calls
}

func (r *Runner) estimateListCalls(env EnvName, l *ListRow) int {
	calls := 0
	if l.ListID == "" && r.vault.GetListID(env, l.ListKey) == "" {
		calls++ // CreateList
	}
	calls += len(sortedUniqueKeys(l.MemberKeys)) // AddListMember per member
	return calls
}

func estimatePostCalls(p *PostRow) int {
	if p.ScheduledAt != "" && p.Mode == "local_drip" {
		return 0 // enqueued locally; no immediate API call during sync
	}
	calls := 1 // CreatePost or SchedulePost
	if len(p.MediaIDs) == 0 {
		calls += len(p.MediaFiles) * uploadCallsPerMediaFile
	}
	return calls
}

func estimateArticleCalls(a *ArticleRow) int {
	if a.ScheduledAt != "" {
		return 0 // enqueued locally; no immediate API call during sync
	}
	calls := 2 // SaveArticle + PublishArticle
	if strings.TrimSpace(a.CoverMediaID) == "" && strings.TrimSpace(a.CoverFile) != "" {
		calls += uploadCallsPerMediaFile
	}
	return calls
}

func estimateInteractionCalls(in *InteractionRow) int {
	if in.DelayMins > 0 {
		return 0 // enqueued locally; no immediate API call during sync
	}
	return 1
}

// PlanSync computes a dry-run summary of what SyncWorkbook would sync in prof for wb + opts.
// It uses the same skip rules as SyncWorkbook (ignoring unchanged accounts/communities/lists and already-synced rows)
// and estimates the total backend/Firebase API calls the capped run will make.
func (r *Runner) PlanSync(prof EnvProfile, wb *Workbook, opts SyncOptions) SyncPlan {
	maxRows := opts.MaxRows
	if maxRows <= 0 {
		maxRows = DefaultMaxRows
	}
	var c SyncPlanCounts
	remainingCap := maxRows
	estimatedCalls := 0
	accountRow := func(calls int) {
		if remainingCap > 0 {
			estimatedCalls += calls
			remainingCap--
		}
	}

	if opts.Accounts {
		for i := range wb.Accounts {
			if reason, _ := r.accountRowSkipReason(prof.Name, &wb.Accounts[i], opts.OverwriteProfiles); reason != "" {
				c.Skipped++
				continue
			}
			c.Accounts++
			accountRow(r.estimateAccountCalls(prof.Name, &wb.Accounts[i], opts.OverwriteProfiles))
		}
	}
	if opts.Communities {
		for i := range wb.Communities {
			if reason, _ := r.communityRowSkipReason(prof.Name, &wb.Communities[i]); reason != "" {
				c.Skipped++
				continue
			}
			c.Communities++
			accountRow(r.estimateCommunityCalls(prof.Name, &wb.Communities[i]))
		}
	}
	if opts.Lists {
		for i := range wb.Lists {
			if reason, _ := r.listRowSkipReason(prof.Name, &wb.Lists[i]); reason != "" {
				c.Skipped++
				continue
			}
			c.Lists++
			accountRow(r.estimateListCalls(prof.Name, &wb.Lists[i]))
		}
	}
	if opts.Posts {
		for i := range wb.Posts {
			if r.postRowSkipReason(prof.Name, &wb.Posts[i]) != "" {
				c.Skipped++
				continue
			}
			c.Posts++
			accountRow(estimatePostCalls(&wb.Posts[i]))
		}
	}
	if opts.Articles {
		for i := range wb.Articles {
			if r.articleRowSkipReason(prof.Name, &wb.Articles[i]) != "" {
				c.Skipped++
				continue
			}
			c.Articles++
			accountRow(estimateArticleCalls(&wb.Articles[i]))
		}
	}
	if opts.Interactions {
		for i := range wb.Interactions {
			if wb.Interactions[i].Status == "done" || wb.Interactions[i].Status == "queued" {
				c.Skipped++
				continue
			}
			c.Interactions++
			accountRow(estimateInteractionCalls(&wb.Interactions[i]))
		}
	}
	c.TotalRows = c.Accounts + c.Communities + c.Lists + c.Posts + c.Articles + c.Interactions
	planned := c.TotalRows
	willHitCap := false
	if planned > maxRows {
		planned = maxRows
		willHitCap = true
	}
	return SyncPlan{
		Env:               prof.Name,
		ProjectID:         prof.ProjectID,
		Counts:            c,
		MaxRows:           maxRows,
		DefaultMaxRows:    DefaultMaxRows,
		WillHitCap:        willHitCap,
		PlannedRows:       planned,
		EstimatedAPICalls: estimatedCalls,
	}
}

// SyncWorkbook runs the selected tabs of a parsed Workbook against prof: the profile the caller checked the prod lock
// on, so switching environments while it runs never moves it.
func (r *Runner) SyncWorkbook(ctx context.Context, prof EnvProfile, wb *Workbook, opts SyncOptions, emit func(SyncEvent)) {
	logEvt := func(sheet, key, status, msg string) {
		if emit != nil {
			emit(SyncEvent{
				Timestamp: time.Now().Format("15:04:05"),
				Sheet:     sheet,
				Key:       key,
				Status:    status,
				Message:   msg,
			})
		}
	}

	mediaRoot := opts.MediaRootDir
	if mediaRoot == "" {
		_, _, mediaRoot = r.vault.Profiles()
	}

	maxRows := opts.MaxRows
	if maxRows <= 0 {
		maxRows = DefaultMaxRows
	}
	rows := 0
	hitCap := func(sheet, key string) bool {
		if opts.DryRun || rows < maxRows {
			return false
		}
		logEvt(sheet, key, "info", fmt.Sprintf("reached per-run row cap (%d rows); stopping cleanly — re-run or raise the cap to continue remaining rows", maxRows))
		return true
	}

	// 1. Accounts
	if opts.Accounts {
		for i := range wb.Accounts {
			a := &wb.Accounts[i]
			if reason, existingUID := r.accountRowSkipReason(prof.Name, a, opts.OverwriteProfiles); reason != "" {
				if !opts.DryRun {
					if !a.Enabled {
						a.Status = "skipped"
					} else {
						a.UID = existingUID
						a.Status = "active"
						a.LastError = ""
					}
				}
				logEvt(sheetAccounts, a.AccountKey, "skipped", reason)
				continue
			}
			if opts.DryRun {
				logEvt(sheetAccounts, a.AccountKey, "info", fmt.Sprintf("would provision @%s (%s)", a.Handle, a.Email))
				continue
			}
			if ctx.Err() != nil {
				return
			}
			if hitCap(sheetAccounts, a.AccountKey) {
				return
			}
			rows++
			if kept, err := r.syncAccount(ctx, prof, a, mediaRoot, opts.OverwriteProfiles); err != nil {
				a.Status = "error"
				a.LastError = err.Error()
				logEvt(sheetAccounts, a.AccountKey, "error", err.Error())
			} else {
				a.Status = "active"
				a.LastError = ""
				msg := fmt.Sprintf("@%s ready (uid=%s)", a.Handle, a.UID)
				if kept {
					msg += ` (profile kept: edits made in the app are not overwritten; tick "Overwrite profiles" to replace them)`
				}
				logEvt(sheetAccounts, a.AccountKey, "ok", msg)
			}
			r.pace(prof)
		}
	}

	// 2. Communities
	if opts.Communities {
		for i := range wb.Communities {
			c := &wb.Communities[i]
			if reason, existingID := r.communityRowSkipReason(prof.Name, c); reason != "" {
				if !opts.DryRun {
					c.CommunityID = existingID
					c.Status = "active"
					c.LastError = ""
				}
				logEvt(sheetCommunities, c.CommunityKey, "skipped", reason)
				continue
			}
			if opts.DryRun {
				logEvt(sheetCommunities, c.CommunityKey, "info", fmt.Sprintf("would sync community %q (owner=%s)", c.Name, c.OwnerKey))
				continue
			}
			if ctx.Err() != nil {
				return
			}
			if hitCap(sheetCommunities, c.CommunityKey) {
				return
			}
			rows++
			if err := r.syncCommunity(ctx, prof, c, mediaRoot); err != nil {
				c.Status = "error"
				c.LastError = err.Error()
				logEvt(sheetCommunities, c.CommunityKey, "error", err.Error())
			} else {
				c.Status = "active"
				c.LastError = ""
				logEvt(sheetCommunities, c.CommunityKey, "ok", fmt.Sprintf("%q ready (id=%s)", c.Name, c.CommunityID))
			}
			r.pace(prof)
		}
	}

	// 3. Lists
	if opts.Lists {
		for i := range wb.Lists {
			l := &wb.Lists[i]
			if reason, existingID := r.listRowSkipReason(prof.Name, l); reason != "" {
				if !opts.DryRun {
					l.ListID = existingID
					l.Status = "active"
					l.LastError = ""
				}
				logEvt(sheetLists, l.ListKey, "skipped", reason)
				continue
			}
			if opts.DryRun {
				logEvt(sheetLists, l.ListKey, "info", fmt.Sprintf("would sync list %q (%d members)", l.Name, len(l.MemberKeys)))
				continue
			}
			if ctx.Err() != nil {
				return
			}
			if hitCap(sheetLists, l.ListKey) {
				return
			}
			rows++
			if err := r.syncList(ctx, prof, l); err != nil {
				l.Status = "error"
				l.LastError = err.Error()
				logEvt(sheetLists, l.ListKey, "error", err.Error())
			} else {
				l.Status = "active"
				l.LastError = ""
				logEvt(sheetLists, l.ListKey, "ok", fmt.Sprintf("%q ready (id=%s)", l.Name, l.ListID))
			}
			r.pace(prof)
		}
	}

	// 4. Posts
	if opts.Posts {
		for i := range wb.Posts {
			p := &wb.Posts[i]
			if p.Status == "published" || p.Status == "already published" || p.Status == "scheduled" || p.Status == "already scheduled" || p.Status == "queued" {
				logEvt(sheetPosts, p.RowID, "skipped", "already "+strings.TrimPrefix(p.Status, "already "))
				continue
			}
			if p.RowID != "" {
				if existingID := r.vault.GetPostID(prof.Name, p.RowID); existingID != "" {
					if !opts.DryRun {
						p.PostID = existingID
						p.Status = "already published"
						p.LastError = ""
					}
					logEvt(sheetPosts, p.RowID, "skipped", fmt.Sprintf("already published (post %s)", existingID))
					continue
				}
				if existingSchedID := r.vault.GetScheduledPostID(prof.Name, p.RowID); existingSchedID != "" {
					if !opts.DryRun {
						p.ScheduledID = existingSchedID
						p.Status = "already scheduled"
						p.LastError = ""
					}
					logEvt(sheetPosts, p.RowID, "skipped", fmt.Sprintf("already scheduled (scheduled %s)", existingSchedID))
					continue
				}
			}
			if opts.DryRun {
				logEvt(sheetPosts, p.RowID, "info", fmt.Sprintf("would process %s post by %s (mode=%s)", p.PostType, p.AccountKey, p.Mode))
				continue
			}
			if ctx.Err() != nil {
				return
			}
			if hitCap(sheetPosts, p.RowID) {
				return
			}
			status, msg, err := r.syncPost(ctx, prof, p, mediaRoot)
			if err != nil {
				rows++
				p.Status = "error"
				p.LastError = err.Error()
				logEvt(sheetPosts, p.RowID, "error", err.Error())
			} else {
				p.Status = status
				p.LastError = ""
				evtStatus := status
				if status == "already published" || status == "already scheduled" {
					evtStatus = "skipped"
				} else {
					rows++
				}
				logEvt(sheetPosts, p.RowID, evtStatus, msg)
			}
			r.pace(prof)
		}
	}

	// 5. Articles
	if opts.Articles {
		for i := range wb.Articles {
			a := &wb.Articles[i]
			if a.Status == "published" || a.Status == "already published" || a.Status == "queued" {
				logEvt(sheetArticles, a.RowID, "skipped", "already "+strings.TrimPrefix(a.Status, "already "))
				continue
			}
			if a.RowID != "" {
				if existingArtID := r.vault.GetArticleID(prof.Name, a.RowID); existingArtID != "" {
					if !opts.DryRun {
						a.ArticleID = existingArtID
						if pid := r.vault.GetPostID(prof.Name, a.RowID); pid != "" {
							a.PostID = pid
						}
						a.Status = "already published"
						a.LastError = ""
					}
					logEvt(sheetArticles, a.RowID, "skipped", fmt.Sprintf("already published (article %s)", existingArtID))
					continue
				}
			}
			if opts.DryRun {
				logEvt(sheetArticles, a.RowID, "info", fmt.Sprintf("would publish article %q by %s", a.Title, a.AccountKey))
				continue
			}
			if ctx.Err() != nil {
				return
			}
			if hitCap(sheetArticles, a.RowID) {
				return
			}
			status, msg, err := r.syncArticle(ctx, prof, a, mediaRoot)
			if err != nil {
				rows++
				a.Status = "error"
				a.LastError = err.Error()
				logEvt(sheetArticles, a.RowID, "error", err.Error())
			} else {
				a.Status = status
				a.LastError = ""
				evtStatus := status
				if status == "already published" {
					evtStatus = "skipped"
				} else {
					rows++
				}
				logEvt(sheetArticles, a.RowID, evtStatus, msg)
			}
			r.pace(prof)
		}
	}

	// 6. Interactions
	if opts.Interactions {
		for i := range wb.Interactions {
			in := &wb.Interactions[i]
			if in.Status == "done" || in.Status == "queued" {
				logEvt(sheetInteractions, in.RowID, "skipped", "already "+in.Status)
				continue
			}
			if opts.DryRun {
				logEvt(sheetInteractions, in.RowID, "info", fmt.Sprintf("would run %s by %s -> %s", in.Action, in.ActorKey, in.TargetKeyOrID))
				continue
			}
			if ctx.Err() != nil {
				return
			}
			if hitCap(sheetInteractions, in.RowID) {
				return
			}
			rows++
			if in.DelayMins > 0 {
				due := time.Now().UTC().Add(time.Duration(in.DelayMins) * time.Minute)
				cp := *in
				item, err := r.queue.Enqueue(QueueItem{
					Env:          prof.Name,
					Kind:         "interaction",
					AccountKey:   in.ActorKey,
					SourceRowID:  in.RowID,
					Summary:      fmt.Sprintf("%s -> %s", in.Action, in.TargetKeyOrID),
					DueAt:        due,
					InteractData: &cp,
				})
				if err != nil {
					in.Status = "error"
					in.LastError = err.Error()
					logEvt(sheetInteractions, in.RowID, "error", err.Error())
				} else {
					in.Status = "queued"
					evtStatus := "queued"
					if item.Status == "done" {
						in.Status, evtStatus = "done", "skipped"
					}
					logEvt(sheetInteractions, in.RowID, evtStatus, "queued for "+queuedTime(item, due))
				}
				continue
			}
			if err := r.executeInteraction(ctx, prof, in); err != nil {
				in.Status = "error"
				in.LastError = err.Error()
				logEvt(sheetInteractions, in.RowID, "error", err.Error())
			} else {
				in.Status = "done"
				in.ExecutedAt = time.Now().UTC().Format(time.RFC3339)
				in.LastError = ""
				logEvt(sheetInteractions, in.RowID, "ok", fmt.Sprintf("%s -> %s", in.Action, in.TargetKeyOrID))
			}
			r.pace(prof)
		}
	}
}

func (r *Runner) syncAccount(ctx context.Context, prof EnvProfile, a *AccountRow, mediaRoot string, overwriteProfile bool) (profileKept bool, err error) {
	acc, err := r.auth.EnsureFirebaseUser(ctx, prof, *a)
	if err != nil {
		return false, err
	}
	a.UID = acc.UID

	pc, err := r.auth.ClientFor(ctx, prof, a.AccountKey)
	if err != nil {
		return false, err
	}

	// CreateProfile is idempotent by uid.
	cpResp, err := pc.Identity.CreateProfile(ctx, connect.NewRequest(&identityv1.CreateProfileRequest{
		IdempotencyKey: deterministicIdempotencyKey(prof.Name, "create_profile", a.AccountKey),
		Handle:         a.Handle,
		DisplayName:    a.DisplayName,
	}))
	if err != nil {
		return false, fmt.Errorf("CreateProfile @%s: %w", a.Handle, err)
	}
	if cpResp.Msg.Profile != nil && cpResp.Msg.Profile.PublicId != "" {
		acc.PublicID = cpResp.Msg.Profile.PublicId
		_ = r.vault.UpsertAccount(prof.Name, acc)
	}

	// An account whose profile was already filled is the founder's, used daily in the app: its profile is theirs to
	// edit there. Only an account this sync created (or whose first sync failed before its profile) gets the sheet's.
	if !acc.ProfilePending && !overwriteProfile {
		return true, nil
	}

	// Optional profile updates (bio, location, website, avatar).
	upd := &identityv1.UpdateProfileRequest{
		IdempotencyKey: deterministicIdempotencyKey(prof.Name, "update_profile", a.AccountKey+"|"+a.Bio+"|"+a.Location+"|"+a.Website+"|"+a.AvatarFile),
	}
	dirty := false
	if a.Bio != "" {
		bio := a.Bio
		upd.Bio = &bio
		dirty = true
	}
	if a.Location != "" {
		loc := a.Location
		upd.Location = &loc
		dirty = true
	}
	if a.Website != "" {
		web := a.Website
		upd.Website = &web
		dirty = true
	}
	if a.AvatarFile != "" {
		avatarPath, err := resolveMediaPath(mediaRoot, a.AvatarFile)
		if err != nil {
			return false, fmt.Errorf("avatar: %w", err)
		}
		mediaID, err := UploadLocalMedia(ctx, pc, mediav1.MediaPurpose_MEDIA_PURPOSE_AVATAR,
			avatarPath,
			deterministicIdempotencyKey(prof.Name, "avatar", a.AccountKey+"|"+a.AvatarFile))
		if err != nil {
			return false, fmt.Errorf("upload avatar: %w", err)
		}
		upd.AvatarMediaId = &mediaID
		dirty = true
	}
	if dirty {
		_, err := pc.Identity.UpdateProfile(ctx, connect.NewRequest(upd))
		if profileExtrasOff(err) {
			// Location and website are turned off there: write the rest. Under its own key, since this is another request.
			upd.IdempotencyKey = deterministicIdempotencyKey(prof.Name, "update_profile_basic", a.AccountKey+"|"+a.Bio+"|"+a.AvatarFile)
			upd.Location, upd.Website = nil, nil
			err = nil
			if upd.Bio != nil || upd.AvatarMediaId != nil {
				_, err = pc.Identity.UpdateProfile(ctx, connect.NewRequest(upd))
			}
		}
		if err != nil {
			return false, fmt.Errorf("UpdateProfile @%s: %w", a.Handle, err)
		}
	}
	if acc.ProfilePending {
		// Filled: from now on the profile is the founder's. Read again so the token saved by ClientFor is kept.
		if cur, ok := r.vault.GetAccount(prof.Name, a.AccountKey); ok {
			cur.ProfilePending = false
			if err := r.vault.UpsertAccount(prof.Name, cur); err != nil {
				return false, err
			}
		}
	}
	return false, nil
}

// profileExtrasOff reports the API's refusal of a location or website where FEATURE_PROFILE_EXTRAS is off.
func profileExtrasOff(err error) bool {
	var cerr *connect.Error
	return errors.As(err, &cerr) && apierr.ReasonOf(cerr) == "FEATURE_DISABLED" && apierrFeatureOf(cerr) == "profile_extras"
}

func (r *Runner) syncCommunity(ctx context.Context, prof EnvProfile, c *CommunityRow, mediaRoot string) error {
	ownerClient, err := r.auth.ClientFor(ctx, prof, c.OwnerKey)
	if err != nil {
		return err
	}

	commID := c.CommunityID
	if commID == "" {
		commID = r.vault.GetCommunityID(prof.Name, c.CommunityKey)
	}

	if commID == "" {
		var rules []*communitiesv1.CommunityRule
		for _, line := range strings.Split(strings.ReplaceAll(c.RulesRaw, "\r\n", "\n"), "\n") {
			line = strings.TrimSpace(line)
			if line == "" {
				continue
			}
			parts := strings.SplitN(line, "|", 2)
			title := strings.TrimSpace(parts[0])
			body := ""
			if len(parts) == 2 {
				body = strings.TrimSpace(parts[1])
			}
			rules = append(rules, &communitiesv1.CommunityRule{Title: title, Text: body})
		}
		vis := communitiesv1.CommunityVisibility_COMMUNITY_VISIBILITY_PUBLIC
		if strings.EqualFold(c.Visibility, "PRIVATE") {
			vis = communitiesv1.CommunityVisibility_COMMUNITY_VISIBILITY_PRIVATE
		}
		resp, err := ownerClient.Communities.CreateCommunity(ctx, connect.NewRequest(&communitiesv1.CreateCommunityRequest{
			IdempotencyKey: deterministicIdempotencyKey(prof.Name, "create_community", c.CommunityKey),
			Name:           c.Name,
			Description:    c.Description,
			Rules:          rules,
			Visibility:     vis,
		}))
		if err != nil {
			return fmt.Errorf("CreateCommunity %q: %w", c.Name, err)
		}
		commID = resp.Msg.Community.CommunityId
		_ = r.vault.SetCommunityID(prof.Name, c.CommunityKey, commID)
	}
	c.CommunityID = commID

	if strings.TrimSpace(c.AvatarFile) != "" {
		avatarPath, err := resolveMediaPath(mediaRoot, c.AvatarFile)
		if err != nil {
			_ = r.vault.SetCommunitySyncHash(prof.Name, c.CommunityKey, "")
			return fmt.Errorf("community avatar: %w", err)
		}
		mediaID, err := UploadLocalMedia(ctx, ownerClient, mediav1.MediaPurpose_MEDIA_PURPOSE_COMMUNITY_AVATAR,
			avatarPath,
			deterministicIdempotencyKey(prof.Name, "comm_avatar", c.CommunityKey+"|"+c.AvatarFile))
		if err != nil {
			_ = r.vault.SetCommunitySyncHash(prof.Name, c.CommunityKey, "")
			return fmt.Errorf("upload community avatar: %w", err)
		}
		_, err = ownerClient.Communities.UpdateCommunity(ctx, connect.NewRequest(&communitiesv1.UpdateCommunityRequest{
			IdempotencyKey: deterministicIdempotencyKey(prof.Name, "comm_upd_avatar", c.CommunityKey+"|"+mediaID),
			CommunityId:    commID,
			AvatarMediaId:  &mediaID,
		}))
		if err != nil {
			_ = r.vault.SetCommunitySyncHash(prof.Name, c.CommunityKey, "")
			return fmt.Errorf("UpdateCommunity avatar: %w", err)
		}
	}

	var issues []string
	joinFailed := map[string]bool{}
	ownerKey := strings.TrimSpace(c.OwnerKey)

	// Join all listed members & moderators.
	allMembers := make([]string, 0, len(c.MemberKeys)+len(c.ModeratorKeys))
	allMembers = append(allMembers, c.MemberKeys...)
	allMembers = append(allMembers, c.ModeratorKeys...)
	seen := map[string]bool{ownerKey: true}
	for _, rawMK := range allMembers {
		mk := strings.TrimSpace(rawMK)
		if mk == "" || seen[mk] {
			continue
		}
		seen[mk] = true
		acc, ok := r.vault.GetAccount(prof.Name, mk)
		if !ok || acc.UID == "" {
			joinFailed[mk] = true
			issues = append(issues, fmt.Sprintf("member %s skipped (account not provisioned yet)", mk))
			continue
		}
		mc, err := r.auth.ClientFor(ctx, prof, mk)
		if err != nil {
			joinFailed[mk] = true
			issues = append(issues, fmt.Sprintf("member %s auth failed (%v)", mk, err))
			continue
		}
		if _, err := mc.Communities.JoinCommunity(ctx, connect.NewRequest(&communitiesv1.JoinCommunityRequest{
			IdempotencyKey: deterministicIdempotencyKey(prof.Name, "join_comm", c.CommunityKey+"|"+mk),
			CommunityId:    commID,
		})); err != nil {
			joinFailed[mk] = true
			issues = append(issues, fmt.Sprintf("JoinCommunity %s failed (%v)", mk, err))
		}
	}

	// Appoint moderators.
	seenMods := map[string]bool{ownerKey: true}
	for _, rawModKey := range c.ModeratorKeys {
		modKey := strings.TrimSpace(rawModKey)
		if modKey == "" || seenMods[modKey] {
			continue
		}
		seenMods[modKey] = true
		if joinFailed[modKey] {
			continue
		}
		modAcc, ok := r.vault.GetAccount(prof.Name, modKey)
		if !ok || modAcc.UID == "" {
			issues = append(issues, fmt.Sprintf("moderator %s skipped (account not provisioned yet)", modKey))
			continue
		}
		targetID := modAcc.UID
		if modAcc.PublicID != "" {
			targetID = modAcc.PublicID
		}
		if _, err := ownerClient.Communities.SetMemberRole(ctx, connect.NewRequest(&communitiesv1.SetMemberRoleRequest{
			IdempotencyKey: deterministicIdempotencyKey(prof.Name, "mod_comm", c.CommunityKey+"|"+modKey),
			CommunityId:    commID,
			UserId:         targetID,
			Action:         communitiesv1.MemberRoleAction_MEMBER_ROLE_ACTION_MAKE_MODERATOR,
		})); err != nil {
			issues = append(issues, fmt.Sprintf("SetMemberRole %s failed (%v)", modKey, err))
		}
	}

	if len(issues) > 0 {
		_ = r.vault.SetCommunitySyncHash(prof.Name, c.CommunityKey, "")
		return fmt.Errorf("community %q (id=%s) incomplete — will retry on next sync: %s", c.Name, commID, strings.Join(issues, "; "))
	}
	_ = r.vault.SetCommunitySyncHash(prof.Name, c.CommunityKey, communityRowHash(c))
	return nil
}

func (r *Runner) syncList(ctx context.Context, prof EnvProfile, l *ListRow) error {
	ownerClient, err := r.auth.ClientFor(ctx, prof, l.OwnerKey)
	if err != nil {
		return err
	}
	listID := l.ListID
	if listID == "" {
		listID = r.vault.GetListID(prof.Name, l.ListKey)
	}
	if listID == "" {
		isPriv := l.IsPrivate
		resp, err := ownerClient.Lists.CreateList(ctx, connect.NewRequest(&listsv1.CreateListRequest{
			IdempotencyKey: deterministicIdempotencyKey(prof.Name, "create_list", l.ListKey),
			Name:           l.Name,
			Description:    l.Description,
			IsPrivate:      &isPriv,
		}))
		if err != nil {
			return fmt.Errorf("CreateList %q: %w", l.Name, err)
		}
		listID = resp.Msg.List.ListId
		_ = r.vault.SetListID(prof.Name, l.ListKey, listID)
	}
	l.ListID = listID

	var issues []string
	seen := map[string]bool{}
	for _, rawMK := range l.MemberKeys {
		mk := strings.TrimSpace(rawMK)
		if mk == "" || seen[mk] {
			continue
		}
		seen[mk] = true
		acc, ok := r.vault.GetAccount(prof.Name, mk)
		if !ok || acc.UID == "" {
			issues = append(issues, fmt.Sprintf("member %s skipped (account not provisioned yet)", mk))
			continue
		}
		targetID := acc.UID
		if acc.PublicID != "" {
			targetID = acc.PublicID
		}
		if _, err := ownerClient.Lists.AddListMember(ctx, connect.NewRequest(&listsv1.AddListMemberRequest{
			IdempotencyKey: deterministicIdempotencyKey(prof.Name, "list_member", l.ListKey+"|"+mk),
			ListId:         listID,
			UserId:         targetID,
		})); err != nil {
			issues = append(issues, fmt.Sprintf("AddListMember %s failed (%v)", mk, err))
		}
	}
	if len(issues) > 0 {
		_ = r.vault.SetListSyncHash(prof.Name, l.ListKey, "")
		return fmt.Errorf("list %q (id=%s) incomplete — will retry on next sync: %s", l.Name, listID, strings.Join(issues, "; "))
	}
	_ = r.vault.SetListSyncHash(prof.Name, l.ListKey, listRowHash(l))
	return nil
}

// maxNativeScheduleMedia mirrors backend/internal/posts's validateMedia photo cap (up to 20 photos or 1 MP4 video).
const maxNativeScheduleMedia = 20

// postHasGIF reports whether p carries a GIF (by post_type, Quick Composer flag, or .gif file extension).
// Native SchedulePost rejects GIFs (ErrGifNotSchedulable), so GIF posts route to the local drip queue instead.
func postHasGIF(p *PostRow) bool {
	if strings.EqualFold(p.PostType, "gif") || p.HasGIF {
		return true
	}
	for _, f := range p.MediaFiles {
		if strings.EqualFold(filepath.Ext(strings.TrimSpace(f)), ".gif") {
			return true
		}
	}
	return false
}

// canUseNativeSchedulePost reports whether Dzeroth's server-side SchedulePost RPC accepts p for due:
// root text, up to 20 photos, or MP4 video within [now+3m, now+60d-1h]; NOT GIFs, polls, replies, quotes, or communities.
func canUseNativeSchedulePost(p *PostRow, due, now time.Time) bool {
	return p.Mode != "local_drip" &&
		p.CommunityKey == "" &&
		p.PostType != "poll" &&
		p.PostType != "reply" &&
		p.PostType != "quote" &&
		!postHasGIF(p) &&
		len(p.MediaFiles) <= maxNativeScheduleMedia &&
		len(p.MediaIDs) <= maxNativeScheduleMedia &&
		due.After(now.Add(nativeScheduleMinLead)) &&
		due.Before(now.Add(nativeScheduleHorizon))
}

// apierrFeatureOf returns the "feature" metadata field carried on an ErrorDetail, if any.
func apierrFeatureOf(err *connect.Error) string {
	if err == nil {
		return ""
	}
	for _, d := range err.Details() {
		v, derr := d.Value()
		if derr != nil {
			continue
		}
		if detail, ok := v.(*commonv1.ErrorDetail); ok {
			return detail.GetMetadata()["feature"]
		}
	}
	return ""
}

// nativeScheduleFallbackReason returns a human-readable reason when a SchedulePost error should gracefully
// fall back to the local drip queue (FEATURE_DISABLED or SUBSCRIPTION_REQUIRED for scheduled_posts, LIMIT_REACHED, or
// server GIF rejection).
func nativeScheduleFallbackReason(err error) string {
	var cerr *connect.Error
	if !errors.As(err, &cerr) {
		return ""
	}
	switch apierr.ReasonOf(cerr) {
	case "FEATURE_DISABLED":
		// Only fall back when scheduled_posts itself is disabled; other disabled flags
		// (e.g. "media", "posts", "reply_audience", "content_disclosure", "content_labels")
		// would fail in the local drip queue too and should surface as errors immediately.
		if apierrFeatureOf(cerr) == "scheduled_posts" {
			return "server scheduled_posts feature disabled"
		}
	case "SUBSCRIPTION_REQUIRED":
		// Scheduling is a Plus ability and starter accounts are Free; the local queue publishes through CreatePost.
		if apierrFeatureOf(cerr) == "scheduled_posts" {
			return "scheduling needs Plus"
		}
	case "LIMIT_REACHED":
		return "server scheduled-post limit reached"
	case "VALIDATION":
		if strings.Contains(strings.ToLower(cerr.Message()), "gif") {
			return "GIF cannot be natively scheduled"
		}
	}
	if cerr.Code() == connect.CodeInvalidArgument && strings.Contains(strings.ToLower(cerr.Message()), "gif") {
		return "GIF cannot be natively scheduled"
	}
	return ""
}

func (r *Runner) syncPost(ctx context.Context, prof EnvProfile, p *PostRow, mediaRoot string) (string, string, error) {
	if p.RowID != "" {
		if existingID := r.vault.GetPostID(prof.Name, p.RowID); existingID != "" {
			p.PostID = existingID
			return "already published", fmt.Sprintf("already published (post %s)", existingID), nil
		}
		if existingSchedID := r.vault.GetScheduledPostID(prof.Name, p.RowID); existingSchedID != "" {
			p.ScheduledID = existingSchedID
			return "already scheduled", fmt.Sprintf("already scheduled (scheduled %s)", existingSchedID), nil
		}
	}

	// Decide whether to publish immediately, use native SchedulePost, or enqueue into the local drip queue.
	if p.ScheduledAt != "" && p.Mode != "now" {
		due, err := parseScheduleTime(p.ScheduledAt)
		if err != nil {
			return "", "", wrapValidationError(err)
		}
		now := time.Now()
		fallbackReason := ""
		if canUseNativeSchedulePost(p, due, now) {
			schedID, err := r.schedulePostNative(ctx, prof, p, mediaRoot, due)
			if err == nil {
				p.ScheduledID = schedID
				return "scheduled", fmt.Sprintf("native SchedulePost %s for %s", schedID, due.Format(time.RFC3339)), nil
			}
			fallbackReason = nativeScheduleFallbackReason(err)
			if fallbackReason == "" {
				return "", "", err
			}
		}

		if due.After(now) {
			var mediaUploadedAt *time.Time
			if len(p.MediaIDs) > 0 {
				uploaded := now.UTC()
				if p.MediaUploadedAt != nil && !p.MediaUploadedAt.IsZero() {
					uploaded = p.MediaUploadedAt.UTC()
				}
				if due.After(uploaded.Add(maxPreUploadedQueueDelay)) {
					return "", "", wrapValidationError(errPreUploadedTooFar)
				}
				mediaUploadedAt = &uploaded
			}
			cp := *p
			item, err := r.queue.Enqueue(QueueItem{
				Env:             prof.Name,
				Kind:            "post",
				AccountKey:      p.AccountKey,
				SourceRowID:     p.RowID,
				Summary:         truncateSummary(p.Text, 64),
				DueAt:           due,
				MediaUploadedAt: mediaUploadedAt,
				PostPayload:     &cp,
			})
			if err != nil {
				return "", "", err
			}
			msg := fmt.Sprintf("local drip queue %s for %s", item.ID, queuedTime(item, due))
			if fallbackReason != "" {
				msg += fmt.Sprintf(" (fallback: %s)", fallbackReason)
			}
			return "queued", msg, nil
		}
	}

	postID, err := r.publishPostNow(ctx, prof, p, mediaRoot, nil)
	if err != nil {
		return "", "", err
	}
	p.PostID = postID
	p.PublishedAt = time.Now().UTC().Format(time.RFC3339)
	return "published", fmt.Sprintf("published post %s", postID), nil
}

// queuedTime is when item runs. A row already in the queue keeps its first time, so the text says so when due is another one.
func queuedTime(item QueueItem, due time.Time) string {
	at := item.DueAt.Format(time.RFC3339)
	switch {
	case item.Status == "done":
		return at + " (already done)"
	case !item.DueAt.Equal(due):
		return at + " (already queued; cancel it in the Drip Queue to give it another time)"
	}
	return at
}

func (r *Runner) schedulePostNative(ctx context.Context, prof EnvProfile, p *PostRow, mediaRoot string, publishAt time.Time) (string, error) {
	if p.RowID != "" {
		if existingID := r.vault.GetPostID(prof.Name, p.RowID); existingID != "" {
			return "", fmt.Errorf("row %s is already published (post %s)", p.RowID, existingID)
		}
		if existingSchedID := r.vault.GetScheduledPostID(prof.Name, p.RowID); existingSchedID != "" {
			return existingSchedID, nil
		}
	}
	pc, err := r.auth.ClientFor(ctx, prof, p.AccountKey)
	if err != nil {
		return "", err
	}
	mediaIDs := p.MediaIDs
	if len(mediaIDs) == 0 {
		mediaIDs, err = r.uploadPostMediaFiles(ctx, prof, pc, p.RowID, p.MediaFiles, mediaRoot)
		if err != nil {
			return "", err
		}
	}
	resp, err := pc.Posts.SchedulePost(ctx, connect.NewRequest(&postsv1.SchedulePostRequest{
		IdempotencyKey: deterministicIdempotencyKey(prof.Name, "sched_post", p.RowID),
		Text:           p.Text,
		MediaIds:       mediaIDs,
		MediaAltTexts:  alignAltTexts(mediaIDs, p.AltTexts),
		PublishAt:      timestamppb.New(publishAt),
	}))
	if err != nil {
		return "", fmt.Errorf("SchedulePost %s: %w", p.RowID, err)
	}
	schedID := resp.Msg.ScheduledPost.ScheduledId
	if p.RowID != "" && schedID != "" {
		_ = r.vault.SetScheduledPostID(prof.Name, p.RowID, schedID)
	}
	return schedID, nil
}

// publishPostNow publishes a post immediately; preUploadedMediaIDs is optional (used by Quick Composer browser uploads).
func (r *Runner) publishPostNow(ctx context.Context, prof EnvProfile, p *PostRow, mediaRoot string, preUploadedMediaIDs []string) (string, error) {
	if p.RowID != "" {
		if existingID := r.vault.GetPostID(prof.Name, p.RowID); existingID != "" {
			return existingID, nil
		}
		if existingSchedID := r.vault.GetScheduledPostID(prof.Name, p.RowID); existingSchedID != "" {
			return "", fmt.Errorf("row %s is already scheduled natively (scheduled %s)", p.RowID, existingSchedID)
		}
	}
	pc, err := r.auth.ClientFor(ctx, prof, p.AccountKey)
	if err != nil {
		return "", err
	}
	mediaIDs := preUploadedMediaIDs
	if len(mediaIDs) == 0 {
		mediaIDs = p.MediaIDs
	}
	if len(mediaIDs) == 0 && len(p.MediaFiles) > 0 {
		mediaIDs, err = r.uploadPostMediaFiles(ctx, prof, pc, p.RowID, p.MediaFiles, mediaRoot)
		if err != nil {
			return "", err
		}
	}

	req := &postsv1.CreatePostRequest{
		IdempotencyKey: deterministicIdempotencyKey(prof.Name, "create_post", p.RowID),
		Text:           p.Text,
		MediaIds:       mediaIDs,
		MediaAltTexts:  alignAltTexts(mediaIDs, p.AltTexts),
	}

	if p.CommunityKey != "" {
		cid := p.CommunityKey
		if len(cid) != 19 {
			cid = r.vault.GetCommunityID(prof.Name, p.CommunityKey)
		}
		if cid == "" {
			return "", wrapValidationError(fmt.Errorf("community %q not found in vault (sync Communities first)", p.CommunityKey))
		}
		req.CommunityId = cid
	}
	if p.PostType == "poll" && len(p.PollChoices) >= 2 {
		dur := p.PollDurationMins
		if dur < 5 {
			dur = 1440
		}
		req.Poll = &postsv1.PollDraft{
			Choices:         p.PollChoices,
			DurationMinutes: dur,
		}
	}
	if p.PostType == "reply" && p.ParentRowID != "" {
		pid := p.ParentRowID
		if len(pid) != 19 {
			pid = r.vault.GetPostID(prof.Name, p.ParentRowID)
		}
		if pid == "" {
			return "", wrapValidationError(fmt.Errorf("parent post %q not found in vault", p.ParentRowID))
		}
		req.ReplyToPostId = pid
	}
	if p.PostType == "quote" && p.ParentRowID != "" {
		pid := p.ParentRowID
		if len(pid) != 19 {
			pid = r.vault.GetPostID(prof.Name, p.ParentRowID)
		}
		if pid == "" {
			return "", wrapValidationError(fmt.Errorf("quoted post %q not found in vault", p.ParentRowID))
		}
		req.QuoteOfPostId = pid
	}

	resp, err := pc.Posts.CreatePost(ctx, connect.NewRequest(req))
	if err != nil {
		return "", fmt.Errorf("CreatePost %s: %w", p.RowID, err)
	}
	postID := resp.Msg.Post.Post.PostId
	_ = r.vault.SetPostID(prof.Name, p.RowID, postID)
	return postID, nil
}

func (r *Runner) uploadPostMediaFiles(ctx context.Context, prof EnvProfile, pc *PersonaClient, rowID string, files []string, mediaRoot string) ([]string, error) {
	var ids []string
	for idx, mf := range files {
		fullPath, err := resolveMediaPath(mediaRoot, mf)
		if err != nil {
			return nil, fmt.Errorf("media %q: %w", mf, err)
		}
		id, err := UploadLocalMedia(ctx, pc, mediav1.MediaPurpose_MEDIA_PURPOSE_POST, fullPath,
			deterministicIdempotencyKey(prof.Name, "post_media", fmt.Sprintf("%s|%d|%s", rowID, idx, mf)))
		if err != nil {
			return nil, fmt.Errorf("upload media %q: %w", mf, err)
		}
		ids = append(ids, id)
	}
	return ids, nil
}

func (r *Runner) syncArticle(ctx context.Context, prof EnvProfile, a *ArticleRow, mediaRoot string) (string, string, error) {
	if a.RowID != "" {
		if existingArtID := r.vault.GetArticleID(prof.Name, a.RowID); existingArtID != "" {
			a.ArticleID = existingArtID
			if pid := r.vault.GetPostID(prof.Name, a.RowID); pid != "" {
				a.PostID = pid
			}
			return "already published", fmt.Sprintf("already published (article %s)", existingArtID), nil
		}
	}
	if a.ScheduledAt != "" {
		due, err := parseScheduleTime(a.ScheduledAt)
		if err != nil {
			return "", "", wrapValidationError(err)
		}
		now := time.Now()
		if due.After(now) {
			var mediaUploadedAt *time.Time
			if a.CoverMediaID != "" {
				uploaded := now.UTC()
				if a.CoverUploadedAt != nil && !a.CoverUploadedAt.IsZero() {
					uploaded = a.CoverUploadedAt.UTC()
				}
				if due.After(uploaded.Add(maxPreUploadedQueueDelay)) {
					return "", "", wrapValidationError(errPreUploadedTooFar)
				}
				mediaUploadedAt = &uploaded
			}
			cp := *a
			item, err := r.queue.Enqueue(QueueItem{
				Env:             prof.Name,
				Kind:            "article",
				AccountKey:      a.AccountKey,
				SourceRowID:     a.RowID,
				Summary:         truncateSummary(a.Title, 64),
				DueAt:           due,
				MediaUploadedAt: mediaUploadedAt,
				ArticleData:     &cp,
			})
			if err != nil {
				return "", "", err
			}
			return "queued", fmt.Sprintf("article queued %s for %s", item.ID, queuedTime(item, due)), nil
		}
	}
	artID, postID, err := r.publishArticleNow(ctx, prof, a, mediaRoot, "")
	if err != nil {
		return "", "", err
	}
	a.ArticleID = artID
	a.PostID = postID
	a.PublishedAt = time.Now().UTC().Format(time.RFC3339)
	return "published", fmt.Sprintf("published article %s (post %s)", artID, postID), nil
}

func (r *Runner) publishArticleNow(ctx context.Context, prof EnvProfile, a *ArticleRow, mediaRoot, preUploadedCoverID string) (string, string, error) {
	if a.RowID != "" {
		if existingArtID := r.vault.GetArticleID(prof.Name, a.RowID); existingArtID != "" {
			return existingArtID, r.vault.GetPostID(prof.Name, a.RowID), nil
		}
	}
	pc, err := r.auth.ClientFor(ctx, prof, a.AccountKey)
	if err != nil {
		return "", "", err
	}

	mdSource := a.BodyMarkdown
	if strings.HasSuffix(strings.ToLower(strings.TrimSpace(mdSource)), ".md") && !strings.Contains(mdSource, "\n") {
		mdPath, err := resolveMediaPath(mediaRoot, mdSource)
		if err != nil {
			return "", "", fmt.Errorf("markdown file: %w", err)
		}
		raw, err := os.ReadFile(mdPath)
		if err != nil {
			return "", "", fmt.Errorf("read markdown file %q: %w", mdPath, err)
		}
		mdSource = string(raw)
	}

	imgIdx := 0
	bodyJSON, err := MarkdownToArticleBodyJSON(mdSource, func(src string) (string, error) {
		// If already a valid media ID (16-64 chars, no path separators), use it directly.
		if !strings.ContainsAny(src, `/\.`) && len(src) >= 16 && len(src) <= 64 {
			return src, nil
		}
		imgIdx++
		fullPath, err := resolveMediaPath(mediaRoot, src)
		if err != nil {
			return "", fmt.Errorf("article image: %w", err)
		}
		return UploadLocalMedia(ctx, pc, mediav1.MediaPurpose_MEDIA_PURPOSE_POST, fullPath,
			deterministicIdempotencyKey(prof.Name, "art_img", fmt.Sprintf("%s|%d|%s", a.RowID, imgIdx, filepath.Base(src))))
	})
	if err != nil {
		return "", "", fmt.Errorf("convert article markdown: %w", err)
	}

	coverID := preUploadedCoverID
	if coverID == "" {
		coverID = a.CoverMediaID
	}
	if coverID == "" && a.CoverFile != "" {
		coverPath, perr := resolveMediaPath(mediaRoot, a.CoverFile)
		if perr != nil {
			return "", "", fmt.Errorf("article cover: %w", perr)
		}
		coverID, err = UploadLocalMedia(ctx, pc, mediav1.MediaPurpose_MEDIA_PURPOSE_POST,
			coverPath,
			deterministicIdempotencyKey(prof.Name, "art_cover", a.RowID+"|"+a.CoverFile))
		if err != nil {
			return "", "", fmt.Errorf("upload article cover: %w", err)
		}
	}

	// ArticleService.SaveArticle requires a client-generated ArticleId matching ^[A-Za-z0-9_-]{16,64}$.
	articleID := deterministicArticleID(prof.Name, a.RowID)
	draft := &articlesv1.Article{
		ArticleId:    articleID,
		Title:        a.Title,
		BodyJson:     bodyJSON,
		CoverMediaId: coverID,
	}
	saveResp, err := pc.Articles.SaveArticle(ctx, connect.NewRequest(&articlesv1.SaveArticleRequest{
		Article:          draft,
		ExpectedRevision: 0,
	}))
	var saved *articlesv1.Article
	if err != nil {
		// If a prior attempt already saved this deterministic draft (or published it before the vault wrote),
		// recover via GetArticle instead of creating a second article.
		if code := connect.CodeOf(err); code == connect.CodeFailedPrecondition || code == connect.CodeAborted {
			if getResp, gerr := pc.Articles.GetArticle(ctx, connect.NewRequest(&articlesv1.GetArticleRequest{ArticleId: articleID})); gerr == nil && getResp.Msg.GetArticle() != nil {
				existing := getResp.Msg.GetArticle()
				if existing.GetPostId() != "" {
					_ = r.vault.SetArticleID(prof.Name, a.RowID, existing.GetArticleId())
					_ = r.vault.SetPostID(prof.Name, a.RowID, existing.GetPostId())
					return existing.GetArticleId(), existing.GetPostId(), nil
				}
				retryResp, rerr := pc.Articles.SaveArticle(ctx, connect.NewRequest(&articlesv1.SaveArticleRequest{
					Article:          draft,
					ExpectedRevision: existing.GetRevision(),
				}))
				if rerr != nil {
					if isArticlePublishLockedError(rerr) {
						// Publication is already frozen/in progress for this deterministic articleID;
						// proceed to idempotent PublishArticle with the same key rather than failing early.
						saved = existing
					} else {
						return "", "", fmt.Errorf("SaveArticle %s: %w", a.RowID, rerr)
					}
				} else {
					saved = retryResp.Msg.Article
				}
			} else {
				return "", "", fmt.Errorf("SaveArticle %s: %w", a.RowID, err)
			}
		} else {
			return "", "", fmt.Errorf("SaveArticle %s: %w", a.RowID, err)
		}
	} else {
		saved = saveResp.Msg.Article
	}

	pubResp, err := pc.Articles.PublishArticle(ctx, connect.NewRequest(&articlesv1.PublishArticleRequest{
		ArticleId:        saved.ArticleId,
		ExpectedRevision: saved.Revision,
		IdempotencyKey:   deterministicIdempotencyKey(prof.Name, "pub_art", a.RowID),
		Caption:          a.Caption,
	}))
	if err != nil {
		return "", "", fmt.Errorf("PublishArticle %s: %w", a.RowID, err)
	}
	artID := pubResp.Msg.Article.ArticleId
	postID := ""
	if pubResp.Msg.Post != nil && pubResp.Msg.Post.Post != nil {
		postID = pubResp.Msg.Post.Post.PostId
	}
	_ = r.vault.SetArticleID(prof.Name, a.RowID, artID)
	if postID != "" {
		_ = r.vault.SetPostID(prof.Name, a.RowID, postID)
	}
	return artID, postID, nil
}

func (r *Runner) executeInteraction(ctx context.Context, prof EnvProfile, in *InteractionRow) error {
	pc, err := r.auth.ClientFor(ctx, prof, in.ActorKey)
	if err != nil {
		return err
	}
	key := deterministicIdempotencyKey(prof.Name, "interact", in.RowID)

	switch in.Action {
	case "follow":
		targetID := in.TargetKeyOrID
		if acc, ok := r.vault.GetAccount(prof.Name, in.TargetKeyOrID); ok {
			if acc.PublicID != "" {
				targetID = acc.PublicID
			} else if acc.UID != "" {
				targetID = acc.UID
			}
		}
		_, err = pc.Graph.Follow(ctx, connect.NewRequest(&graphv1.FollowRequest{
			IdempotencyKey: key,
			UserId:         targetID,
		}))
		return err

	case "like":
		pid := r.resolvePostID(prof.Name, in.TargetKeyOrID)
		_, err = pc.Engagement.LikePost(ctx, connect.NewRequest(&engagementv1.LikePostRequest{
			IdempotencyKey: key,
			PostId:         pid,
		}))
		return err

	case "repost":
		pid := r.resolvePostID(prof.Name, in.TargetKeyOrID)
		_, err = pc.Engagement.RepostPost(ctx, connect.NewRequest(&engagementv1.RepostPostRequest{
			IdempotencyKey: key,
			PostId:         pid,
		}))
		return err

	case "vote_poll":
		pid := r.resolvePostID(prof.Name, in.TargetKeyOrID)
		_, err = pc.Engagement.VotePoll(ctx, connect.NewRequest(&engagementv1.VotePollRequest{
			IdempotencyKey: key,
			PostId:         pid,
			ChoiceIndex:    in.PollChoiceIndex,
		}))
		return err

	case "join_community":
		cid := in.TargetKeyOrID
		if len(cid) != 19 {
			cid = r.vault.GetCommunityID(prof.Name, in.TargetKeyOrID)
		}
		_, err = pc.Communities.JoinCommunity(ctx, connect.NewRequest(&communitiesv1.JoinCommunityRequest{
			IdempotencyKey: key,
			CommunityId:    cid,
		}))
		return err

	default:
		return fmt.Errorf("unsupported interaction action %q", in.Action)
	}
}

func (r *Runner) resolvePostID(env EnvName, keyOrID string) string {
	if len(keyOrID) == 19 {
		return keyOrID
	}
	if id := r.vault.GetPostID(env, keyOrID); id != "" {
		return id
	}
	return keyOrID
}

// ExecuteQueueItem runs one item from the local drip queue.
func (r *Runner) ExecuteQueueItem(ctx context.Context, item *QueueItem) (string, error) {
	_, profiles, mediaRoot := r.vault.Profiles()
	prof := profiles[item.Env]
	switch item.Kind {
	case "post":
		if item.PostPayload == nil {
			return "", fmt.Errorf("missing post payload")
		}
		return r.publishPostNow(ctx, prof, item.PostPayload, mediaRoot, nil)
	case "article":
		if item.ArticleData == nil {
			return "", fmt.Errorf("missing article payload")
		}
		artID, _, err := r.publishArticleNow(ctx, prof, item.ArticleData, mediaRoot, "")
		return artID, err
	case "interaction":
		if item.InteractData == nil {
			return "", fmt.Errorf("missing interaction payload")
		}
		if err := r.executeInteraction(ctx, prof, item.InteractData); err != nil {
			return "", err
		}
		return "ok", nil
	default:
		return "", fmt.Errorf("unknown queue kind %q", item.Kind)
	}
}

func alignAltTexts(mediaIDs, alts []string) []string {
	if len(mediaIDs) == 0 || len(alts) == 0 {
		return nil
	}
	out := make([]string, len(mediaIDs))
	for i := range mediaIDs {
		if i < len(alts) {
			out[i] = alts[i]
		}
	}
	return out
}

func truncateSummary(s string, maxLen int) string {
	s = strings.TrimSpace(strings.ReplaceAll(s, "\n", " "))
	r := []rune(s)
	if len(r) <= maxLen {
		return s
	}
	return string(r[:maxLen-1]) + "…"
}
