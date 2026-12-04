package media

import (
	"context"
	"crypto/md5" //nolint:gosec // integrity check against the client-declared MD5 that verify already compared, not a security hash
	"encoding/base64"
	"errors"
	"fmt"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/mw"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/objstore"
)

// GIF and video screening glue: the per-instance screening slots, the object read, the deadlines, the panic recover and
// the gif_screen log line around the pure sampler in gifscan.go.
//
// Memory budget, per instance: Cloud Run 1 GiB, 1 vCPU, concurrency 80. Two slot kinds bound the heavy work: GIF_SCREEN_SLOTS
// GIFs (default 2) and VIDEO_SCREEN_SLOTS videos (fixed at 1). At the slot limits:
//   - one GIF, held from the object read until its contact sheet is encoded: the file 2 MiB + two canvases of GIF_MAX_EDGE
//     squared RGBA (1,280 x 1,280 x 4 = 6.3 MiB each, 12.5 MiB) + one decoded frame (<= 1.6 MiB paletted) + up to four tiles of
//     640 x 480 RGBA (4.7 MiB) + the sheet (1,280 x 960 x 4 = 4.7 MiB) + its JPEG (< 0.5 MiB) = about 26 MiB. Two GIFs: about 52 MiB.
//   - one video, held from the clip's write until its contact sheet is encoded and the clip is removed (video.go): the clip in
//     /tmp, which is in memory on Cloud Run, up to MaxVideoBytes 96 MiB; the ffmpeg WASM memory, up to 128 MiB
//     (WithMemoryLimitPages(2048)); and the compiled module, not measured here (estimate 50 to 70 MiB; the embedded module is
//     7.7 MB gzipped). About 275 to 295 MiB in all.
//   - a request past the slots holds only its JPEG, base64 and JSON copies (< 2 MiB) while Vision answers. The count is not
//     bounded by the slots: 80 concurrent requests waiting on Vision add at most about 160 MiB.
//
// Two GIFs and one video come to about 330 to 350 MiB. The caches (about 300 MiB, config.go) and the Go runtime and client
// buffers take most of the rest of the 1 GiB. Check the Cloud Run memory metric after changing any of these limits.
//
// A GIF and a video may run at the same time on one vCPU. The memory fits. The CPU does not: the GIF decode deadline (2 s)
// is wall time, so a sampler sharing the CPU can expire. A deadline is evidence of a decode bomb only when the GIF had the
// CPU to itself. When another screening was in flight during the decode (gifSheet), the expiry is NOT a rejection: the
// call answers MEDIA_NOT_READY with 0 units, and the claim it took is released unassessed. That claim counts toward
// MEDIA_MAX_SCREEN_RETRIES: screenAttempts (claims) reaches MEDIA_MAX_SCREEN_ATTEMPTS + MEDIA_MAX_SCREEN_RETRIES (3 + 5 = 8
// by default) and attemptsExhausted then REJECTS the document (reasonAttempts). So a bomb that always runs contended is
// still terminal, after 8 claims. A contended expiry is logged as refused_reason "deadline_contended".
//
// A refused bomb never allocates more than the frame list (one small struct per frame, at most GIF_MAX_FRAMES).

// Default guard values; Deps zero values mean these.
const (
	defaultGifMaxFrames     = 300
	defaultGifMaxFrameArea  = int64(50_000_000)
	defaultGifQueueWait     = 5 * time.Second
	defaultGifDecodeTimeout = 2 * time.Second
	defaultGifScreenSlots   = 2
	defaultVideoScreenSlots = 1
	gifReadTimeout          = 5 * time.Second
	gifSheetOp              = "media/gif_screen"
	gifMessageBusy          = "this GIF is being checked, please try again shortly"
	gifLogMessage           = "gif_screen"
)

// errScreenBusy: every slot of the GIF or the video semaphore stayed taken for GifQueueWait. FinalizeUpload answers it with
// MEDIA_NOT_READY before it claims the document (A5.1).
var errScreenBusy = errors.New("media: screening slots busy")

// errGifContended: the GIF decode deadline expired while another screening was in flight. It is retryable (MEDIA_NOT_READY,
// 0 units, the claim released unassessed), not a rejection; see the header.
var errGifContended = errors.New("media: gif decode deadline under contention")

// gifStats is what the gif_screen line reports.
type gifStats struct {
	frames, sampled int
	decodeMS        int64
	refused         string
}

func (s *service) gifLimits() gifLimits {
	l := gifLimits{maxFrames: s.GifMaxFrames, maxEdge: s.gifMaxEdge(), maxAreaSum: s.GifMaxFrameAreaSum}
	if l.maxFrames <= 0 {
		l.maxFrames = defaultGifMaxFrames
	}
	if l.maxAreaSum <= 0 {
		l.maxAreaSum = defaultGifMaxFrameArea
	}
	return l
}

func durationOr(v, def time.Duration) time.Duration {
	if v > 0 {
		return v
	}
	return def
}

// acquireSlot takes one slot of a screening semaphore (gifSlot or videoSlot), waiting at most GifQueueWait. It returns
// errScreenBusy on timeout and the context's error if the request ended first.
func (s *service) acquireSlot(ctx context.Context, slot chan struct{}) (release func(), err error) {
	wctx, cancel := context.WithTimeout(ctx, durationOr(s.GifQueueWait, defaultGifQueueWait))
	defer cancel()
	select {
	case slot <- struct{}{}:
		s.active.Add(1)
		s.starts.Add(1)
		return func() {
			s.active.Add(-1)
			<-slot
		}, nil
	case <-wctx.Done():
		if ctx.Err() != nil {
			return nil, ctx.Err()
		}
		return nil, errScreenBusy
	}
}

// gifSheet reads the whole private GIF, pre-scans it, and returns the JPEG contact sheet of its sampled frames. The
// error is a *gifRefusal (the GIF is rejected, 0 Vision units) or an infrastructure error. The caller took a gifSlot (acquireSlot, before its claim);
// release frees it as soon as the sheet is encoded or on any error.
// 1 Class B read. A decoder panic is recovered into a refusal and reported to Error Reporting.
func (s *service) gifSheet(ctx context.Context, d *Doc, gens verifiedGens, release func()) (sheet []byte, st gifStats, err error) {
	defer release()
	defer func() {
		if v := recover(); v != nil {
			mw.ReportError(ctx, s.Log.With(logger.TraceAttrs(ctx)...), gifSheetOp, logger.ScrubErr(fmt.Errorf("gif sampler panic of type %T", v), d.OwnerID))
			sheet, err = nil, refuseInvalid("panic")
		}
	}()

	rctx, cancel := context.WithTimeout(ctx, gifReadTimeout)
	data, err := s.Objects.UploadHead(rctx, d.UploadPath, d.Bytes, gens.full) // pinned: the exact generation verify approved
	cancel()
	if errors.Is(err, objstore.ErrGenerationChanged) {
		logger.SetRequestField(ctx, fieldChangedAfterVerify, true)
		return nil, st, refuseInvalid(fieldChangedAfterVerify)
	}
	if err != nil {
		return nil, st, fmt.Errorf("media: read gif: %w", err)
	}
	// The bytes sampled must be the bytes verify approved. The read is pinned to the verified generation (and the signed PUT is
	// create-only), so this MD5 comparison is defence in depth.
	if sum := md5.Sum(data); int64(len(data)) != d.Bytes || base64.StdEncoding.EncodeToString(sum[:]) != d.FullMD5 { //nolint:gosec // see import
		logger.SetRequestField(ctx, fieldChangedAfterVerify, true)
		return nil, st, refuseInvalid(fieldChangedAfterVerify)
	}
	sc, err := scanGIF(data, s.gifLimits())
	if err != nil {
		return nil, st, err
	}
	st.frames = len(sc.frames)

	dctx, dcancel := context.WithTimeout(ctx, durationOr(s.GifDecodeTimeout, defaultGifDecodeTimeout))
	defer dcancel()
	// The decode is contended when another screening held a slot when it started (the GIF's own slot is the one held here)
	// or acquired one while it ran (starts moves on every acquisition).
	othersAtStart := s.active.Load() - 1
	startsAtStart := s.starts.Load()
	began := time.Now() // wall time for the log only; the deadline is the context's
	sheet, st.sampled, err = sampleGIF(dctx, data, sc)
	st.decodeMS = time.Since(began).Milliseconds()
	var ref *gifRefusal
	if errors.As(err, &ref) && ref.why == "deadline" && (othersAtStart > 0 || s.starts.Load() != startsAtStart) {
		st.refused = "deadline_contended"
		return nil, st, errGifContended
	}
	return sheet, st, err
}

// screenGIF is screen for a GIF (D11 step 6): the sheet by bytes and the thumbnail by URI, in parallel; the worse
// verdict wins. It logs one gif_screen line.
func (s *service) screenGIF(ctx context.Context, d *Doc, gens verifiedGens, releaseSlot func()) (res screenResult, err error) {
	sheet, st, err := s.gifSheet(ctx, d, gens, releaseSlot)
	units := 0
	defer func() {
		var ref *gifRefusal
		if errors.As(err, &ref) {
			st.refused = ref.why
		}
		s.Log.InfoContext(ctx, gifLogMessage, append([]any{
			"frames", st.frames, "sampled", st.sampled, "units", units, "decode_ms", st.decodeMS, "refused_reason", st.refused,
		}, logger.TraceAttrs(ctx)...)...)
	}()
	if err != nil {
		// Nothing went to Vision (a refusal, a changed object, a read failure): the whole units charge comes back.
		return screenResult{refundable: 2}, err
	}
	res, err = s.screenAll(ctx, d, []func(context.Context) (SafeSearch, error){
		func(c context.Context) (SafeSearch, error) { return s.Moderator.SafeSearchBytes(c, sheet) },
		func(c context.Context) (SafeSearch, error) { return s.Moderator.SafeSearch(c, d.ThumbUploadPath) },
	})
	units = int(res.answered)
	return res, err
}

// mediaNotReady is the retryable MEDIA_NOT_READY answer.
func mediaNotReady(id, msg string) error {
	return apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_MEDIA_NOT_READY, msg).WithMeta("media_id", id)
}
