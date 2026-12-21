package media

import (
	"context"
	"encoding/base64"
	"encoding/binary"
	"errors"
	"fmt"
	"sync"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/mw"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/objstore"
)

// The Error Reporting operations of the two goroutine kinds below.
const (
	finalizeWorkerOp = "media/finalize_worker"
	screenWorkerOp   = "media/screen_worker"
)

// FinalizeUpload implements Service.
func (s *service) FinalizeUpload(ctx context.Context, uid string, items []FinalizeItem) (_ []Result, err error) {
	logger.SetRequestField(ctx, fieldOp, "finalize_upload")
	defer func() {
		if err != nil {
			noteRejected(ctx, err)
		}
	}()
	if err := validateFinalize(items); err != nil {
		return nil, err
	}
	ids := make([]string, len(items))
	for i, it := range items {
		ids[i] = it.MediaID
	}
	logger.SetRequestField(ctx, fieldImages, len(items))
	docs, err := s.Repo.GetMany(ctx, ids)
	if err != nil {
		return nil, logger.RedactErr(fmt.Errorf("media: finalize: load: %w", err), uid)
	}
	for _, id := range ids {
		if d, ok := docs[id]; !ok || d.OwnerID != uid {
			return nil, notFound()
		}
	}
	logger.SetRequestField(ctx, fieldPurpose, finalizePurpose(docs, ids))
	logger.SetRequestField(ctx, fieldContentType, finalizeContentType(docs, ids))

	results := make([]Result, len(items))
	var (
		wg      sync.WaitGroup
		mu      sync.Mutex
		firstEr error
		units   int64
	)
	for i, it := range items {
		wg.Add(1)
		go func() {
			defer wg.Done()
			r, spent, err := s.finalizeShared(ctx, uid, docs[it.MediaID], it.Blurhash)
			mu.Lock()
			defer mu.Unlock()
			units += spent
			if err != nil && firstEr == nil {
				firstEr = err
			}
			results[i] = r
		}()
	}
	wg.Wait()
	// The Vision counter (scripts/cost-vision.sh and the monthly ceiling read it): record what was actually spent even when another item failed.
	// A failed write is logged and the screened image is still published.
	if units > 0 {
		// Detached from the request (H-1): a client that hangs up after Vision answered must not hide the spend from the meter.
		vctx, vcancel := context.WithTimeout(context.WithoutCancel(ctx), claimReleaseTimeout)
		defer vcancel()
		month := monthKey(s.Now())
		if err := s.Repo.AddVisionUnits(vctx, month, units); err != nil {
			s.Log.WarnContext(ctx, "vision_counter_write_failed", append([]any{"units", units, "error", logger.CauseChain(err)}, logger.TraceAttrs(ctx)...)...)
		}
		s.noteMonthUnits(month, units) // spent either way: the ceiling counts it even when the write failed
	}
	logger.SetRequestField(ctx, fieldVisionUnits, units)
	if firstEr != nil {
		return nil, firstEr
	}
	var ready, rejected int
	for _, r := range results {
		switch r.Status {
		case StatusReady:
			ready++
		case StatusRejected:
			rejected++
		}
	}
	logger.SetRequestField(ctx, fieldReady, ready)
	logger.SetRequestField(ctx, fieldRejected, rejected)
	logger.SetRequestField(ctx, fieldOutcome, "finalized")
	return results, nil
}

// finalizePurpose is the purpose to log for a finalize: the shared one, or "MIXED" (a post batch never mixes
// purposes in practice; a client could ask). Enum values only.
func finalizePurpose(docs map[string]*Doc, ids []string) string {
	p := ""
	for _, id := range ids {
		switch d := docs[id].Purpose; {
		case p == "":
			p = d
		case p != d:
			return "MIXED"
		}
	}
	return p
}

func validateFinalize(items []FinalizeItem) error {
	if len(items) == 0 || len(items) > MaxUploadBatch {
		return apierr.Validation("items", "1 to 4 items are required")
	}
	seen := make(map[string]struct{}, len(items))
	for i, it := range items {
		if !mediaIDPattern.MatchString(it.MediaID) {
			return apierr.Validation(fmt.Sprintf("items[%d].media_id", i), "media_id must be a 19-digit media id")
		}
		if _, dup := seen[it.MediaID]; dup {
			return apierr.Validation(fmt.Sprintf("items[%d].media_id", i), "media_id appears twice")
		}
		seen[it.MediaID] = struct{}{}
		if !blurhashPattern.MatchString(it.Blurhash) {
			return apierr.Validation(fmt.Sprintf("items[%d].blurhash", i), "blurhash must be at most 64 BlurHash characters")
		}
	}
	return nil
}

// screeningClaimTTL is how long a FinalizeUpload owns the SafeSearch spend for one image (M-3). It is far above a
// healthy run (two parallel Vision calls with a 10 s deadline each, then two copies) and short enough that a call
// that died holding the claim blocks a client retry for at most this long. A run that outlives it is not unsafe: a
// second call may claim and screen again, and the first one's Resolve then loses its UpdateTime precondition and
// converges on the second's result (the pre-fix behaviour, now the rare case).
//
// A GIF takes longer. The claim window (from the claim write to the release or the resolve) covers a 5 s object read, a 2 s sampling
// deadline, the Vision calls (10 s each, in parallel) and the two copies, resolve and deletes: about 17 s of timeouts plus those ordinary calls.
// The request is longer than the claim window by what comes BEFORE the claim (moved the GIF slot wait there): verify's four object calls, the
// units charge and the slot wait of up to 5 s. Adding those up, a GIF whose every step ran to its timeout would need about 22 s or more, but the
// request's own deadline is the 20 s finalizeDeadline (server.go), and that binds first: it ends the request, and with it the claim window, at 20 s
// from the start, well under this 30 s TTL and under Cloud Run's 30 s request timeout. What the slot wait takes is taken from the Vision calls,
// which get the lesser of their own 10 s and what is left (about 8 s in that worst case): screenAll does not start them with under minVisionBudget (3 s)
// left, so the tail costs a retry, not units (L-3; the founder decided to measure that worst case
// before raising the deadline). A GIF that runs past the TTL degrades exactly as described above: it is correct, only the double-spend guard is lost.
const screeningClaimTTL = 30 * time.Second

// claimReleaseTimeout bounds the best-effort release of a claim after a failed attempt. It runs on a context cut off
// from the request's cancellation so a client that hung up does not leave the image locked.
const claimReleaseTimeout = 3 * time.Second

// flightResult is what a same-instance finalize flight shares: the leader's result and the Vision units it spent.
type flightResult struct {
	r     Result
	spent int64
}

// finalizeShared is finalizeOne behind a per-instance single-flight keyed by media id (M-3, part a): N
// concurrent calls for one PENDING image on this instance run the verify, claim, screen and publish steps once and
// all receive the leader's result, so a double tap or a client retry is answered READY instead of MEDIA_NOT_READY.
// Only the leader reports the Vision units it spent (the caller adds them to the month's counter), followers report
// 0. A document that is already resolved is answered directly. Other instances are covered by the screening claim
// in finalizeOne. Every caller of one media id has the same uid (FinalizeUpload checks ownership first), so sharing
// the leader's error leaks nothing.
func (s *service) finalizeShared(ctx context.Context, uid string, d *Doc, blurhash string) (Result, int64, error) {
	if d.Status != string(StatusPending) {
		return s.finalizeOne(ctx, uid, d, blurhash)
	}
	led := false
	v, err, _ := s.flight.Do(d.ID, func() (any, error) {
		led = true
		r, spent, err := s.finalizeOne(ctx, uid, d, blurhash)
		return flightResult{r: r, spent: spent}, err
	})
	out, _ := v.(flightResult)
	if !led {
		logger.SetRequestField(ctx, fieldJoined, true)
		out.spent = 0
	}
	return out.r, out.spent, err
}

// recoverWorker, deferred directly in work that runs on a goroutine of its own (the request's recover interceptor does not
// cover those), turns a panic into *err and reports it, so that it fails one call instead of ending the instance and every
// request on it. Only the panic's type is logged: its value may hold a uid.
func (s *service) recoverWorker(ctx context.Context, op, uid string, err *error) {
	if v := recover(); v != nil {
		*err = fmt.Errorf("%s: panic of type %T", op, v)
		mw.ReportError(ctx, s.Log.With(logger.TraceAttrs(ctx)...), op, logger.ScrubErr(*err, uid))
	}
}

// finalizeOne verifies, screens and publishes one image. spent is the Vision units it consumed.
//
// It recovers its own panics: under finalizeShared's singleflight one that escapes is re-raised once per waiting caller,
// and its error text carries the panic value, which may hold a uid.
func (s *service) finalizeOne(ctx context.Context, uid string, d *Doc, blurhash string) (_ Result, spent int64, err error) {
	defer s.recoverWorker(ctx, finalizeWorkerOp, uid, &err)
	if d.Status != string(StatusPending) {
		return s.resultOf(d), 0, nil // idempotent: already READY / REJECTED
	}
	// 0. Another call (usually on another instance: this instance's calls are collapsed by finalizeShared) holds the
	// screening claim: do not verify, charge or screen. The document is read again in case it was resolved since
	// this call loaded it; otherwise the client retries (M-3).
	if d.ScreeningUntil != nil && d.ScreeningUntil.After(s.Now()) {
		return s.screeningElsewhere(ctx, uid, d)
	}
	// 0b. Attempt cap (security H-3, revised later): a document with MEDIA_MAX_SCREEN_ATTEMPTS assessed attempts, or
	// that took MEDIA_MAX_SCREEN_ATTEMPTS + MEDIA_MAX_SCREEN_RETRIES claims, is REJECTED here, before verify, the units cap, the claim and any
	// Vision call, so a looped FinalizeUpload cannot bill forever. Outages and busy slots consume no attempt, only (at most) a retry.
	if which := s.attemptsExhausted(d); which != "" {
		logger.SetRequestField(ctx, fieldAttemptsExhausted, which)
		r, err := s.reject(ctx, d, reasonAttempts)
		return r, 0, err
	}
	// 0c. A video uploaded in parts is assembled into its full object first (no Vision unit, no claim): a part not stored yet
	// is the retryable "not complete", a part that is not what CreateUpload signed is a rejection.
	if len(d.PartMD5s) > 0 {
		reason, err := s.assembleParts(ctx, d)
		if errors.Is(err, errUploadMissing) {
			return s.uploadMissing(ctx, uid, d, false, nil)
		}
		if err != nil {
			return Result{}, 0, logger.RedactErr(err, uid)
		}
		if reason != "" {
			r, err := s.reject(ctx, d, reason)
			return r, 0, err
		}
	}
	// 1. Verify what the signed URL already enforced (defence in depth) and the magic bytes.
	reason, gens, err := s.verify(ctx, d)
	if errors.Is(err, errUploadMissing) {
		return s.uploadMissing(ctx, uid, d, false, nil)
	}
	if err != nil {
		return Result{}, 0, err
	}
	if reason != "" {
		r, err := s.reject(ctx, d, reason)
		return r, 0, err
	}

	// 1a. The per-uid Vision-units cap (media_vision_units_daily, A5.5) is charged with this screening's units BEFORE the claim, so a refusal writes
	// nothing. What is known not to have been billed (unbilled: never sent, or a 429 or 5xx answer) is refunded when the call ends (refundUnits); timeouts, resets and answered calls are not.
	units := s.screenUnits(d)
	// 1a'. The project-wide monthly ceiling (MEDIA_VISION_UNITS_PER_MONTH) comes first: a refusal there charges nothing and writes nothing.
	if err := s.monthCeiling(ctx, units); err != nil {
		return Result{}, 0, err
	}
	unitsCap, err := s.chargeUnits(ctx, uid, units)
	if err != nil {
		return Result{}, 0, err
	}
	refundUnits := units // nothing has been sent yet: the whole charge comes back unless a call below goes out
	defer func() { unitsCap.RefundCtx(ctx, uid, refundUnits) }()

	// 1b. A GIF takes a gifSlot and a video a videoSlot BEFORE the claim (A5.1): a busy slot means no claim and no write, so a client that
	// retries at 2, 4 and 8 s can never burn attempts on it. The slot is released once the contact sheet is encoded (screenGIF, screenVideo),
	// and here on every early return. The two kinds never wait for each other.
	releaseSlot := func() {}
	if d.ContentType == ContentTypeGIF || d.ContentType == ContentTypeMP4 {
		slot := s.gifSlot
		if d.ContentType == ContentTypeMP4 {
			slot = s.videoSlot
		}
		rel, err := s.acquireSlot(ctx, slot)
		switch {
		case errors.Is(err, errScreenBusy):
			logger.SetRequestField(ctx, fieldGifBusy, true)
			if d.ContentType == ContentTypeMP4 {
				return Result{}, 0, mediaNotReady(d.ID, "video checks are busy, please try again shortly")
			}
			return Result{}, 0, mediaNotReady(d.ID, gifMessageBusy)
		case err != nil:
			return Result{}, 0, logger.RedactErr(fmt.Errorf("media: gif slot: %w", err), uid)
		}
		var once sync.Once
		releaseSlot = func() { once.Do(rel) }
		defer releaseSlot()
	}

	// 1c. Claim the image before spending anything (M-3): one UpdateTime-preconditioned write that exactly one
	// concurrent call wins. A loser's precondition fails here, before any Vision call, and it answers like a client
	// that finalized too early (MEDIA_NOT_READY, retryable) or, when the winner has finished, with the winner's result.
	// The write moves the document's UpdateTime, so everything below works on the claimed copy. A failed attempt
	// releases the claim so the client's retry is not locked out for the claim's duration; the release also counts the attempt when the
	// screening produced a valid assessment (assessed, A5.4).
	until := s.Now().UTC().Add(screeningClaimTTL)
	claimedAt, err := s.Repo.ClaimScreening(ctx, d.ID, d.UpdateTime, until)
	switch {
	case errors.Is(err, ErrConflict):
		return s.screeningElsewhere(ctx, uid, d)
	case err != nil:
		return Result{}, 0, logger.RedactErr(fmt.Errorf("media: claim screening: %w", err), uid)
	}
	claimed := *d
	claimed.UpdateTime, claimed.ScreeningUntil = claimedAt, &until
	claimed.ScreenAttempts++
	d = &claimed
	logger.SetRequestField(ctx, fieldScreenClaims, d.ScreenAttempts)
	assessed := false
	defer func() {
		if err != nil {
			s.releaseClaim(ctx, d, assessed)
			if assessed {
				logger.SetRequestField(ctx, fieldScreenAssessed, d.ScreenAssessed+1)
			}
		}
	}()
	// Runs before the defer above, so a panic from here on still releases the claim. The units spent reach the counter only
	// for a panic after screening returns: one inside screening leaves spent at 0 and the daily units refunded, a loss the
	// attempt cap bounds. The recover at the top of this function only sees panics from before the claim.
	defer s.recoverWorker(ctx, finalizeWorkerOp, uid, &err)

	// 2. Moderate: every image is screened, always. Nothing below publishes unless screen returned no error and no
	// blocking verdict; every other outcome is a rejection or a retryable "unavailable" (fail closed). The monthly ceiling and the per-uid
	// units cap above, and the Vision project's own request quota, bound the bill.
	res, err := s.screen(ctx, d, gens, releaseSlot)
	// One "possibly billed" definition for the per-uid cap and the month's counter (H-1, L-1): every call that is not known to be unbilled counts, answered or not,
	// so a deadline or a hung-up client (a call that may have been billed) stays counted, as it does in the per-uid cap.
	// Only calls unbilled() recognises (res.refundable: never sent, or a 429 or 5xx answer) are returned. Over-counts by at most 2 units per honest timeout or reset.
	spent = units - res.refundable
	refundUnits = res.refundable // the per-uid cap refunds the same calls (not timeouts, not resets, not answers)
	assessed = res.valid > 0     // at least one valid assessment: if the doc does not end, this attempt is consumed (A5.2)
	// A blocking verdict is final even when the other call failed (A5.3 row 2): the image is REJECTED, not retried.
	if res.blocked {
		logger.SetRequestField(ctx, fieldScreenOutcome, "rejected_policy")
		r, err := s.reject(ctx, d, reasonPolicy)
		return r, spent, err
	}
	if err != nil {
		// A GIF the sampler refused (D11) is REJECTED with no Vision spend.
		var refusal *gifRefusal
		switch {
		case errors.As(err, &refusal):
			logger.SetRequestField(ctx, fieldScreenOutcome, "rejected_invalid")
			r, rerr := s.reject(ctx, d, refusal.reason)
			return r, spent, rerr
		case errors.Is(err, errGifContended):
			// The decode ran while another screening held the CPU, so its deadline is no evidence of a bomb: retry, 0 units. The claim is
			// released unassessed, which counts it toward MEDIA_MAX_SCREEN_RETRIES (gifscreen.go header).
			logger.SetRequestField(ctx, fieldScreenOutcome, "deadline_contended")
			return Result{}, spent, mediaNotReady(d.ID, gifMessageBusy)
		case isInvalidImage(err):
			// Vision cannot decode the image: no retry can fix it, so it is terminal (the same answer as a bad magic number).
			logger.SetRequestField(ctx, fieldScreenOutcome, "rejected_invalid")
			r, rerr := s.reject(ctx, d, reasonInvalid)
			return r, spent, rerr
		}
		// Vision fetches the private object, so a concurrent finalize that already published and deleted it
		// surfaces here as a screening failure although the image is READY: converge on its result.
		if r, ok := s.resolvedElsewhere(ctx, d); ok {
			return r, spent, nil
		}
		outcome := map[bool]string{true: "assessed", false: "unassessed"}[assessed]
		if errors.Is(err, errNoVisionTime) {
			outcome = fieldOutcomeNoTime
		}
		logger.SetRequestField(ctx, fieldScreenOutcome, outcome)
		return Result{}, spent, screeningUnavailable(logger.RedactErr(err, uid))
	}
	logger.SetRequestField(ctx, fieldScreenOutcome, "ready")

	// 3. Publish: copy into the public bucket, then flip the document, then drop the private copies.
	pub, pubThumb := publicObject(d.ID, d.NameSuffix, extension(d.ContentType)), publicThumbObject(d.ID, d.NameSuffix, extension(d.ThumbType()))
	if err := s.Objects.Publish(ctx, d.UploadPath, gens.full, pub, d.ContentType); err != nil {
		if errors.Is(err, objstore.ErrObjectNotFound) {
			r, _, rerr := s.uploadMissing(ctx, uid, d, true, err)
			return r, spent, rerr
		}
		if errors.Is(err, objstore.ErrGenerationChanged) {
			r, rerr := s.rejectChanged(ctx, d)
			return r, spent, rerr
		}
		return Result{}, spent, logger.RedactErr(fmt.Errorf("media: publish full: %w", err), uid)
	}
	if err := s.Objects.Publish(ctx, d.ThumbUploadPath, gens.thumb, pubThumb, d.ThumbType()); err != nil {
		if errors.Is(err, objstore.ErrObjectNotFound) {
			r, _, rerr := s.uploadMissing(ctx, uid, d, true, err)
			s.dropOrphanedCopies(ctx, d, r, pub)
			return r, spent, rerr
		}
		if errors.Is(err, objstore.ErrGenerationChanged) {
			r, rerr := s.rejectChanged(ctx, d)
			s.dropOrphanedCopies(ctx, d, r, pub)
			return r, spent, rerr
		}
		dctx, dcancel := context.WithTimeout(context.WithoutCancel(ctx), claimReleaseTimeout)
		defer dcancel()
		if derr := s.Objects.DeletePublic(dctx, pub); derr != nil {
			s.Log.WarnContext(ctx, "media_public_delete_failed", append([]any{"error", logger.CauseChain(logger.ScrubErr(derr, d.OwnerID))}, logger.TraceAttrs(ctx)...)...)
		}
		return Result{}, spent, logger.RedactErr(fmt.Errorf("media: publish thumb: %w", err), uid)
	}
	// orphanCheckAt makes the image an orphan-sweep candidate if nothing attaches it within OrphanAfter (orphan_sweep.go).
	err = s.Repo.Resolve(ctx, d.ID, d.UpdateTime, Resolution{
		Status: StatusReady, PublicPath: pub, ThumbPath: pubThumb, Blurhash: blurhash, OrphanCheckAt: s.Now().UTC().Add(OrphanAfter),
	})
	switch {
	case errors.Is(err, ErrConflict):
		r, spent, rerr := s.reload(ctx, uid, d.ID, spent)
		if rerr == nil {
			logger.SetRequestField(ctx, fieldConverged, true)
			s.dropOrphanedCopies(ctx, d, r, pub, pubThumb)
		}
		return r, spent, rerr
	case err != nil:
		dctx, dcancel := context.WithTimeout(context.WithoutCancel(ctx), claimReleaseTimeout)
		defer dcancel()
		for _, p := range []string{pub, pubThumb} {
			if p == "" {
				continue
			}
			if derr := s.Objects.DeletePublic(dctx, p); derr != nil {
				s.Log.WarnContext(ctx, "media_public_delete_failed", append([]any{"error", logger.CauseChain(logger.ScrubErr(derr, d.OwnerID))}, logger.TraceAttrs(ctx)...)...)
			}
		}
		return Result{}, spent, logger.RedactErr(fmt.Errorf("media: resolve: %w", err), uid)
	}
	s.deleteUploads(ctx, d)
	out := *d
	out.Status, out.PublicPath, out.ThumbPath, out.Blurhash = string(StatusReady), pub, pubThumb, blurhash
	return s.resultOf(&out), spent, nil
}

// fieldChangedAfterVerify marks a finalize whose upload object was replaced after verify: REJECTED, nothing published.
const fieldChangedAfterVerify = "changed_after_verify"

// rejectChanged is the REJECTED outcome (reason "invalid") for an upload object that is no longer the generation verify
// approved and screening saw: the swapped bytes were never screened, so they are never published (H-1).
func (s *service) rejectChanged(ctx context.Context, d *Doc) (Result, error) {
	logger.SetRequestField(ctx, fieldChangedAfterVerify, true)
	return s.reject(ctx, d, reasonInvalid)
}

// screeningElsewhere answers a finalize that found another call holding the screening claim, or lost the race for it
// (M-3). It spends nothing and writes nothing: the document is read once and the answer is the
// idempotent result when the other call has finished, otherwise the retryable MEDIA_NOT_READY (uploadMissing with
// afterVerify false), which the client already handles as "try again shortly".
func (s *service) screeningElsewhere(ctx context.Context, uid string, d *Doc) (Result, int64, error) {
	logger.SetRequestField(ctx, fieldBusy, true)
	return s.uploadMissing(ctx, uid, d, false, nil)
}

// releaseClaim clears the screening claim after a failed attempt (best effort). The write is conditional on
// the claim's own UpdateTime, so it never undoes a newer state; when assessed it also increments screenAssessed in the same write; a conflict means the document already moved on
// (another call resolved it, or the claim expired and was retaken) and is not an error. A failure is only logged:
// the claim expires on its own after screeningClaimTTL.
func (s *service) releaseClaim(ctx context.Context, d *Doc, assessed bool) {
	rctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), claimReleaseTimeout)
	defer cancel()
	if err := s.Repo.ReleaseScreening(rctx, d.ID, d.UpdateTime, assessed); err != nil && !errors.Is(err, ErrConflict) {
		s.Log.WarnContext(ctx, "media_claim_release_failed", append([]any{"error", logger.CauseChain(logger.ScrubErr(err, d.OwnerID))}, logger.TraceAttrs(ctx)...)...)
	}
}

// errUploadMissing is verify's signal that a private upload object is not there.
var errUploadMissing = errors.New("media: upload object missing")

// resolvedElsewhere reports the result of a document a concurrent FinalizeUpload already resolved (only
// on error paths). ok is false when the document is still PENDING or cannot be read.
func (s *service) resolvedElsewhere(ctx context.Context, d *Doc) (Result, bool) {
	r, _, err := s.reload(ctx, d.OwnerID, d.ID, 0)
	if err != nil || r.Status == StatusPending {
		return Result{}, false
	}
	logger.SetRequestField(ctx, fieldConverged, true)
	return r, true
}

// dropOrphanedCopies deletes public objects this call copied when the document turned out to be resolved without
// them (REJECTED by the winner: a REJECTED doc has no public path, so nothing else would ever remove them). A
// READY result owns the same deterministic object names, so those are kept.
func (s *service) dropOrphanedCopies(ctx context.Context, d *Doc, r Result, objects ...string) {
	if r.Status == "" || r.Status == StatusPending || r.Ref != nil {
		return
	}
	for _, o := range objects {
		if err := s.Objects.DeletePublic(ctx, o); err != nil {
			s.Log.WarnContext(ctx, "media_public_delete_failed", append([]any{"error", logger.CauseChain(logger.ScrubErr(err, d.OwnerID))}, logger.TraceAttrs(ctx)...)...)
		}
	}
}

// uploadMissing answers a finalize that found a private upload object gone. Two causes look identical from the
// bucket: the client has not finished uploading, or a concurrent FinalizeUpload (a client retry) already published
// the image and deleted the private copies after this call loaded the document as PENDING. The document tells them
// apart (read only on this path): a resolved document is the idempotent answer, a still-PENDING one is genuinely
// not uploaded yet. afterVerify is true on the Publish path, where verify had just seen the objects: a still
// PENDING document then is not a lost race but a broken source or bucket, so it is an internal error (visible in
// Error Reporting) rather than a silent client retry. screeningElsewhere reuses it with afterVerify false: a still-PENDING
// document held by another call's screening claim is retryable for the same reason.
func (s *service) uploadMissing(ctx context.Context, uid string, d *Doc, afterVerify bool, cause error) (Result, int64, error) {
	r, _, err := s.reload(ctx, uid, d.ID, 0)
	if err != nil {
		return Result{}, 0, err
	}
	if r.Status != StatusPending {
		logger.SetRequestField(ctx, fieldConverged, true)
		return r, 0, nil
	}
	if afterVerify {
		return Result{}, 0, logger.RedactErr(fmt.Errorf("media: publish: source missing after verify: %w", cause), uid)
	}
	return Result{}, 0, mediaNotReady(d.ID, "the upload is not complete yet")
}

// reload returns the document another concurrent FinalizeUpload resolved first.
func (s *service) reload(ctx context.Context, uid, id string, spent int64) (Result, int64, error) {
	docs, err := s.Repo.GetMany(ctx, []string{id})
	if err != nil {
		return Result{}, spent, logger.RedactErr(fmt.Errorf("media: reload: %w", err), uid)
	}
	d, ok := docs[id]
	if !ok {
		return Result{}, spent, notFound()
	}
	return s.resultOf(d), spent, nil
}

// assembleParts composes the parts of a video uploaded in parts into d.UploadPath: every part's attributes (1 Class B
// each) must show its exact size, the video type and the MD5 CreateUpload signed, and one compose (1 Class A) pinned to
// those generations writes the full object, create-only. verify then holds the result to the declared size and
// FullCRC32C. A full object already there (an earlier call composed it, and its parts may be gone) is left to verify. The
// parts are deleted once composed; the bucket's 2-day lifecycle rule removes any a failed delete leaves.
func (s *service) assembleParts(ctx context.Context, d *Doc) (reason string, err error) {
	switch _, err := s.Objects.UploadAttrs(ctx, d.UploadPath); {
	case err == nil:
		return "", nil
	case !errors.Is(err, objstore.ErrObjectNotFound):
		return "", fmt.Errorf("media: object attrs: %w", err)
	}
	parts := make([]objstore.Part, len(d.PartMD5s))
	for i, m := range d.PartMD5s {
		obj := partObject(d.UploadPath, i)
		a, err := s.Objects.UploadAttrs(ctx, obj)
		switch {
		case errors.Is(err, objstore.ErrObjectNotFound):
			return "", errUploadMissing
		case err != nil:
			return "", fmt.Errorf("media: part attrs: %w", err)
		case a.Generation <= 0:
			return "", errors.New("media: part attributes carry no generation") // fail closed (M-4)
		}
		want, derr := base64.StdEncoding.DecodeString(m)
		if derr != nil || a.Size != partSize(d.Bytes, i) || a.ContentType != d.ContentType || string(a.MD5) != string(want) {
			return reasonInvalid, nil
		}
		parts[i] = objstore.Part{Object: obj, Generation: a.Generation}
	}
	_, err = s.Objects.ComposeUpload(ctx, d.UploadPath, d.ContentType, parts)
	switch {
	case errors.Is(err, objstore.ErrGenerationChanged):
		// A concurrent call composed it first (the destination is create-only). verify reads what is there; if nothing is,
		// it answers "not complete" and the retry assembles again.
		return "", nil
	case errors.Is(err, objstore.ErrObjectNotFound):
		return "", errUploadMissing
	case err != nil:
		return "", fmt.Errorf("media: compose parts: %w", err)
	}
	for _, p := range parts {
		if err := s.Objects.DeleteUpload(ctx, p.Object); err != nil {
			s.Log.WarnContext(ctx, "media_upload_delete_failed", append([]any{"error", logger.CauseChain(logger.ScrubErr(err, d.OwnerID))}, logger.TraceAttrs(ctx)...)...)
		}
	}
	return "", nil
}

// verifiedGens are the object generations verify read attributes for (and that the GIF sampler and Publish then pin).
type verifiedGens struct{ full, thumb int64 }

// verify checks both objects against the declared size, type and MD5, sniffs their magic bytes and reads the real
// pixel size (a GIF's logical screen) from the same pinned head (B14, geometryOK). reason is
// non-empty for a rejection; an error is an infrastructure failure (the client may retry). An object that is not
// there yet is reported as errUploadMissing (the caller decides: the client has not finished uploading, or a
// concurrent finalize already published and deleted it).
func (s *service) verify(ctx context.Context, d *Doc) (reason string, gens verifiedGens, err error) {
	maxFull, maxThumb := capsFor(d.ContentType)
	for i, o := range []struct {
		object, md5, contentType string
		size                     int64
		max                      int64
	}{
		{d.UploadPath, d.FullMD5, d.ContentType, d.Bytes, maxFull},
		{d.ThumbUploadPath, d.ThumbMD5, d.ThumbType(), d.ThumbBytes, maxThumb},
	} {
		a, err := s.Objects.UploadAttrs(ctx, o.object)
		switch {
		case errors.Is(err, objstore.ErrObjectNotFound):
			return "", gens, errUploadMissing
		case err != nil:
			return "", gens, fmt.Errorf("media: object attrs: %w", err)
		}
		if a.Generation <= 0 {
			// Fail closed (M-4): without a generation there is nothing to pin the read and the copy to, so nothing is published.
			return "", gens, errors.New("media: object attributes carry no generation")
		}
		switch {
		case a.Size <= 0 || a.Size > o.max || a.Size != o.size:
			return reasonInvalid, gens, nil
		case a.ContentType != o.contentType:
			return reasonInvalid, gens, nil
		case !checksumMatches(d, i == 0, o.md5, a):
			return reasonInvalid, gens, nil
		}
		head, err := s.Objects.UploadHead(ctx, o.object, headBytesFor(o.contentType), a.Generation) // pinned: the sniffed bytes are the ones the attributes describe (same one call; a JPEG or WebP reads 64 KiB)
		switch {
		case errors.Is(err, objstore.ErrGenerationChanged):
			return reasonInvalid, gens, nil // replaced between the attributes and the sniff
		case errors.Is(err, objstore.ErrObjectNotFound):
			return "", gens, errUploadMissing
		case err != nil:
			return "", gens, fmt.Errorf("media: object head: %w", err)
		}
		if sniffImage(head) != o.contentType {
			return reasonInvalid, gens, nil
		}
		if o.contentType == ContentTypeWebP && !webpIsStill(head) {
			// Animated, or not provably a still (security H-2): refused here, before any Vision unit is reserved.
			return reasonInvalid, gens, nil
		}
		// B14: the real pixel size, read from the same pinned head, must be the declared one (the thumbnail no larger than
		// it) within MaxDimension, MaxPixels and the purpose's geometry. A GIF's size is its logical screen (header bytes
		// 6-9, inside the 512-byte head); its still thumbnail is a JPEG or WebP. Refused here, before any Vision unit.
		if o.contentType == ContentTypeMP4 {
			// The decoder verifies the dimensions from this generation before screening.
			gens.full = a.Generation
			continue
		}
		w, h, ok := imageDims(o.contentType, head)
		if !ok || !geometryOK(d, i == 0, w, h) {
			return reasonInvalid, gens, nil
		}
		// Privacy: a JPEG's EXIF GPS or XMP location, or any WebP metadata, is refused from the same pinned head
		// (metascan.go); the client strips it, but the server must not publish it from another client.
		if hasLocationMetadata(o.contentType, head, a.Size) {
			return reasonLocation, gens, nil
		}
		if o.contentType == ContentTypeJPEG && jpegHasIdentifyingEXIF(head, a.Size) {
			return reasonIdentifying, gens, nil
		}
		// This generation is what the size, type and MD5 above describe; Vision, the GIF read and Publish are tied to it.
		if i == 0 {
			gens.full = a.Generation
		} else {
			gens.thumb = a.Generation
		}
	}
	return "", gens, nil
}

// checksumMatches compares the stored object with the declared checksum: the MD5, or for a full video composed from parts
// (which GCS keeps no MD5 for) the CRC32C of the whole file.
func checksumMatches(d *Doc, full bool, md5b64 string, a objstore.Attrs) bool {
	if full && len(d.PartMD5s) > 0 {
		var want [4]byte
		binary.BigEndian.PutUint32(want[:], a.CRC32C)
		return d.FullCRC32C != "" && base64.StdEncoding.EncodeToString(want[:]) == d.FullCRC32C
	}
	want, err := base64.StdEncoding.DecodeString(md5b64)
	return err == nil && len(a.MD5) > 0 && string(a.MD5) == string(want)
}

// screensThumb reports whether the thumbnail is screened too: always for a GIF (: sheet by bytes + thumbnail = 2 units; the thumbnail is
// a client-made still that lists show, and nothing ties it to the GIF's frames), otherwise per VISION_SCREEN_THUMB.
func (s *service) screensThumb(d *Doc) bool {
	return s.ScreenThumb || d.ContentType == ContentTypeGIF || d.ContentType == ContentTypeMP4
}

// screen runs SafeSearch on the full image and, when screensThumb, the thumbnail (the small image is what lists
// show, and it is uploaded separately). It reports whether either is blocked by the policy. A GIF is screened by its
// sampled frames instead (screenGIF).
func (s *service) screen(ctx context.Context, d *Doc, gens verifiedGens, releaseSlot func()) (screenResult, error) {
	if d.ContentType == ContentTypeMP4 {
		return s.screenVideo(ctx, d, gens, releaseSlot)
	}
	if d.ContentType == ContentTypeGIF {
		return s.screenGIF(ctx, d, gens, releaseSlot)
	}
	calls := []func(context.Context) (SafeSearch, error){
		func(c context.Context) (SafeSearch, error) { return s.Moderator.SafeSearch(c, d.UploadPath) },
	}
	if s.screensThumb(d) {
		calls = append(calls, func(c context.Context) (SafeSearch, error) { return s.Moderator.SafeSearch(c, d.ThumbUploadPath) })
	}
	return s.screenAll(ctx, d, calls)
}

// isInvalidImage reports whether err is Vision's per-image INVALID_ARGUMENT.
func isInvalidImage(err error) bool {
	var ans *VisionAnsweredError
	return errors.As(err, &ans) && ans.Invalid()
}

// maxScreenAttempts is MEDIA_MAX_SCREEN_ATTEMPTS (default 3).
func (s *service) maxScreenAttempts() int {
	if s.MediaMaxScreenAttempts > 0 {
		return s.MediaMaxScreenAttempts
	}
	return 3
}

// screenResult is what one attempt's Vision calls produced (A5.2 and A5.5).
type screenResult struct {
	// blocked: a VALID assessment is blocked by the policy. It holds even when another call failed (A5.3 row 2).
	blocked bool
	// answered is the number of calls Vision answered, with a verdict or with a per-image error (VisionAnsweredError): Google bills each of
	// them, so the month's usage counter takes them (security H-3).
	answered int64
	// valid is the number of calls that returned a SafeSearchAnnotation (a verdict, blocking or not): a valid assessment (A5.2).
	valid int64
	// refundable is the number of calls known not to have been billed (unbilled: never sent, or answered 429 or 5xx), which BOTH counters get back
	// (A5.5): not a timeout, not a reset or EOF after the request was written, not an answer.
	refundable int64
}

// screenAll runs the Vision calls in parallel (a bounded 1 or 2). err is the first failure, preferring an answered INVALID_ARGUMENT, so a
// broken image is not mistaken for a retryable outage. The result is meaningful even when err is non-nil.
func (s *service) screenAll(ctx context.Context, d *Doc, calls []func(context.Context) (SafeSearch, error)) (screenResult, error) {
	// L-3: each call gets the lesser of visionTimeout and what is left of the request, so with under minVisionBudget left it could
	// only time out. Not started: nothing is sent, both counters keep their units (refundable = all calls) and the attempt is a retry.
	if left, ok := visionTimeLeft(ctx); ok && left < minVisionBudget {
		return screenResult{refundable: int64(len(calls))}, errNoVisionTime
	}
	type out struct {
		ss  SafeSearch
		err error
	}
	outs := make([]out, len(calls))
	var wg sync.WaitGroup
	for i, call := range calls {
		wg.Add(1)
		go func() {
			defer wg.Done()
			defer s.recoverWorker(ctx, screenWorkerOp, d.OwnerID, &outs[i].err)
			outs[i].ss, outs[i].err = call(ctx)
		}()
	}
	wg.Wait()
	var (
		res screenResult
		err error
	)
	for _, o := range outs {
		var ans *VisionAnsweredError
		switch {
		case o.err == nil:
			res.answered++
			res.valid++
			if blockedBySafeSearch(o.ss, Purpose(d.Purpose)) {
				res.blocked = true
			}
		case errors.As(o.err, &ans):
			res.answered++
			if err == nil || ans.Invalid() {
				err = o.err
			}
		default:
			if unbilled(o.err) {
				res.refundable++
			}
			if err == nil {
				err = o.err
			}
		}
	}
	return res, err
}

// blockedBySafeSearch is the policy: LIKELY or VERY_LIKELY adult or violence, and racy for avatars (profile and community).
func blockedBySafeSearch(ss SafeSearch, p Purpose) bool {
	if ss.Adult >= LikelihoodLikely || ss.Violence >= LikelihoodLikely {
		return true
	}
	return IsAvatarPurpose(p) && ss.Racy >= LikelihoodLikely
}

// reject deletes the private objects and records REJECTED (kept for PendingTTL so a replayed FinalizeUpload gets
// the same answer, then removed by the TTL policy).
func (s *service) reject(ctx context.Context, d *Doc, reason string) (Result, error) {
	if d.ContentType == ContentTypeMP4 {
		switch reason {
		case reasonInvalid:
			reason = "This clip could not be verified. Choose another video up to 5 minutes."
		case reasonPolicy:
			reason = "This video may break the community rules."
		case reasonAttempts:
			reason = "We could not check this video. Remove it and try another clip."
		}
	}
	// Resolve first: deleting the objects before the document is resolved lets a rejecting loser pull them from
	// under a winner that is about to publish, and a failed Resolve would strand a PENDING doc with no objects.
	err := s.Repo.Resolve(ctx, d.ID, d.UpdateTime, Resolution{
		Status: StatusRejected, RejectionReason: reason, ExpireAt: s.Now().UTC().Add(PendingTTL),
	})
	switch {
	case errors.Is(err, ErrConflict):
		r, _, rerr := s.reload(ctx, d.OwnerID, d.ID, 0)
		return r, rerr
	case err != nil:
		return Result{}, logger.RedactErr(fmt.Errorf("media: reject: %w", err), d.OwnerID)
	}
	s.deleteUploads(ctx, d)
	// This call won the REJECTED write, so nothing can publish this document any more. A public copy may still
	// exist from an earlier call that copied the full image and then lost its changed-thumbnail reject to a retaken
	// claim (rejectChanged returned PENDING, so dropOrphanedCopies could not delete safely: the claim holder may be
	// about to publish the same names). The names are deterministic, so sweep both: two idempotent DELETEs (a
	// missing object is success), with no Firestore read or write. A publisher that copies after this point loses its
	// Resolve and drops its own copies (dropOrphanedCopies sees REJECTED).
	s.dropPublicNames(ctx, d)
	return Result{MediaID: d.ID, Status: StatusRejected, RejectionReason: reason}, nil
}

// deleteUploads removes both private objects. A failure is only logged: the upload bucket's 2-day lifecycle rule
// removes whatever is left, and the objects are private either way.
func (s *service) deleteUploads(ctx context.Context, d *Doc) {
	for _, o := range uploadObjects(d) {
		if err := s.Objects.DeleteUpload(ctx, o); err != nil {
			s.Log.WarnContext(ctx, "media_upload_delete_failed", append([]any{"error", logger.CauseChain(logger.ScrubErr(err, d.OwnerID))}, logger.TraceAttrs(ctx)...)...)
		}
	}
}

// finalizeContentType is the content type to log for a finalize: the shared one, or "MIXED". Values come from stored
// documents (validated at CreateUpload), never from the request.
func finalizeContentType(docs map[string]*Doc, ids []string) string {
	t := ""
	for _, id := range ids {
		switch d := docs[id].ContentType; {
		case t == "":
			t = d
		case t != d:
			return "MIXED"
		}
	}
	return t
}

// dropPublicNames deletes the deterministic public full and thumbnail objects of a document this call just REJECTED.
// Best effort and only logged on failure, like dropOrphanedCopies.
func (s *service) dropPublicNames(ctx context.Context, d *Doc) {
	pub := publicObject(d.ID, d.NameSuffix, extension(d.ContentType))
	pubThumb := publicThumbObject(d.ID, d.NameSuffix, extension(d.ThumbType()))
	for _, o := range []string{pub, pubThumb} {
		if err := s.Objects.DeletePublic(ctx, o); err != nil {
			s.Log.WarnContext(ctx, "media_public_delete_failed", append([]any{"error", logger.CauseChain(logger.ScrubErr(err, d.OwnerID))}, logger.TraceAttrs(ctx)...)...)
		}
	}
}
