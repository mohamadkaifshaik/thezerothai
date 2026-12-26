// Package moderation owns reports/{reportId}. It exposes Service (the
// Connect handler's dependency: ReportContent), Ops (the moderator-facing list/show/resolve that opsctl uses; there
// are no moderator RPCs at Stage 0) and the Eraser/Exporter seams the account-lifecycle job joins.
//
// moderation depends on posts and identity only through the small consumer-side interfaces below
// (posts.Service.GetForViewer and identity.Service.GetProfile satisfy them), so it re-uses their visibility and
// block rules instead of repeating them.
package moderation

import (
	"context"
	"errors"
	"io"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

// TargetType is what a report is about. The doc stores the upper-case name.
type TargetType string

const (
	TargetPost    TargetType = "POST"
	TargetAccount TargetType = "ACCOUNT"
)

// UrgentReasons are the report reasons a moderator should see first: a person may be at risk, or the content may be
// illegal to keep up. Ops.List puts open reports with these reasons ahead of the rest, and ReportContent logs them
// with priority=urgent (moderation_report_opened) so an alert can fire on each one.
var UrgentReasons = []Reason{ReasonSelfHarm, ReasonIllegal, ReasonViolence, ReasonChildSafety, ReasonCredibleThreat}

// IsUrgent reports whether r is one of UrgentReasons.
func (r Reason) IsUrgent() bool {
	for _, u := range UrgentReasons {
		if r == u {
			return true
		}
	}
	return false
}

// Reason mirrors moderationv1.ReportReason without its prefix.
type Reason string

const (
	ReasonSpam          Reason = "SPAM"
	ReasonHarassment    Reason = "HARASSMENT"
	ReasonHate          Reason = "HATE"
	ReasonViolence      Reason = "VIOLENCE"
	ReasonSexual        Reason = "SEXUAL"
	ReasonSelfHarm      Reason = "SELF_HARM"
	ReasonIllegal       Reason = "ILLEGAL"
	ReasonImpersonation Reason = "IMPERSONATION"
	ReasonOther         Reason = "OTHER"
	// ReasonChildSafety: sexual exploitation or endangerment of a minor. Always URGENT, from any reporter, and it
	// places the case under a preservation hold (case.go).
	ReasonChildSafety Reason = "CHILD_SAFETY"
	// ReasonScam: fraud, phishing or a fake giveaway; with risky links (linkrisk.go) the case is at least HIGH.
	ReasonScam Reason = "SCAM"
	// ReasonCredibleThreat: a specific threat against a person or place.
	ReasonCredibleThreat Reason = "CREDIBLE_THREAT"
	// ReasonPrivacy: someone's private information (address, documents, intimate images) shared without consent.
	ReasonPrivacy Reason = "PRIVACY"
)

// AllReasons lists every reason in wire order (UNSPECIFIED excluded).
var AllReasons = []Reason{ReasonSpam, ReasonHarassment, ReasonHate, ReasonViolence, ReasonSexual, ReasonSelfHarm,
	ReasonIllegal, ReasonImpersonation, ReasonOther, ReasonChildSafety, ReasonScam, ReasonCredibleThreat, ReasonPrivacy}

// Status of a report.
type Status string

const (
	StatusOpen     Status = "OPEN"
	StatusResolved Status = "RESOLVED"
)

// Resolution is how a moderator closed a report.
type Resolution string

const (
	ResolutionNoAction  Resolution = "NO_ACTION"
	ResolutionDismissed Resolution = "DISMISSED"
	ResolutionTakedown  Resolution = "TAKEDOWN"
	ResolutionSuspended Resolution = "SUSPENDED"
	// ResolutionEnforced: the account was warned or restricted under the case (CaseActionEnforced).
	ResolutionEnforced Resolution = "ENFORCED"
	// ResolutionProfileCleared closes a report about an account whose profile fields an operator cleared with `opsctl
	// clear-profile-fields --report`. A Go and Firestore string only; no proto carries it.
	ResolutionProfileCleared Resolution = "PROFILE_CLEARED"
)

// Valid reports whether r is one of the five resolutions.
func (r Resolution) Valid() bool {
	switch r {
	case ResolutionNoAction, ResolutionDismissed, ResolutionTakedown, ResolutionSuspended, ResolutionEnforced, ResolutionProfileCleared:
		return true
	}
	return false
}

// Limits.
const (
	// MaxNoteRunes is the longest report note, in code points.
	MaxNoteRunes = 500
	// Retention is how long a resolved report is kept before the Firestore TTL deletes it.
	Retention = 90 * 24 * time.Hour
	// MessageEvidenceRetention is how long the copied text of a MESSAGE report is kept (security L-6):
	// the child document reports/{id}/evidence/message carries expireAt = filing + 180 days and a Firestore TTL
	// deletes it, open or not; resolving the report shortens it to at most resolvedAt + Retention. The report itself stays.
	MessageEvidenceRetention = 180 * 24 * time.Hour
	// MaxListLimit is the largest page of Ops.List (the query-limit rule: every query Limit <= 50).
	MaxListLimit = 50
	// DefaultListLimit is the default page of Ops.List.
	DefaultListLimit = 20
)

// Evidence is the copy of the reported post (or, for an ACCOUNT report, of the reported profile) taken at report time, so
// a later author delete or edit does not destroy it. MediaIDs are the ids of the post's images at report time (no read:
// they ride on the post the report already read). Deleting the post deletes the objects (The post_delete job), so this keeps the ids only; see
// for what a takedown does and does not preserve.
//
// A MESSAGE report keeps that one message: Text is its text (private content),
// AuthorHandle the sender's handle ("" when the sender is no longer ACTIVE), PostCreatedAt the time it was sent (the
// stored field keeps its name; no new field). MediaIDs is empty. Nothing else of the conversation is copied.
type Evidence struct {
	Text          string
	AuthorHandle  string
	MediaIDs      []string
	PostCreatedAt time.Time
	// OriginalPostID is set only when the reported post was a REPOST: the fields above then describe the ORIGINAL
	// post (from the repost's frozen Embedded snapshot, 0 extra reads) and this is its id, the id takedown-post
	// takes. "" for every other report. TargetOwnerID still names the reposter.
	OriginalPostID string
	// ACCOUNT reports only: the reported profile as the reporter saw it (the presented view,
	// so no website while FEATURE_PROFILE_EXTRAS is globally off), copied from the profile the report already loaded (0
	// extra reads). AuthorHandle above holds the handle; Text, MediaIDs and PostCreatedAt stay empty. None of these
	// holds a uid (media URLs are m/{mediaId}). Empty for every POST report.
	DisplayName string
	Bio         string
	Location    string
	Website     string
	AvatarURL   string
	// LIST reports only: the list's name and description as the reporter saw them. AuthorHandle holds the owner's
	// handle and PostCreatedAt the list's creation time. No member id is copied. Empty for every other report.
	ListName        string
	ListDescription string
	// COMMUNITY reports only: the community's public text as the reporter saw it. AuthorHandle holds the owner's
	// handle (empty when archived) and PostCreatedAt the community's creation time. No member or moderator id is copied. Empty for every other report.
	CommunityName        string
	CommunityDescription string
	CommunityRules       []CommunityRule
	// BEACON reports only (docs/beacons-plan.md R16): the beacon's text as the reporter saw it. AuthorHandle holds the
	// organiser's handle and PostCreatedAt the beacon's creation time. No participant is copied. Empty for every other report.
	BeaconTitle   string
	BeaconDetails string
	BeaconVenue   string
	// POST reports of an article root only: the article as the reporter saw it, so the author cannot rewrite it before
	// triage. ArticleBody is plain text bounded by the ArticleLookup (16 KiB) and ArticleBodyTruncated says it was cut;
	// when the article could not be read (gone) they hold the preview frozen on the post (title, excerpt) and
	// ArticleRevision is 0. Empty for every other report.
	ArticleID            string
	ArticleTitle         string
	ArticleRevision      int64
	ArticleBody          string
	ArticleBodyTruncated bool
	// PollChoices are the labels of the reported post's poll, empty for a post without one; for a REPOST report they are
	// the original's (from its frozen embed). Labels only: no counts, no voters.
	PollChoices []string
	// MESSAGE reports of an end-to-end encrypted message only (kept in the evidence child with Text, same retention):
	// MessageEncrypted says Text and SharedPostID were disclosed by the reporter (ReportContentRequest.message_payload);
	// MessageVerified says they hash to the sender's report commitment. An encrypted report without MessageVerified is
	// the reporter's word only and must be shown as NOT verified. SharedPostID is the disclosed shared post id (19 digits)
	// or "" (none, or not a post id). The payload's report_key, the raw payload, the ciphertext and the commitment are never kept.
	MessageEncrypted bool
	MessageVerified  bool
	SharedPostID     string
	// MessageUndecodable: the disclosed bytes are exactly what the sender committed to (MessageVerified is true) but are
	// not well-formed protobuf, so there is no text: the sender's device sent malformed content. Kept so a hostile sender
	// cannot make a message unreportable; nothing of the bytes is stored.
	MessageUndecodable bool
	// MessageEdits are the disclosed edits of an encrypted message, oldest first (at most MaxMessageEdits), each with its
	// own verdict; Text is then the message as first sent. Kept in the evidence child with Text.
	MessageEdits []MessageEditEvidence
	// TextExpired is set only by Ops.Get on a MESSAGE report whose child evidence document is gone (its TTL ran):
	// Text is then empty because the copy was deleted, not because the message was empty. Never stored.
	TextExpired bool
}

// Report is the domain form of reports/{reportId}. ReporterID is "" after the reporter's account was deleted.
type Report struct {
	ID             string
	ReporterID     string
	TargetType     TargetType
	TargetID       string
	TargetOwnerID  string
	Reason         Reason
	Note           string
	Status         Status
	Evidence       *Evidence
	CreatedAt      time.Time
	ResolvedAt     time.Time
	Resolution     Resolution
	ResolutionNote string
	ExpireAt       time.Time
	// CaseID is the target's moderationCases id (set by Repo.Create); ReporterAge the reporter's account age bucket.
	CaseID      string
	ReporterAge ReporterAge
	// LinkFlags are the link signals found in Evidence at report time (linkrisk.go); server-computed, never from a client.
	LinkFlags []LinkFlag
	// Phase 2 report integrity fields (FEATURE_REPORT_INTEGRITY): keyed HMAC digests, reliability-adjusted weight,
	// and whether the report was filed against a locked-down post.
	DeviceHash     string
	SubnetHash     string
	ReporterWeight float64
	HeldByLockdown bool
}

// ReportInput is the ReportContent request at the domain layer (server.go converts from the proto).
type ReportInput struct {
	IdempotencyKey string
	TargetType     TargetType
	TargetID       string
	Reason         Reason
	Note           string
	// MessagePayload is ReportContentRequest.message_payload: a MESSAGE report of an encrypted message only. Private
	// content: never logged, never stored as such (only the parsed text and shared post id reach the evidence).
	MessagePayload []byte
	// MessageEdits is ReportContentRequest.message_edits: the edits of that message, private content like the payload.
	MessageEdits []MessageEditInput
	// Phase 2 report integrity inputs computed at the handler boundary when FEATURE_REPORT_INTEGRITY is on.
	DeviceHash       string
	SubnetHash       string
	IntegrityEnabled bool
}

// MessageEditInput is one disclosed edit: the id of the control message that carried it and its decrypted bytes.
type MessageEditInput struct {
	MessageID string
	Payload   []byte
}

// MessageEditEvidence is one edit kept as evidence.
type MessageEditEvidence struct {
	Text string
	// SentAt is zero when the server no longer holds the control message.
	SentAt time.Time
	// Verified says the bytes hash to the commitment of that control message; without it the text is the reporter's word.
	Verified bool
	// Undecodable: verified bytes that do not read as an edit of this message (Text is empty).
	Undecodable bool
}

// ReportResult is the ReportContent outcome.
type ReportResult struct {
	ReportID        string
	AlreadyReported bool
}

// Service is the Connect handler's dependency.
type Service interface {
	// Report records uid's report of one post, account or message. It looks up the target first (POST: the post, its
	// author and the caller's graph; ACCOUNT: the target user; MESSAGE: the conversation, the message, which is never
	// cached, and the sender; LIST: the list, the caller's graph and the owner's user and graph; COMMUNITY: the community
	// and its owner, none for an ARCHIVED one), cache-first where a cache exists. Then one transaction writes the report
	// and the quota; a repeat writes nothing. Only a MESSAGE report has an evidence child.
	Report(ctx context.Context, uid string, in ReportInput) (ReportResult, error)
}

// PostViewer is posts.Service's GetForViewer: the post as the caller sees it, or the one
// "post not found" error.
type PostViewer interface {
	GetForViewer(ctx context.Context, callerUID, postID string) (*posts.Post, error)
}

// AccountViewer is identity.Service's GetProfile: the profile as the caller sees it, or NOT_FOUND
// for a missing, non-ACTIVE or caller-blocking account.
type AccountViewer interface {
	GetProfile(ctx context.Context, callerUID string, target identity.ProfileTarget) (identity.Profile, error)
}

// ErrNotFound is returned by Ops.Get and Ops.Resolve for a missing report.
var ErrNotFound = errors.New("moderation: report not found")

// ErrResolutionConflict is returned by Ops.Resolve when the report was already resolved with another resolution
// (typically a second moderator acting on the same report): nothing was written.
var ErrResolutionConflict = errors.New("moderation: report already resolved with a different resolution")

// Ops is the moderator-side seam opsctl uses.
type Ops interface {
	// List returns reports with the given status, at most limit (clamped to 1..MaxListLimit). OPEN reports come urgent
	// reasons first (UrgentReasons, oldest first), then the rest oldest first; RESOLVED reports are oldest first.
	List(ctx context.Context, status Status, limit int) ([]Report, error)
	// Get returns one report (ErrNotFound when missing). A MESSAGE report reads its evidence child too, and
	// Evidence.TextExpired says the child is gone.
	Get(ctx context.Context, id string) (Report, error)
	// Resolve closes a report as actor, a staff member whose role (re-read server-side, never taken from actor.Role)
	// holds PermResolveReports, else ErrNotStaff. The resolution and its REPORT_RESOLVED audit entry commit together.
	// Resolving an already RESOLVED report writes nothing: with the same resolution it returns the report unchanged,
	// with a different one it returns the report as stored and ErrResolutionConflict. A re-report after RESOLVED
	// reopens the same document (Repo.Create) and audits REPORT_REOPENED; the earlier decision stays in the log.
	Resolve(ctx context.Context, actor Actor, id string, res Resolution, note string, now time.Time) (Report, error)
}

// Checkpoint resumes Eraser.PurgeReporter. Progress only: the purge is self-resuming because a cleared report no
// longer matches the query.
type Checkpoint struct {
	// Cleared counts reports anonymised so far across calls.
	Cleared int
}

// Eraser is moderation's step in the account-deletion cascade. It anonymises the
// reports the account FILED (reporterId := ""); the reports stay as safety evidence about third-party content.
// Reports ABOUT the account are retained until resolved + 90 days and are a documented Q10 residue.
type Eraser interface {
	PurgeReporter(ctx context.Context, uid string, cp Checkpoint) (next Checkpoint, done bool, err error)
}

// Exporter writes the reports uid filed as one JSON object (never reports about the user: they would reveal
// their reporters).
type Exporter interface {
	ExportUser(ctx context.Context, uid string, w io.Writer) error
}
