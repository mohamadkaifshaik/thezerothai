// repo_firestore.go is the Firestore implementation of moderation's storage.
//
// reports/{reportId}: the id is derived from (reporter, target type, target id), so the same reporter cannot file
// two reports of one target, and a repeat is detected by one document read inside the transaction.
//
// Queries (every one has a Limit):
//
//	list     status == S ORDER BY createdAt ASC, __name__ ASC LIMIT n   -> (status ASC, createdAt ASC) index
//	eraser   reporterId == uid LIMIT 500                                -> single-field index
//	export   reporterId == uid ORDER BY __name__ LIMIT 500 (paged)      -> single-field index
package moderation

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"log/slog"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/limits"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/quota"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

const (
	reportsCollection = "reports"
	// evidenceSubcollection / messageEvidenceDoc: the copied text of a MESSAGE report lives in reports/{id}/evidence/message
	// with its own expireAt; the TTL policy is keyed by the collection group "evidence".
	evidenceSubcollection = "evidence"
	messageEvidenceDoc    = "message"
	// txTimeout bounds the ReportContent transaction.
	txTimeout = 5 * time.Second
	// opsPage is the page size of the eraser and export queries and the batch bound (Firestore's 500 writes).
	opsPage = 500
)

var (
	_ Ops    = (*FirestoreRepo)(nil)
	_ Eraser = (*FirestoreRepo)(nil)
)

// ReportID derives the report doc id: the first 32 hex characters of SHA-256(reporter|type|target).
func ReportID(reporterID string, t TargetType, targetID string) string {
	sum := sha256.Sum256([]byte(reporterID + "|" + string(t) + "|" + targetID))
	return hex.EncodeToString(sum[:])[:32]
}

// CreateParams is everything the report transaction needs.
type CreateParams struct {
	Report     Report // ID, ReporterID, target, reason, note, evidence, CreatedAt set; Status OPEN
	QuotaLimit int64
}

// CreateResult says whether the report already existed (an OPEN one: a repeat, nothing written) or was reopened
// (a RESOLVED one that the reporter filed again: re-opened and charged like a new report).
type CreateResult struct {
	Existing bool
	Reopened bool
	Attempts int
	// NewHold: this report placed the case's preservation hold (Create then clears the expiries of the case's older
	// reports, applyHold).
	NewHold bool
}

// FirestoreRepo implements Ops, Eraser, Exporter and the report transaction.
type FirestoreRepo struct {
	client *firestore.Client
	quotas *quota.Store

	// cursorKey seals the page tokens of ListCases and ListAppeals (WithCursorKey).
	cursorKey []byte
	// restrictionsChanged is told the account whose accountRestrictions summary a commit replaced; nil: nobody.
	restrictionsChanged func(uid string)
}

// WithRestrictionsChanged has fn called with the account after each commit that rewrote its restrictions summary.
func (r *FirestoreRepo) WithRestrictionsChanged(fn func(uid string)) *FirestoreRepo {
	r.restrictionsChanged = fn
	return r
}

func (r *FirestoreRepo) noteRestrictions(uid string) {
	if r.restrictionsChanged != nil && uid != "" {
		r.restrictionsChanged(uid)
	}
}

// WithCursorKey sets the key of the queues' page tokens (CURSOR_HMAC_KEY). A repo without one lists only the first page.
func (r *FirestoreRepo) WithCursorKey(key []byte) *FirestoreRepo {
	r.cursorKey = key
	return r
}

// NewFirestoreRepo builds the repo on the process-wide Firestore client.
func NewFirestoreRepo(client *firestore.Client, quotas *quota.Store) *FirestoreRepo {
	return &FirestoreRepo{client: client, quotas: quotas}
}

// Repo is the storage seam service.go depends on; unit tests use an in-memory fake.
type Repo interface {
	// Create writes the report and charges the quota in one transaction, unless the report doc exists and is OPEN
	// (a repeat: Existing=true, nothing written, no charge). A RESOLVED report is reopened in the same transaction
	// (Reopened=true: status OPEN, reason/note/evidence replaced, the resolution fields and expireAt
	// removed, quota charged), so a reporter who sees the problem again is not silently dropped. It reads the report and the
	// quotas (only the report on a repeat); a MESSAGE report also writes the evidence child.
	Create(ctx context.Context, p CreateParams) (CreateResult, error)
	// IsOpen reports whether report id exists and is OPEN. The service uses it to answer a
	// replay from a reporter whose quota is spent with AlreadyReported instead of QUOTA_EXCEEDED (rule 4).
	IsOpen(ctx context.Context, id string) (bool, error)
}

var _ Repo = (*FirestoreRepo)(nil)

type evidenceDoc struct {
	Text          string    `firestore:"text"`
	AuthorHandle  string    `firestore:"authorHandle"`
	MediaIDs      []string  `firestore:"mediaIds"`
	PostCreatedAt time.Time `firestore:"postCreatedAt"`
	// OriginalPostID is additive: present only on a repost report (the id of the original the other fields copy).
	OriginalPostID string `firestore:"originalPostId,omitempty"`
	// ACCOUNT reports only; additive and omitempty, so a POST report keeps its shape. The whole
	// evidence map is index-exempt.
	DisplayName string `firestore:"displayName,omitempty"`
	Bio         string `firestore:"bio,omitempty"`
	Location    string `firestore:"location,omitempty"`
	Website     string `firestore:"website,omitempty"`
	AvatarURL   string `firestore:"avatarUrl,omitempty"`
	// A report filed while the profile banner existed may also hold evidence.bannerUrl; it is no longer decoded and
	// leaves with the report's retention.
	// LIST reports only; additive and omitempty. Inside the index-exempt evidence map.
	ListName        string `firestore:"listName,omitempty"`
	ListDescription string `firestore:"listDescription,omitempty"`
	// COMMUNITY reports only; additive and omitempty, inside the index-exempt evidence map.
	CommunityName        string          `firestore:"communityName,omitempty"`
	CommunityDescription string          `firestore:"communityDescription,omitempty"`
	CommunityRules       []communityRule `firestore:"communityRules,omitempty"`
	// BEACON reports only; additive and omitempty, inside the index-exempt evidence map.
	BeaconTitle   string `firestore:"beaconTitle,omitempty"`
	BeaconDetails string `firestore:"beaconDetails,omitempty"`
	BeaconVenue   string `firestore:"beaconVenue,omitempty"`
	// Article-root POST reports only; additive and omitempty, inside the index-exempt evidence map.
	ArticleID            string `firestore:"articleId,omitempty"`
	ArticleTitle         string `firestore:"articleTitle,omitempty"`
	ArticleRevision      int64  `firestore:"articleRevision,omitempty"`
	ArticleBody          string `firestore:"articleBody,omitempty"`
	ArticleBodyTruncated bool   `firestore:"articleBodyTruncated,omitempty"`
	// The reported post's poll labels; additive, omitempty.
	PollChoices []string `firestore:"pollChoices,omitempty"`
}

// communityRule is one rule of a COMMUNITY report's evidence.
type communityRule struct {
	Title string `firestore:"title"`
	Text  string `firestore:"text"`
}

func ruleDocs(in []CommunityRule) []communityRule {
	if len(in) == 0 {
		return nil
	}
	out := make([]communityRule, len(in))
	for i, r := range in {
		out[i] = communityRule(r)
	}
	return out
}

func ruleOut(in []communityRule) []CommunityRule {
	if len(in) == 0 {
		return nil
	}
	out := make([]CommunityRule, len(in))
	for i, r := range in {
		out[i] = CommunityRule(r)
	}
	return out
}

type reportDoc struct {
	ReporterID     string       `firestore:"reporterId"`
	TargetType     string       `firestore:"targetType"`
	TargetID       string       `firestore:"targetId"`
	TargetOwnerID  string       `firestore:"targetOwnerId"`
	Reason         string       `firestore:"reason"`
	Note           string       `firestore:"note"`
	Status         string       `firestore:"status"`
	Evidence       *evidenceDoc `firestore:"evidence,omitempty"`
	CreatedAt      time.Time    `firestore:"createdAt"`
	ResolvedAt     *time.Time   `firestore:"resolvedAt,omitempty"`
	Resolution     string       `firestore:"resolution,omitempty"`
	ResolutionNote string       `firestore:"resolutionNote,omitempty"`
	ExpireAt       *time.Time   `firestore:"expireAt,omitempty"`
	// CaseID links the report to moderationCases/{caseId}; ReporterAge is the reporter's account age bucket at filing
	// (all a moderator learns about the reporter). Both additive: reports filed before cases have neither until
	// `opsctl reports backfill-cases`.
	CaseID      string `firestore:"caseId,omitempty"`
	ReporterAge string `firestore:"reporterAge,omitempty"`
	// LinkFlags are the server-computed link signals of the evidence (linkrisk.go).
	LinkFlags      []string `firestore:"linkFlags,omitempty"`
	DeviceHash     string   `firestore:"deviceHash,omitempty"`
	SubnetHash     string   `firestore:"subnetHash,omitempty"`
	ReporterWeight float64  `firestore:"reporterWeight,omitempty"`
	HeldByLockdown bool     `firestore:"heldByLockdown,omitempty"`
}

func flagStrings(fs []LinkFlag) []string {
	if len(fs) == 0 {
		return nil
	}
	out := make([]string, len(fs))
	for i, f := range fs {
		out[i] = string(f)
	}
	return out
}

func flagsOf(ss []string) []LinkFlag {
	if len(ss) == 0 {
		return nil
	}
	out := make([]LinkFlag, len(ss))
	for i, f := range ss {
		out[i] = LinkFlag(f)
	}
	return out
}

func toDoc(r Report) reportDoc {
	d := reportDoc{
		ReporterID: r.ReporterID, TargetType: string(r.TargetType), TargetID: r.TargetID, TargetOwnerID: r.TargetOwnerID,
		Reason: string(r.Reason), Note: r.Note, Status: string(r.Status), CreatedAt: r.CreatedAt,
		CaseID: r.CaseID, ReporterAge: string(r.ReporterAge), LinkFlags: flagStrings(r.LinkFlags),
		DeviceHash: r.DeviceHash, SubnetHash: r.SubnetHash, ReporterWeight: r.ReporterWeight, HeldByLockdown: r.HeldByLockdown,
	}
	if r.Evidence != nil {
		ids := r.Evidence.MediaIDs
		if ids == nil {
			ids = []string{}
		}
		d.Evidence = &evidenceDoc{Text: r.Evidence.Text, AuthorHandle: r.Evidence.AuthorHandle, MediaIDs: ids, PostCreatedAt: r.Evidence.PostCreatedAt,
			OriginalPostID: r.Evidence.OriginalPostID, DisplayName: r.Evidence.DisplayName, Bio: r.Evidence.Bio,
			Location: r.Evidence.Location, Website: r.Evidence.Website, AvatarURL: r.Evidence.AvatarURL,
			PollChoices: r.Evidence.PollChoices, ListName: r.Evidence.ListName, ListDescription: r.Evidence.ListDescription,
			CommunityName: r.Evidence.CommunityName, CommunityDescription: r.Evidence.CommunityDescription, CommunityRules: ruleDocs(r.Evidence.CommunityRules),
			BeaconTitle: r.Evidence.BeaconTitle, BeaconDetails: r.Evidence.BeaconDetails, BeaconVenue: r.Evidence.BeaconVenue,
			ArticleID: r.Evidence.ArticleID, ArticleTitle: r.Evidence.ArticleTitle, ArticleRevision: r.Evidence.ArticleRevision,
			ArticleBody: r.Evidence.ArticleBody, ArticleBodyTruncated: r.Evidence.ArticleBodyTruncated}
		if r.TargetType.hasEvidenceChild() {
			d.Evidence.Text = "" // the text lives in the child document
		}
	}
	return d
}

func (d reportDoc) toReport(id string) Report {
	r := Report{
		ID: id, ReporterID: d.ReporterID, TargetType: TargetType(d.TargetType), TargetID: d.TargetID,
		TargetOwnerID: d.TargetOwnerID, Reason: Reason(d.Reason), Note: d.Note, Status: Status(d.Status),
		CreatedAt: d.CreatedAt.UTC(), Resolution: Resolution(d.Resolution), ResolutionNote: d.ResolutionNote,
		CaseID: d.CaseID, ReporterAge: ReporterAge(d.ReporterAge), LinkFlags: flagsOf(d.LinkFlags),
		DeviceHash: d.DeviceHash, SubnetHash: d.SubnetHash, ReporterWeight: d.ReporterWeight, HeldByLockdown: d.HeldByLockdown,
	}
	if d.Evidence != nil {
		r.Evidence = &Evidence{Text: d.Evidence.Text, AuthorHandle: d.Evidence.AuthorHandle,
			MediaIDs: d.Evidence.MediaIDs, PostCreatedAt: d.Evidence.PostCreatedAt.UTC(),
			OriginalPostID: d.Evidence.OriginalPostID, DisplayName: d.Evidence.DisplayName, Bio: d.Evidence.Bio,
			Location: d.Evidence.Location, Website: d.Evidence.Website, AvatarURL: d.Evidence.AvatarURL,
			PollChoices: d.Evidence.PollChoices, ListName: d.Evidence.ListName, ListDescription: d.Evidence.ListDescription,
			CommunityName: d.Evidence.CommunityName, CommunityDescription: d.Evidence.CommunityDescription, CommunityRules: ruleOut(d.Evidence.CommunityRules),
			BeaconTitle: d.Evidence.BeaconTitle, BeaconDetails: d.Evidence.BeaconDetails, BeaconVenue: d.Evidence.BeaconVenue,
			ArticleID: d.Evidence.ArticleID, ArticleTitle: d.Evidence.ArticleTitle, ArticleRevision: d.Evidence.ArticleRevision,
			ArticleBody: d.Evidence.ArticleBody, ArticleBodyTruncated: d.Evidence.ArticleBodyTruncated}
	}
	if d.ResolvedAt != nil {
		r.ResolvedAt = d.ResolvedAt.UTC()
	}
	if d.ExpireAt != nil {
		r.ExpireAt = d.ExpireAt.UTC()
	}
	return r
}

func (r *FirestoreRepo) ref(id string) *firestore.DocumentRef {
	return r.client.Collection(reportsCollection).Doc(id)
}

// evidenceRef is reports/{id}/evidence/message.
func (r *FirestoreRepo) evidenceRef(id string) *firestore.DocumentRef {
	return r.ref(id).Collection(evidenceSubcollection).Doc(messageEvidenceDoc)
}

// evidenceChild is the child document: the copied message text and the instant the TTL policy deletes it. The text
// is index-exempt (fieldOverride on the collection group "evidence") and is never logged.
//
// An encrypted message's report adds encrypted = true, verified (present only when true: a missing field reads as NOT
// verified) and sharedPostId (the disclosed id, when there was one). A plaintext report's child keeps its two fields.
// Nothing else of the reporter's payload is stored (no report_key, no raw bytes) and never the ciphertext or the commitment.
type evidenceChild struct {
	Text string `firestore:"text"`
	// ExpireAt is absent while the report's case is under a preservation hold.
	ExpireAt     *time.Time `firestore:"expireAt,omitempty"`
	Encrypted    bool       `firestore:"encrypted,omitempty"`
	Verified     bool       `firestore:"verified,omitempty"`
	SharedPostID string     `firestore:"sharedPostId,omitempty"`
	// Undecodable: verified bytes that are not well-formed protobuf (text empty). Present only when true.
	Undecodable bool `firestore:"undecodable,omitempty"`
	// Edits are the disclosed edits of an encrypted message (index-exempt like Text). Absent when there are none.
	Edits []evidenceEdit `firestore:"edits,omitempty"`
}

// evidenceEdit is one disclosed edit. Verified and Undecodable are present only when true, as on evidenceChild.
type evidenceEdit struct {
	Text        string    `firestore:"text"`
	SentAt      time.Time `firestore:"sentAt,omitempty"`
	Verified    bool      `firestore:"verified,omitempty"`
	Undecodable bool      `firestore:"undecodable,omitempty"`
}

func editsToDoc(edits []MessageEditEvidence) []evidenceEdit {
	var out []evidenceEdit
	for _, e := range edits {
		out = append(out, evidenceEdit(e))
	}
	return out
}

func editsFromDoc(edits []evidenceEdit) []MessageEditEvidence {
	var out []MessageEditEvidence
	for _, e := range edits {
		out = append(out, MessageEditEvidence(e))
	}
	return out
}

// Create implements Repo.
func (r *FirestoreRepo) Create(ctx context.Context, p CreateParams) (CreateResult, error) {
	if r.quotas == nil {
		return CreateResult{}, errors.New("moderation: repo has no quota store")
	}
	p.Report.CaseID = CaseID(p.Report.TargetType, p.Report.TargetID)
	ctx, cancel := context.WithTimeout(ctx, txTimeout)
	defer cancel()
	var res CreateResult
	attempts, err := store.RunTransaction(ctx, r.client, func(ctx context.Context, tx *firestore.Transaction) error {
		res = CreateResult{}
		snap, err := tx.Get(r.ref(p.Report.ID))
		reopen := false
		prevResolution := ""
		switch {
		case err == nil:
			var cur reportDoc
			if err := snap.DataTo(&cur); err != nil {
				return fmt.Errorf("moderation: decode report: %w", err)
			}
			if Status(cur.Status) != StatusResolved {
				res.Existing = true
				return nil
			}
			reopen = true
			prevResolution = cur.Resolution
		case status.Code(err) != codes.NotFound:
			return fmt.Errorf("moderation: get report: %w", err)
		}
		qrec, err := r.quotas.Get(ctx, tx, p.Report.ReporterID)
		if err != nil {
			return fmt.Errorf("moderation: quota lookup: %w", err)
		}
		// The target's case is read before any write (Firestore: all reads first) and folded in below.
		cs, err := r.readCaseTx(tx, CaseID(p.Report.TargetType, p.Report.TargetID))
		if err != nil {
			return err
		}
		b := store.NewFirestoreTxBatch(tx)
		if err := quota.CheckAndReserve(b, r.quotas.Ref(p.Report.ReporterID), qrec, quota.Reports, p.QuotaLimit); err != nil {
			return err
		}
		if reopen {
			res.Reopened = true
			b.Update(r.ref(p.Report.ID), reopenUpdates(p.Report))
			// The decision being reopened stays in the audit log (its REPORT_RESOLVED entry); this entry records the
			// reopen itself. The reporter is never named in the log.
			if err := r.writeAudit(b, AuditEntry{
				Actor: Actor{Kind: ActorReporter}, Action: AuditReportReopened, TargetType: p.Report.TargetType, TargetID: p.Report.TargetID,
				ReportID: p.Report.ID, ReasonCode: string(p.Report.Reason), PriorState: reportState(StatusResolved, Resolution(prevResolution)),
				NewState: string(StatusOpen), At: p.Report.CreatedAt,
			}); err != nil {
				return err
			}
		} else {
			b.Create(r.ref(p.Report.ID), toDoc(p.Report))
		}
		held := r.writeCaseForReport(b, cs, p.Report, !reopen)
		res.NewHold = held && !cs.c.Hold
		if res.NewHold {
			if err := r.writeAudit(b, AuditEntry{Actor: Actor{Kind: ActorReporter}, Action: AuditHoldPlaced,
				TargetType: p.Report.TargetType, TargetID: p.Report.TargetID, ReportID: p.Report.ID, ReasonCode: HoldChildSafety,
				NewState: "HELD", At: p.Report.CreatedAt}); err != nil {
				return err
			}
		}
		// The private text of a MESSAGE report goes to a child document with its own TTL (a full Set, so a reopen
		// replaces the old copy and a leftover of a TTL-deleted parent cannot make the write fail). Under a
		// preservation hold it has no expiry.
		if p.Report.TargetType.hasEvidenceChild() && p.Report.Evidence != nil {
			ev := p.Report.Evidence
			var exp *time.Time
			if !held {
				exp = optTime(p.Report.CreatedAt.Add(MessageEvidenceRetention))
			}
			b.Set(r.evidenceRef(p.Report.ID), evidenceChild{Text: ev.Text,
				ExpireAt:  exp,
				Encrypted: ev.MessageEncrypted, Verified: ev.MessageEncrypted && ev.MessageVerified, SharedPostID: ev.SharedPostID,
				Undecodable: ev.MessageEncrypted && ev.MessageUndecodable, Edits: editsToDoc(ev.MessageEdits)})
		}
		return b.Err()
	})
	res.Attempts = attempts
	if err != nil {
		return CreateResult{Attempts: attempts}, err
	}
	if res.NewHold {
		// The hold is recorded on the case (and audited) in the transaction; clearing the expiries of the case's older
		// reports follows. A failure is logged and alerted on, not returned: the report itself is written, and
		// `opsctl reports hold` re-applies the hold idempotently.
		caseID := CaseID(p.Report.TargetType, p.Report.TargetID)
		if err := r.applyHold(ctx, caseID); err != nil {
			slog.ErrorContext(ctx, "moderation_hold_apply_failed", "case_id", caseID, "error", err)
		}
	}
	return res, nil
}

// IsOpen implements Repo.
func (r *FirestoreRepo) IsOpen(ctx context.Context, id string) (bool, error) {
	ctx, cancel := context.WithTimeout(ctx, txTimeout)
	defer cancel()
	snap, err := r.ref(id).Get(ctx)
	if err != nil {
		if status.Code(err) == codes.NotFound {
			return false, nil
		}
		return false, fmt.Errorf("moderation: get report: %w", err)
	}
	var d reportDoc
	if err := snap.DataTo(&d); err != nil {
		return false, fmt.Errorf("moderation: decode report: %w", err)
	}
	return Status(d.Status) == StatusOpen, nil
}

// reopenUpdates turns a RESOLVED report back into the OPEN report rep describes. The reporter, target and owner
// are unchanged (they are in the id) and so is createdAt (the case keeps its place in the oldest-first queue); the
// resolution fields and the retention TTL go away so the report is not deleted under the moderator.
func reopenUpdates(rep Report) []firestore.Update {
	d := toDoc(rep)
	u := []firestore.Update{
		{Path: "status", Value: string(StatusOpen)},
		{Path: "reason", Value: d.Reason},
		{Path: "note", Value: d.Note},
		{Path: "resolvedAt", Value: firestore.Delete},
		{Path: "resolution", Value: firestore.Delete},
		{Path: "resolutionNote", Value: firestore.Delete},
		{Path: "expireAt", Value: firestore.Delete},
		{Path: "caseId", Value: d.CaseID},
		{Path: "reporterAge", Value: d.ReporterAge},
	}
	if d.LinkFlags != nil {
		u = append(u, firestore.Update{Path: "linkFlags", Value: d.LinkFlags})
	} else {
		u = append(u, firestore.Update{Path: "linkFlags", Value: firestore.Delete})
	}
	if d.Evidence != nil {
		u = append(u, firestore.Update{Path: "evidence", Value: d.Evidence})
	} else {
		u = append(u, firestore.Update{Path: "evidence", Value: firestore.Delete})
	}
	return u
}

// List implements Ops. For OPEN it reads the urgent reasons first (one query on status, reason and createdAt), then
// fills the page with the oldest open reports, skipping any already listed. The urgent query needs the composite
// index on (status, reason, createdAt); until that index is built the query fails with FAILED_PRECONDITION and the
// list falls back to oldest first rather than failing.
func (r *FirestoreRepo) List(ctx context.Context, st Status, limit int) ([]Report, error) {
	limit = limits.Clamp(limit, DefaultListLimit, MaxListLimit)
	col := r.client.Collection(reportsCollection)
	out := make([]Report, 0, limit)
	seen := make(map[string]bool, limit)
	if st == StatusOpen {
		urgent := make([]string, len(UrgentReasons))
		for i, u := range UrgentReasons {
			urgent[i] = string(u)
		}
		q := col.Where("status", "==", string(st)).Where("reason", "in", urgent).
			OrderBy("createdAt", firestore.Asc).OrderBy(firestore.DocumentID, firestore.Asc).Limit(limit)
		got, err := r.listQuery(ctx, q, seen)
		switch {
		case status.Code(err) == codes.FailedPrecondition:
			slog.WarnContext(ctx, "moderation_urgent_index_missing")
		case err != nil:
			return nil, fmt.Errorf("moderation: list urgent reports: %w", err)
		default:
			out = append(out, got...)
		}
	}
	if len(out) >= limit {
		return out[:limit], nil
	}
	// Reports already listed can come back here; ask for enough to fill the page after skipping them.
	q := col.Where("status", "==", string(st)).
		OrderBy("createdAt", firestore.Asc).OrderBy(firestore.DocumentID, firestore.Asc).
		Limit(min(limit+len(out), MaxListLimit*2))
	rest, err := r.listQuery(ctx, q, seen)
	if err != nil {
		return nil, fmt.Errorf("moderation: list reports: %w", err)
	}
	out = append(out, rest...)
	if len(out) > limit {
		out = out[:limit]
	}
	return out, nil
}

// listQuery runs q and decodes its reports, skipping ids in seen and adding the rest to it. A query error is returned
// unwrapped (a decode error is wrapped).
func (r *FirestoreRepo) listQuery(ctx context.Context, q firestore.Query, seen map[string]bool) ([]Report, error) {
	docs, err := q.Documents(ctx).GetAll()
	if err != nil {
		return nil, err // unwrapped: the caller reads its gRPC code
	}
	out := make([]Report, 0, len(docs))
	for _, s := range docs {
		if seen[s.Ref.ID] {
			continue
		}
		var d reportDoc
		if err := s.DataTo(&d); err != nil {
			return nil, fmt.Errorf("moderation: decode report %s: %w", s.Ref.ID, err)
		}
		seen[s.Ref.ID] = true
		out = append(out, d.toReport(s.Ref.ID))
	}
	return out, nil
}

// Get implements Ops.
func (r *FirestoreRepo) Get(ctx context.Context, id string) (Report, error) {
	if id == "" {
		return Report{}, ErrNotFound
	}
	s, err := r.ref(id).Get(ctx)
	if err != nil {
		if status.Code(err) == codes.NotFound {
			return Report{}, ErrNotFound
		}
		return Report{}, fmt.Errorf("moderation: get report %s: %w", id, err)
	}
	var d reportDoc
	if err := s.DataTo(&d); err != nil {
		return Report{}, fmt.Errorf("moderation: decode report %s: %w", id, err)
	}
	rep := d.toReport(id)
	// A MESSAGE report's text is in the child document; gone = its TTL ran.
	if rep.TargetType.hasEvidenceChild() && rep.Evidence != nil {
		cs, err := r.evidenceRef(id).Get(ctx)
		switch {
		case err == nil:
			var c evidenceChild
			if err := cs.DataTo(&c); err != nil {
				return Report{}, fmt.Errorf("moderation: decode report evidence %s: %w", id, err)
			}
			rep.Evidence.Text = c.Text
			rep.Evidence.MessageEncrypted, rep.Evidence.MessageVerified, rep.Evidence.SharedPostID = c.Encrypted, c.Encrypted && c.Verified, c.SharedPostID
			rep.Evidence.MessageUndecodable = c.Encrypted && c.Undecodable
			rep.Evidence.MessageEdits = editsFromDoc(c.Edits)
		case status.Code(err) == codes.NotFound:
			rep.Evidence.TextExpired = true
		default:
			return Report{}, fmt.Errorf("moderation: get report evidence %s: %w", id, err)
		}
	}
	return rep, nil
}

// Resolve implements Ops: one transaction that re-reads the actor's staff role, the report and (MESSAGE) its evidence
// child, then writes the resolution and its REPORT_RESOLVED audit entry together. An already resolved report writes
// nothing: the same resolution is an idempotent success, a different one is ErrResolutionConflict (two moderators raced).
// A MESSAGE report's evidence child is shortened to resolvedAt + Retention when it would outlive that.
func (r *FirestoreRepo) Resolve(ctx context.Context, actor Actor, id string, res Resolution, note string, now time.Time) (Report, error) {
	if !res.Valid() {
		return Report{}, fmt.Errorf("moderation: invalid resolution %q", res)
	}
	if id == "" {
		return Report{}, ErrNotFound
	}
	if actor.Kind != ActorStaff {
		return Report{}, fmt.Errorf("%w (%s)", ErrNotStaff, PermResolveReports)
	}
	var out Report
	_, err := store.RunTransaction(ctx, r.client, func(ctx context.Context, tx *firestore.Transaction) error {
		role, err := r.readStaffTx(tx, actor.UID)
		if err != nil {
			return err
		}
		actor := StaffActor(actor.UID, role)
		if err := Authorize(actor, PermResolveReports); err != nil {
			return err
		}
		s, err := tx.Get(r.ref(id))
		if err != nil {
			if status.Code(err) == codes.NotFound {
				return ErrNotFound
			}
			return fmt.Errorf("moderation: get report %s: %w", id, err)
		}
		var d reportDoc
		if err := s.DataTo(&d); err != nil {
			return fmt.Errorf("moderation: decode report %s: %w", id, err)
		}
		if Status(d.Status) == StatusResolved {
			out = d.toReport(id)
			if Resolution(d.Resolution) != res {
				return ErrResolutionConflict
			}
			return nil
		}
		// Read the child before any write; it must not outlive the report (a TTL'd parent does not delete it).
		var child *evidenceChild
		if TargetType(d.TargetType).hasEvidenceChild() {
			cs, err := tx.Get(r.evidenceRef(id))
			switch {
			case err == nil:
				var c evidenceChild
				if err := cs.DataTo(&c); err != nil {
					return fmt.Errorf("moderation: decode report evidence %s: %w", id, err)
				}
				child = &c
			case status.Code(err) != codes.NotFound:
				return fmt.Errorf("moderation: get report evidence %s: %w", id, err)
			}
		}
		// Keep the report's case in step: resolving its last OPEN report closes it (one pipeline, whether the report
		// was resolved here or through the console's ResolveCase).
		// A report of a case under a preservation hold keeps no expiry (and its evidence's is not shortened).
		var closeCase *caseSnapshot
		held := false
		if d.CaseID != "" {
			cs, err := r.readCaseTx(tx, d.CaseID)
			if err != nil {
				return err
			}
			held = cs.exists && cs.c.Hold
			if cs.exists && cs.c.State.Open() {
				others, err := tx.Documents(r.client.Collection(reportsCollection).Where("caseId", "==", d.CaseID).
					Where("status", "==", string(StatusOpen)).Limit(2)).GetAll()
				if err != nil {
					return fmt.Errorf("moderation: open reports of case: %w", err)
				}
				if len(others) == 0 || (len(others) == 1 && others[0].Ref.ID == id) {
					closeCase = &cs
				}
			}
		}
		exp := now.Add(Retention).UTC()
		var expVal any = exp
		if held {
			expVal = firestore.Delete
		}
		at := now.UTC()
		b := store.NewFirestoreTxBatch(tx)
		if closeCase != nil {
			next := closeCase.c.closeByReport(actor, res, now)
			b.Set(r.caseRef(next.ID), toCaseDoc(next))
			if err := r.writeAudit(b, AuditEntry{Actor: actor, Action: AuditCaseResolved, TargetType: next.TargetType, TargetID: next.TargetID,
				ReportID: id, ReasonCode: "REPORT:" + string(res), PriorState: string(closeCase.c.State), NewState: string(next.State), At: at}); err != nil {
				return err
			}
		}
		b.Update(r.ref(id), []firestore.Update{
			{Path: "status", Value: string(StatusResolved)},
			{Path: "resolvedAt", Value: at},
			{Path: "resolution", Value: string(res)},
			{Path: "resolutionNote", Value: note},
			{Path: "expireAt", Value: expVal},
		})
		if child != nil && !held && child.ExpireAt != nil && child.ExpireAt.After(exp) {
			b.Update(r.evidenceRef(id), []firestore.Update{{Path: "expireAt", Value: exp}})
		}
		if err := r.writeAudit(b, AuditEntry{
			Actor: actor, Action: AuditReportResolved, TargetType: TargetType(d.TargetType), TargetID: d.TargetID, ReportID: id,
			ReasonCode: string(res), PriorState: reportState(Status(d.Status), Resolution(d.Resolution)),
			NewState: reportState(StatusResolved, res), Note: note, At: at,
		}); err != nil {
			return err
		}
		if err := b.Err(); err != nil {
			return err
		}
		d.Status, d.ResolvedAt, d.Resolution, d.ResolutionNote, d.ExpireAt = string(StatusResolved), &at, string(res), note, &exp
		if held {
			d.ExpireAt = nil
		}
		out = d.toReport(id)
		return nil
	})
	if errors.Is(err, ErrResolutionConflict) {
		return out, err
	}
	if err != nil {
		return Report{}, err
	}
	return out, nil
}

// PurgeReporter implements Eraser. One call anonymises one page (<= 500) in one batch; updated documents leave
// the query, so a crash or a concurrent run converges.
func (r *FirestoreRepo) PurgeReporter(ctx context.Context, uid string, cp Checkpoint) (Checkpoint, bool, error) {
	docs, err := r.client.Collection(reportsCollection).Where("reporterId", "==", uid).
		Select("status").Limit(opsPage).Documents(ctx).GetAll()
	if err != nil {
		return cp, false, fmt.Errorf("moderation: purge %s: query: %w", logger.HashUID(uid), err)
	}
	if len(docs) == 0 {
		// The reports are done: the staff role and the account's identifiers in the audit log go next.
		return r.purgeStaffAndAudit(ctx, uid, cp)
	}
	b := store.NewFirestoreBatch(r.client)
	for _, s := range docs {
		updates := []firestore.Update{{Path: "reporterId", Value: ""}}
		// A resolved report is retained only as safety evidence about the target; the deleted reporter's
		// free-text note is not needed for that, so it goes with the identity. An OPEN report keeps its note
		// (the moderator still has to read it).
		if st, err := s.DataAt("status"); err == nil && st == string(StatusResolved) {
			updates = append(updates, firestore.Update{Path: "note", Value: ""})
		}
		b.Update(s.Ref, updates)
	}
	if err := b.Commit(ctx); err != nil {
		return cp, false, fmt.Errorf("moderation: purge %s: %w", logger.HashUID(uid), err)
	}
	next := Checkpoint{Cleared: cp.Cleared + len(docs)}
	slog.InfoContext(ctx, "moderation_purge_batch", "uid_hash", logger.HashUID(uid), "reports", len(docs), "cleared_total", next.Cleared)
	if len(docs) < opsPage {
		return r.purgeStaffAndAudit(ctx, uid, next)
	}
	return next, false, nil
}
