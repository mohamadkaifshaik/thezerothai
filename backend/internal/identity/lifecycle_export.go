// lifecycle_export.go is the export job and composer: one delivery of {account_export, id}
// streams a single JSON object to the private exports bucket and sets exports/{id} READY. The envelope is
// {"exportVersion":2,"generatedAt":...,"account":...,"profile":...,<registered sections: graph, posts, ...>}.
// The object path is deterministic, so a retry overwrites the same object; the Writer is aborted on error, so a
// crash or failure never leaves a truncated object. A DELETING or missing user gets FAILED and no object.
// An export too large for one delivery chains (audit P1-4): it is written into part objects across deliveries, its
// progress saved on exports/{id}.job, and the last delivery streams the parts into the same object.
package identity

import (
	"archive/zip"
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"maps"
	"net/http"
	"slices"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/mw"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/objstore"
)

// defaultExportBudget bounds the composing of one export (the bucket Put) inside the 27 s handlerBudget, which is
// itself inside the 30 s Pub/Sub ack deadline and Cloud Run request timeout. It leaves saveReserve (5 s) for the
// status write and object clean-up that follow, including the too_large failure path.
const defaultExportBudget = 22 * time.Second

const (
	// exportLease is how long a claimed export is protected from other deliveries (L-4). It exceeds handlerBudget
	// (27 s), so a live run has finished or been cancelled before its lease lapses; it is shorter than the
	// subscription's 60 s minimum backoff, so a nacked or crashed delivery finds the lease expired when Pub/Sub
	// redelivers it.
	exportLease = 35 * time.Second
	// exportRepublishAfter is the age under which RequestAccountExport does not re-publish a PENDING export on replay.
	exportRepublishAfter = 2 * time.Minute
)

// countingWriter counts the bytes written through it and the sections writeExportEnvelope reports.
type countingWriter struct {
	w        io.Writer
	n        int64
	sections int
}

func (c *countingWriter) Write(p []byte) (int, error) {
	n, err := c.w.Write(p)
	c.n += int64(n)
	return n, err
}

// exportVersion is the envelope's schema version; bump it with any incompatible change to a built-in section or to
// a registered section's row shape. 2 (public ids): the graph and follow_requests rows name other people by
// {publicId, handle} instead of {userId, handle}; the lists section's "memberIds" became "members" rows of the same
// shape, and a reports row on an ACCOUNT target carries targetPublicId/targetHandle instead of targetId (all unreleased
// with 2, so no further bump).
const exportVersion = 2

// errPermanent marks an export failure that a retry cannot fix.
var errPermanent = errors.New("permanent export failure")

// exportProfile is the profile section: user-facing fields only. By construction it has no status,
// snapshotVersion, deletionJob or any other internal field.
type exportProfile struct {
	UserID string `json:"userId"`
	// PublicID is the account's own public id (users/{uid}.publicId), omitted when none was minted. It is the user's
	// data, so it is exported whatever public_ids says now.
	PublicID    string `json:"publicId,omitempty"`
	Handle      string `json:"handle"`
	DisplayName string `json:"displayName"`
	Bio         string `json:"bio"`
	AvatarURL   string `json:"avatarUrl,omitempty"`
	// The profile extras, omitted when absent. A legacy banner (removed feature) is in the media section
	// (none should remain after the 2026-11-12 banner purge).
	Location       string             `json:"location,omitempty"`
	LocationCityID string             `json:"locationCityId,omitempty"`
	Website        string             `json:"website,omitempty"`
	ProfileStatus  string             `json:"profile_status,omitempty"`
	PinnedPostID   string             `json:"pinnedPostId,omitempty"`
	SocialLinks    []exportSocialLink `json:"socialLinks,omitempty"`
	// DefaultReplyPolicy is who may reply to new posts; omitted for the default (everyone).
	DefaultReplyPolicy string `json:"defaultReplyPolicy,omitempty"`
	// ReadReceipts (F3) is the "Read receipts" setting; omitted while off (the default).
	ReadReceipts bool `json:"readReceipts,omitempty"`
	// GroupAddsOff is "Let people add you to groups" turned off; omitted while on (the default).
	GroupAddsOff bool `json:"groupAddsOff,omitempty"`
	// DMPolicy (F9) is who may message the account; omitted for the default.
	DMPolicy       string          `json:"dmPolicy,omitempty"`
	HomeTabs       []exportHomeTab `json:"homeTabs,omitempty"`
	IsPrivate      bool            `json:"isPrivate"`
	Verified       bool            `json:"verified"`
	FollowersCount int64           `json:"followersCount"`
	FollowingCount int64           `json:"followingCount"`
	PostsCount     int64           `json:"postsCount"`
	CreatedAt      time.Time       `json:"createdAt"`
	// SessionsValidAfter is the account's session cut (users/{uid}.sessionsValidAfter: sessions that signed in before it
	// were ended by a device removal), omitted when there is none.
	SessionsValidAfter *time.Time `json:"sessionsValidAfter,omitempty"`
	// Sessions is where the account is signed in (sessions.go).
	Sessions []exportSession `json:"sessions,omitempty"`
}

type exportSocialLink struct {
	Platform string `json:"platform"`
	URL      string `json:"url"`
}

func exportSocialLinks(p Profile) []exportSocialLink {
	var out []exportSocialLink
	for _, l := range p.SocialLinks() {
		out = append(out, exportSocialLink(l))
	}
	return out
}

type exportSession struct {
	SignedInAt time.Time `json:"signedInAt"`
	Platform   string    `json:"platform,omitempty"`
	LastSeenAt time.Time `json:"lastSeenAt"`
	Ended      bool      `json:"ended,omitempty"`
}

func exportSessions(p Profile) []exportSession {
	var out []exportSession
	for _, s := range p.Sessions() {
		out = append(out, exportSession{SignedInAt: s.SignedInAt.UTC(), Platform: s.Platform, LastSeenAt: s.LastSeenAt.UTC(), Ended: s.Ended})
	}
	return out
}

func profileSection(p Profile) exportProfile {
	return exportProfile{
		UserID: p.UserID, PublicID: p.PublicID, Handle: p.Handle, DisplayName: p.DisplayName, Bio: p.Bio, AvatarURL: p.AvatarURL,
		IsPrivate: p.IsPrivate, Verified: p.Verified, FollowersCount: p.FollowersCount, FollowingCount: p.FollowingCount,
		Location: p.Location, LocationCityID: p.LocationCityID, Website: p.Website, PinnedPostID: p.PinnedPostID, ReadReceipts: p.ReadReceipts,
		GroupAddsOff: p.GroupAddsOff, ProfileStatus: p.ProfileStatus,
		SocialLinks: exportSocialLinks(p), DefaultReplyPolicy: string(p.DefaultReplyPolicy),
		DMPolicy: string(p.DMPolicy), HomeTabs: exportHomeTabs(p),
		PostsCount: p.PostsCount, CreatedAt: p.CreatedAt.UTC(),
		SessionsValidAfter: ptrTime(p.SessionsValidAfter.UTC()), Sessions: exportSessions(p),
	}
}

// runExport handles one {account_export} delivery. It reads the exports doc (also the job state), then users, then the
// sections' own, and writes twice: the lease claim, then the status (or, for a chained export, its saved progress). A
// delivery that finds a live lease, or that loses the claim race, writes nothing. Both answer 429, a nack Pub/Sub
// redelivers after its 60 s backoff, when the lease has expired or the export is done. Only the claimant composes:
// concurrent or replayed deliveries no longer each stream the whole export (L-4).
//
// An export that fits one delivery is one Put of the export object (the fast path, unchanged). One that does not chains
// (audit P1-4): the export is written item by item into part objects across deliveries, each saving its progress on
// exports/{id}.job and publishing the next delivery, and one last delivery streams the parts into the export object.
func (l *Lifecycle) runExport(ctx context.Context, msg JobMessage, res jobResult) jobResult {
	doc, err := l.repo.GetExport(ctx, msg.ExportID)
	switch {
	case isNotFound(err):
		return ack(res, "duplicate")
	case err != nil:
		return retry(res, "error", fmt.Errorf("identity: read export: %w", err))
	case doc.Status != ExportPending:
		return ack(res, "duplicate") // already READY or FAILED: a redelivery changes nothing
	case l.now().Before(doc.LeaseUntil):
		return leased(res) // another delivery is composing: nothing written
	}
	res.uid = doc.UID
	target, err := l.auth.exportTarget(ctx, doc)
	if err != nil {
		return ack(res, "refused")
	}
	if l.objects == nil {
		return retry(res, "error", errors.New("identity: no export bucket configured"))
	}
	if !l.now().Before(doc.ExpireAt) {
		return l.failExport(ctx, res, doc, "expired")
	}
	profile, err := l.repo.GetProfile(ctx, doc.UID)
	switch {
	case isNotFound(err):
		return l.failExport(ctx, res, doc, "user_gone")
	case err != nil:
		return retry(res, "error", logger.RedactErr(fmt.Errorf("identity: read profile for export: %w", err), doc.UID))
	case profile.Status == AccountStatusDeleting:
		return l.failExport(ctx, res, doc, "user_deleting")
	}

	// Claim: only the delivery whose precondition holds composes. The status stays PENDING; a crash leaves an
	// expired lease that the redelivery (or the backstop) takes over.
	updateTime, err := l.repo.ClaimExport(ctx, doc.ID, doc.UpdateTime, l.now().Add(exportLease))
	switch {
	case errors.Is(err, ErrJobConflict):
		return leased(res)
	case err != nil:
		return retry(res, "error", fmt.Errorf("identity: claim export: %w", err))
	}
	doc.UpdateTime = updateTime
	if doc.Job != nil {
		return l.continueExport(ctx, res, doc, profile, target)
	}

	generatedAt := l.stamp()
	cw := &countingWriter{}
	cctx, ccancel := context.WithTimeout(ctx, l.exportBudget)
	defer ccancel()
	err = l.objects.Put(cctx, doc.ObjectPath, doc.Format.contentType(), func(w io.Writer) error {
		*cw = countingWriter{w: w} // a retried Put restarts the object
		return l.composeExport(cctx, cw, doc.Format, generatedAt, profile, target)
	})
	res.sections, res.bytes = cw.sections, cw.n
	switch {
	case errors.Is(err, errPermanent):
		return l.failExport(ctx, res, doc, "permanent")
	case errors.Is(err, errChain), err != nil && ctx.Err() == nil && (errors.Is(err, context.DeadlineExceeded) || cctx.Err() != nil):
		// The export outgrew one delivery. The aborted Put left nothing; the export starts over as a chain, item by
		// item, each delivery saving what it wrote. ctx (the handler's) still has the reserve to save and publish.
		return l.chainExport(ctx, res, doc, ExportJob{GeneratedAt: generatedAt, Item: exportItemAccount, Parts: map[string]int{}})
	case err != nil:
		// ScrubErr, not RedactErr: hashing the subject first would turn an edge id "<subject>_<other>" into
		// "<hash>_<other>", which the edge pattern of the ScrubErr in retry no longer matches, leaving <other> raw.
		return retry(res, "error", logger.ScrubErr(fmt.Errorf("identity: compose export: %w", err), doc.UID))
	}
	return l.markExportReady(ctx, res, doc)
}

// composeExport streams the whole export to w in format (the fast path): every item in order, a paged section page after
// page. With the ExportPagesPerDelivery test seam it stops with errChain after that many pages.
func (l *Lifecycle) composeExport(ctx context.Context, w io.Writer, format ExportFormat, generatedAt time.Time, p Profile, t exportTarget) error {
	pages := 0
	return writeExportEnvelope(w, format, generatedAt, l.exportItems(), func(it exportItem, w io.Writer) error {
		var cp []byte
		for {
			next, done, err := l.writeItemPage(ctx, it, p, t, cp, w)
			if err != nil {
				return err
			}
			pages++
			if l.exportPageCap > 0 && pages >= l.exportPageCap {
				return errChain
			}
			if done {
				return nil
			}
			cp = next
		}
	})
}

// continueExport runs one delivery of a chained export (audit P1-4). It writes the next pages of the current item into
// a new part object, and goes on item by item until half the compose budget is used (so the part being written has
// time to finish), then saves the progress and publishes the next delivery. Once every item is written it streams the
// parts into the export object, in this delivery if it still has time, else in the next one. A delivery that writes
// nothing (a page or the assembly that does not finish within the budget) is a stall: the next one writes a single page,
// and exportStallLimit stalls in a row fail the export as too large.
func (l *Lifecycle) continueExport(ctx context.Context, res jobResult, doc ExportDoc, p Profile, t exportTarget) jobResult {
	items := l.exportItems()
	res.sections = len(items)
	job := doc.Job.clone()
	idx := 0
	if job.Item != "" && !job.Assemble {
		idx = slices.IndexFunc(items, func(it exportItem) bool { return it.name == job.Item })
		if idx < 0 {
			// The registered sections changed since the export started (a release in between): it cannot resume.
			return l.failExport(ctx, res, doc, "permanent")
		}
	}
	start := l.now()
	cctx, ccancel := context.WithTimeout(ctx, l.exportBudget)
	defer ccancel()
	pages, committed, prevStalls := 0, false, job.Stalls
	stop := func() bool {
		return pages > 0 && (prevStalls > 0 || (l.exportPageCap > 0 && pages >= l.exportPageCap) ||
			l.now().Sub(start) >= l.exportBudget/2)
	}
	var err error
	for !job.Assemble {
		it := items[idx]
		seq := job.Parts[it.name]
		cp, done := job.Checkpoint, false
		cw := &countingWriter{}
		err = l.objects.Put(cctx, exportPartPath(doc.ObjectPath, it.name, seq), exportPartContentType, func(w io.Writer) error {
			*cw = countingWriter{w: w}
			bw := bufio.NewWriter(cw)
			for {
				next, d, err := l.writeItemPage(cctx, it, p, t, cp, bw)
				if err != nil {
					return err
				}
				pages++
				cp, done = next, d
				if done || stop() {
					return bw.Flush()
				}
			}
		})
		if err != nil {
			break
		}
		res.bytes += cw.n
		committed = true
		job.Parts[it.name] = seq + 1
		job.Stalls = 0
		if done {
			idx++
			job.Checkpoint = nil
			if idx == len(items) {
				job.Item, job.Assemble = "", true
			} else {
				job.Item = items[idx].name
			}
		} else {
			job.Checkpoint = cp
		}
		if stop() {
			break
		}
	}
	doc.Job = &job // the parts to remove on READY or FAILED include the ones this delivery wrote
	if err == nil && job.Assemble && (!committed || !stop()) {
		err = l.assembleExport(cctx, doc, job, items, &res)
		if err == nil {
			return l.markExportReady(ctx, res, doc)
		}
	}
	timedOut := err != nil && ctx.Err() == nil && (errors.Is(err, context.DeadlineExceeded) || cctx.Err() != nil)
	switch {
	case errors.Is(err, errPermanent):
		return l.failExport(ctx, res, doc, "permanent")
	case err != nil && !timedOut:
		// The parts written so far are overwritten by the redelivery (the same paths), so nothing is saved here.
		return retry(res, "error", logger.ScrubErr(fmt.Errorf("identity: compose export: %w", err), doc.UID))
	}
	if !committed {
		job.Stalls = prevStalls + 1
		if job.Stalls >= exportStallLimit {
			// Even a single page (or the final assembly) does not fit one delivery: a retry cannot fix it. FAILED,
			// ERROR for Error Reporting.
			mw.ReportError(ctx, l.log.With(logger.TraceAttrs(ctx)...), "jobs/account_export_too_large",
				logger.ScrubErr(fmt.Errorf("account_export_too_large: item=%s assemble=%t: %w", job.Item, job.Assemble, err), doc.UID))
			return l.failExport(ctx, res, doc, "too_large")
		}
	}
	return l.chainExport(ctx, res, doc, job)
}

// chainExport saves a chained export's progress (preconditioned on the claim, which also clears the lease) and publishes
// the next delivery. A lost precondition means another delivery moved the export on, or the account deletion erased the
// doc while this one was writing: then the parts it may have left are removed.
func (l *Lifecycle) chainExport(ctx context.Context, res jobResult, doc ExportDoc, job ExportJob) jobResult {
	switch err := l.repo.SaveExportJob(ctx, doc.ID, doc.UpdateTime, job); {
	case errors.Is(err, ErrJobConflict), isNotFound(err):
		if _, gerr := l.repo.GetExport(ctx, doc.ID); isNotFound(gerr) {
			if derr := l.deleteExportParts(ctx, doc.ObjectPath, &job); derr != nil {
				return retry(res, "error", derr)
			}
		} else if gerr != nil {
			return retry(res, "error", fmt.Errorf("identity: re-read export: %w", gerr))
		}
		return ack(res, "duplicate")
	case err != nil:
		return retry(res, "error", fmt.Errorf("identity: save export progress: %w", err))
	}
	if err := l.publish(ctx, JobMessage{Kind: JobKindAccountExport, ExportID: doc.ID}); err != nil {
		// The progress is saved and the lease cleared: this delivery's redelivery continues the export.
		return retry(res, "error", fmt.Errorf("identity: publish export continuation: %w", err))
	}
	return ack(res, "progressed")
}

// assembleExport streams the parts of a chained export, item by item in order, into the export object: the same envelope
// (or archive) the fast path writes, with the generatedAt fixed when the export chained. A missing part (removed by hand or
// by the bucket's lifecycle rule) is permanent.
func (l *Lifecycle) assembleExport(ctx context.Context, doc ExportDoc, job ExportJob, items []exportItem, res *jobResult) error {
	for _, it := range items {
		if job.Parts[it.name] == 0 {
			return fmt.Errorf("%w: export item %s has no parts", errPermanent, it.name)
		}
	}
	cw := &countingWriter{}
	err := l.objects.Put(ctx, doc.ObjectPath, doc.Format.contentType(), func(w io.Writer) error {
		*cw = countingWriter{w: w}
		return writeExportEnvelope(cw, doc.Format, job.GeneratedAt.UTC(), items, func(it exportItem, w io.Writer) error {
			for seq := range job.Parts[it.name] {
				if _, err := l.objects.ReadTo(ctx, exportPartPath(doc.ObjectPath, it.name, seq), w); err != nil {
					if errors.Is(err, objstore.ErrObjectNotFound) {
						return fmt.Errorf("%w: export part %s/%d is missing", errPermanent, it.name, seq)
					}
					return fmt.Errorf("identity: read export part: %w", err)
				}
			}
			return nil
		})
	})
	res.bytes += cw.n
	return err
}

// markExportReady sets the export READY (preconditioned on the claim) and then removes a chained export's parts.
func (l *Lifecycle) markExportReady(ctx context.Context, res jobResult, doc ExportDoc) jobResult {
	switch err := l.repo.SetExportStatus(ctx, doc.ID, ExportReady, doc.UpdateTime); {
	case err == nil:
		l.warnPartsLeft(ctx, doc, l.deleteExportParts(ctx, doc.ObjectPath, doc.Job))
		return ack(res, "done")
	case errors.Is(err, ErrJobConflict), isNotFound(err):
		// Firestore reports a missing doc as a lost precondition too, so read to tell the cases apart: another
		// delivery that finished first wrote the same object path (keep it); an erased doc (account deletion while
		// composing) leaves an object nobody can reach, which is removed.
		if _, gerr := l.repo.GetExport(ctx, doc.ID); isNotFound(gerr) {
			if derr := l.objects.Delete(ctx, doc.ObjectPath); derr != nil {
				return retry(res, "error", derr)
			}
			if derr := l.deleteExportParts(ctx, doc.ObjectPath, doc.Job); derr != nil {
				return retry(res, "error", derr)
			}
		} else if gerr != nil {
			return retry(res, "error", fmt.Errorf("identity: re-read export: %w", gerr))
		}
		return ack(res, "duplicate")
	default:
		return retry(res, "error", fmt.Errorf("identity: set export READY: %w", err))
	}
}

// leased answers a delivery that must not compose now: 429 nacks it without counting as a server error, and Pub/Sub
// redelivers it after its backoff (the same pattern as the deletion start gate).
func leased(r jobResult) jobResult {
	r.status, r.outcome = http.StatusTooManyRequests, "leased"
	return r
}

// failExport sets the export FAILED (preconditioned on doc.UpdateTime) before deleting any partial object so a
// concurrent delivery that already transitioned the export to READY never has its live object deleted. A chained
// export's parts go too.
func (l *Lifecycle) failExport(ctx context.Context, res jobResult, doc ExportDoc, why string) jobResult {
	switch err := l.repo.SetExportStatus(ctx, doc.ID, ExportFailed, doc.UpdateTime); {
	case err == nil:
		if l.objects != nil && doc.ObjectPath != "" {
			if derr := l.objects.Delete(ctx, doc.ObjectPath); derr != nil {
				l.log.WarnContext(ctx, "export_object_delete_failed",
					append([]any{"error", logger.ScrubErr(derr, doc.UID).Error()}, logger.TraceAttrs(ctx)...)...)
			}
			l.warnPartsLeft(ctx, doc, l.deleteExportParts(ctx, doc.ObjectPath, doc.Job))
		}
		return ack(res, "failed:"+why)
	case errors.Is(err, ErrJobConflict), isNotFound(err):
		return ack(res, "failed:"+why)
	default:
		return retry(res, "error", fmt.Errorf("identity: set export FAILED: %w", err))
	}
}

// deleteExportParts removes a chained export's part objects (exportPartPaths). A missing object is success; nil job:
// nothing to do. The bucket's 7-day lifecycle rule removes whatever a failure here leaves.
func (l *Lifecycle) deleteExportParts(ctx context.Context, objectPath string, job *ExportJob) error {
	if l.objects == nil {
		return nil
	}
	var errs []error
	for _, p := range l.exportPartPaths(objectPath, job) {
		if err := l.objects.Delete(ctx, p); err != nil {
			errs = append(errs, err)
		}
	}
	if err := errors.Join(errs...); err != nil {
		return fmt.Errorf("identity: delete export parts: %w", err)
	}
	return nil
}

// exportPartPaths lists the part objects a chained export may have: for every item, each part its job counted and the
// next sequence too (a part a crashed delivery wrote but never saved). Items come from both the registry and the job, so
// a section removed since still has its parts listed. nil job (an export that never chained): none.
func (l *Lifecycle) exportPartPaths(objectPath string, job *ExportJob) []string {
	if job == nil || objectPath == "" {
		return nil
	}
	names := map[string]bool{}
	for _, it := range l.exportItems() {
		names[it.name] = true
	}
	for name := range job.Parts {
		names[name] = true
	}
	var out []string
	for _, name := range slices.Sorted(maps.Keys(names)) {
		for seq := 0; seq <= job.Parts[name]; seq++ {
			out = append(out, exportPartPath(objectPath, name, seq))
		}
	}
	return out
}

// warnPartsLeft logs a failed best-effort part clean-up (the bucket's lifecycle rule removes the rest).
func (l *Lifecycle) warnPartsLeft(ctx context.Context, doc ExportDoc, err error) {
	if err != nil {
		l.log.WarnContext(ctx, "export_parts_delete_failed",
			append([]any{"error", logger.ScrubErr(err, doc.UID).Error()}, logger.TraceAttrs(ctx)...)...)
	}
}

// Chained exports (audit P1-4).
const (
	// exportStallLimit is the number of deliveries in a row that may write nothing before a chained export fails as too
	// large: the second one already writes a single page, so a repeat means that page alone outgrows a delivery.
	exportStallLimit = 2
	// exportPartContentType is the content type of a part object (a piece of a JSON value, never served).
	exportPartContentType = "application/octet-stream"
	// exportItemAccount and exportItemProfile are the two built-in items written before the registered sections.
	exportItemAccount = "account"
	exportItemProfile = "profile"
)

// errChain stops the fast path so the export continues as a chain (the ExportPagesPerDelivery test seam).
var errChain = errors.New("identity: export continues in the next delivery")

// exportPartPath is the object of one part: <objectPath>.parts/<item>/<seq>, seq zero-padded so the names sort in order.
func exportPartPath(objectPath, item string, seq int) string {
	return fmt.Sprintf("%s.parts/%s/%05d", objectPath, item, seq)
}

// clone copies the job, its map and checkpoint included, so a delivery's changes never alias the doc it read.
func (j *ExportJob) clone() ExportJob {
	c := *j
	c.Checkpoint = slices.Clone(j.Checkpoint)
	c.Parts = make(map[string]int, len(j.Parts))
	maps.Copy(c.Parts, j.Parts)
	return c
}

// exportItem is one top-level value of the export: account, profile, then each registered section in order.
type exportItem struct {
	name    string
	section ExportSection // nil for account and profile
}

// exportItems lists the export's items in envelope order (it seals the registries, as registered does).
func (l *Lifecycle) exportItems() []exportItem {
	_, sections := l.registered()
	items := []exportItem{{name: exportItemAccount}, {name: exportItemProfile}}
	for _, s := range sections {
		items = append(items, exportItem{name: s.Name(), section: s})
	}
	return items
}

// writeItemPage writes the next piece of one item's JSON value: account and profile in one piece, a paged section one page
// (from checkpoint), any other section whole. done reports the value complete; otherwise next resumes it.
func (l *Lifecycle) writeItemPage(ctx context.Context, it exportItem, p Profile, t exportTarget, checkpoint []byte, w io.Writer) (next []byte, done bool, err error) {
	switch {
	case it.section == nil:
		var v any
		if it.name == exportItemAccount {
			account, err := l.auth.getUserRecord(ctx, t)
			if err != nil {
				return nil, false, err
			}
			applyExportBaseline(&account, p)
			v = account
		} else {
			v = profileSection(p)
		}
		raw, err := json.Marshal(v)
		if err != nil {
			return nil, false, fmt.Errorf("%w: encode %s: %w", errPermanent, it.name, err)
		}
		if _, err := w.Write(raw); err != nil {
			return nil, false, fmt.Errorf("identity: write export: %w", err)
		}
		return nil, true, nil
	case len(checkpoint) > 0 || isPaged(it.section):
		ps, ok := it.section.(PagedExportSection)
		if !ok {
			return nil, false, fmt.Errorf("%w: export section %s cannot resume", errPermanent, it.name)
		}
		next, done, err := ps.WriteSectionPage(ctx, p.UserID, checkpoint, w)
		if err != nil {
			return nil, false, sectionErr(it.name, p.UserID, err)
		}
		if !done && len(next) == 0 {
			return nil, false, fmt.Errorf("%w: export section %s returned no checkpoint", errPermanent, it.name)
		}
		return next, done, nil
	default:
		if err := it.section.WriteSection(ctx, p.UserID, w); err != nil {
			return nil, false, sectionErr(it.name, p.UserID, err)
		}
		return nil, true, nil
	}
}

func isPaged(s ExportSection) bool {
	_, ok := s.(PagedExportSection)
	return ok
}

// writeExportEnvelope streams the export to w in its format, writing each item's value with item: for JSON the envelope
// {"exportVersion":2,"generatedAt":...,"account":...,"profile":...,<sections>}, for ZIP manifest.json and one
// <item>.json entry per item (account and profile end with a newline). The fast path's item writes the value; the
// assembly's copies the item's parts, so both produce the same bytes.
func writeExportEnvelope(w io.Writer, format ExportFormat, generatedAt time.Time, items []exportItem, item func(exportItem, io.Writer) error) error {
	if cw, ok := w.(*countingWriter); ok {
		cw.sections = len(items)
	}
	if format == ExportFormatZIP {
		return writeExportZip(w, generatedAt, items, item)
	}
	bw := bufio.NewWriter(w)
	gen, err := json.Marshal(generatedAt)
	if err != nil {
		return fmt.Errorf("%w: %w", errPermanent, err)
	}
	fmt.Fprintf(bw, `{"exportVersion":%d,"generatedAt":%s`, exportVersion, gen)
	for _, it := range items {
		fmt.Fprintf(bw, `,%q:`, it.name)
		if err := item(it, bw); err != nil {
			return err
		}
	}
	if _, err := bw.WriteString("}\n"); err != nil {
		return fmt.Errorf("identity: write export: %w", err)
	}
	if err := bw.Flush(); err != nil {
		return fmt.Errorf("identity: flush export: %w", err)
	}
	return nil
}

// writeExportZip streams the export as a ZIP archive: manifest.json, then account.json, profile.json and one
// <section>.json per registered section, each streamed straight into its own deflated entry. Memory is bounded the same
// way as the JSON envelope (one page at a time); the archive's central directory is the only thing held until Close.
// Media: the export references the profile's avatar by URL only (profile.json), so no media bytes are written.
func writeExportZip(w io.Writer, generatedAt time.Time, items []exportItem, item func(exportItem, io.Writer) error) error {
	files := make([]string, 0, len(items))
	for _, it := range items {
		files = append(files, it.name+".json")
	}
	zw := zip.NewWriter(w)
	manifest, err := json.Marshal(exportManifest{ExportVersion: exportVersion, GeneratedAt: generatedAt, Format: "zip", Files: files})
	if err != nil {
		return fmt.Errorf("%w: encode manifest: %w", errPermanent, err)
	}
	if err := zipEntry(zw, "manifest.json", generatedAt, func(bw io.Writer) error {
		_, err := bw.Write(append(manifest, '\n'))
		return err
	}); err != nil {
		return err
	}
	for _, it := range items {
		if err := zipEntry(zw, it.name+".json", generatedAt, func(bw io.Writer) error {
			if err := item(it, bw); err != nil {
				return err
			}
			if it.section == nil { // account.json and profile.json end with a newline
				_, err := bw.Write([]byte{'\n'})
				return err
			}
			return nil
		}); err != nil {
			return err
		}
	}
	if err := zw.Close(); err != nil {
		return fmt.Errorf("identity: close export archive: %w", err)
	}
	return nil
}

// sectionErr is the error of a failing export section. A section reads other people's documents (the accounts the
// subject follows, lists, reported), so its error can carry their uids in a Firestore document path or an edge id:
// it is scrubbed here, where the compose step hands it on, before any caller hashes the subject's uid (which would hide
// an edge id from the pattern). errors.Is/As still reach err (errPermanent, context.DeadlineExceeded).
func sectionErr(name, uid string, err error) error {
	return logger.ScrubErr(fmt.Errorf("identity: export section %s: %w", name, err), uid)
}

// applyExportBaseline adds the account's confirmed sign-in method provider ids (no hashes, no subjects) and
// confirmedAt (when non-zero) from users/{uid}.authBaseline to the export's account section.
func applyExportBaseline(a *accountRecord, p Profile) {
	b := decodeAuthBaseline(p.AuthBaselineEnc)
	if b == nil {
		return
	}
	var confirmed []string
	for prov, hashes := range b.Subjects {
		if len(hashes) > 0 {
			confirmed = append(confirmed, prov)
		}
	}
	if b.Version() >= AuthBaselineVersionV2 {
		if b.Password {
			confirmed = append(confirmed, authn.SignInProviderPassword)
		}
	} else if slices.Contains(a.Providers, authn.SignInProviderPassword) {
		confirmed = append(confirmed, authn.SignInProviderPassword)
	}
	slices.Sort(confirmed)
	a.SignInMethodsConfirmed = confirmed
	if b.ConfirmedAt != nil && !b.ConfirmedAt.IsZero() {
		t := b.ConfirmedAt.UTC()
		a.ConfirmedAt = &t
	}
}

// exportManifest is manifest.json, the first entry of a ZIP export: the envelope's version and time and the list of
// the JSON files that follow (the same areas the single JSON object holds, one file each).
type exportManifest struct {
	ExportVersion int       `json:"exportVersion"`
	GeneratedAt   time.Time `json:"generatedAt"`
	Format        string    `json:"format"`
	Files         []string  `json:"files"`
}

// zipEntry writes one deflated entry, streaming what write produces through a buffer and flushing it at the end.
func zipEntry(zw *zip.Writer, name string, modified time.Time, write func(io.Writer) error) error {
	fw, err := zw.CreateHeader(&zip.FileHeader{Name: name, Method: zip.Deflate, Modified: modified})
	if err != nil {
		return fmt.Errorf("identity: export entry %s: %w", name, err)
	}
	bw := bufio.NewWriter(fw)
	if err := write(bw); err != nil {
		return err
	}
	if err := bw.Flush(); err != nil {
		return fmt.Errorf("identity: export entry %s: %w", name, err)
	}
	return nil
}

// exportHomeTab is one pinned Home tab in the profile section. The title is the owner's own list name or "".
type exportHomeTab struct {
	Kind  string `json:"kind"`
	ID    string `json:"id"`
	Title string `json:"title,omitempty"`
}

func exportHomeTabs(p Profile) []exportHomeTab {
	var out []exportHomeTab
	for _, t := range p.HomeTabs() {
		out = append(out, exportHomeTab(t))
	}
	return out
}
