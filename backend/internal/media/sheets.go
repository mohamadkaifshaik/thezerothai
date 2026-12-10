package media

import (
	"context"
	"crypto/md5" //nolint:gosec // integrity check against the client-declared MD5 that verify already compared, not a security hash
	"encoding/base64"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"sync/atomic"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/objstore"
)

// The contact-sheet seam. Screening a GIF or a video has two halves: building a JPEG contact sheet of sampled frames
// (CPU and memory heavy: the GIF sampler, the ffmpeg WASM decoder) and asking Vision about it (cheap). SheetMaker is the
// first half alone, so it can run in this process (localSheets, today's behaviour) or, later, in a separate service.
//
// A SheetMaker answers with the sheet, or with one of:
//   - a *gifRefusal (refuseInvalid and the pre-scan refusals): the file is rejected and nothing went to Vision;
//   - errGifContended: the GIF decode deadline expired while other screening shared the CPU (retryable, see gifscreen.go);
//   - any other error: an infrastructure failure (retryable).

// Sheet kinds.
const (
	SheetKindGIF   = "gif"
	SheetKindVideo = "video"
)

// SheetRequest is what building one contact sheet needs. Plain values only, so a request can cross a process boundary.
type SheetRequest struct {
	Kind string // SheetKindGIF or SheetKindVideo
	// Object is the private upload object; Generation is the generation verify approved, so the bytes sampled are the bytes
	// verified. Bytes and MD5 are the verified size and base64 MD5.
	Object     string
	Generation int64
	Bytes      int64
	MD5        string
	// Width and Height are the declared pixel size: a video's stream must match it.
	Width, Height int
	// The GIF pre-scan limits and the sampler's deadline.
	GIFMaxFrames     int
	GIFMaxEdge       int
	GIFMaxAreaSum    int64
	GIFDecodeTimeout time.Duration
}

// SheetResult is a built contact sheet and what the gif_screen line reports.
type SheetResult struct {
	Sheet    []byte
	Frames   int
	Sampled  int
	DecodeMS int64
}

// SheetMaker builds the contact sheet of one GIF or video.
type SheetMaker interface {
	MakeSheet(ctx context.Context, req SheetRequest) (SheetResult, error)
}

// sheetRequest is the request for d, pinned to the generation verify approved.
func (s *service) sheetRequest(kind string, d *Doc, gens verifiedGens) SheetRequest {
	l := s.gifLimits()
	return SheetRequest{
		Kind: kind, Object: d.UploadPath, Generation: gens.full, Bytes: d.Bytes, MD5: d.FullMD5,
		Width: d.Width, Height: d.Height,
		GIFMaxFrames: l.maxFrames, GIFMaxEdge: l.maxEdge, GIFMaxAreaSum: l.maxAreaSum,
		GIFDecodeTimeout: durationOr(s.GifDecodeTimeout, defaultGifDecodeTimeout),
	}
}

// SheetObjects is the part of Objects building a sheet reads: the verified upload, by generation.
type SheetObjects interface {
	UploadHead(ctx context.Context, object string, n, generation int64) ([]byte, error)
	WriteUploadTo(ctx context.Context, object string, n, generation int64, w io.Writer) (int64, error)
}

// localSheets builds sheets in this process. active and starts are the service's screening counters (acquireSlot), which
// decide whether a GIF decode that ran out of time was contended.
type localSheets struct {
	objects SheetObjects
	active  *atomic.Int32
	starts  *atomic.Uint64
}

func (l *localSheets) MakeSheet(ctx context.Context, req SheetRequest) (SheetResult, error) {
	switch req.Kind {
	case SheetKindGIF:
		return l.gifSheet(ctx, req)
	case SheetKindVideo:
		sheet, err := l.videoContactSheet(ctx, req)
		return SheetResult{Sheet: sheet}, err
	default:
		return SheetResult{}, fmt.Errorf("media: unknown sheet kind %q", req.Kind)
	}
}

// gifSheet reads the whole private GIF, pre-scans it, and returns the JPEG contact sheet of its sampled frames.
// 1 Class B read.
func (l *localSheets) gifSheet(ctx context.Context, req SheetRequest) (res SheetResult, err error) {
	rctx, cancel := context.WithTimeout(ctx, gifReadTimeout)
	data, err := l.objects.UploadHead(rctx, req.Object, req.Bytes, req.Generation) // pinned: the exact generation verify approved
	cancel()
	if errors.Is(err, objstore.ErrGenerationChanged) {
		logger.SetRequestField(ctx, fieldChangedAfterVerify, true)
		return res, refuseInvalid(fieldChangedAfterVerify)
	}
	if err != nil {
		return res, fmt.Errorf("media: read gif: %w", err)
	}
	// The bytes sampled must be the bytes verify approved. The read is pinned to the verified generation (and the signed PUT is
	// create-only), so this MD5 comparison is defence in depth.
	if sum := md5.Sum(data); int64(len(data)) != req.Bytes || base64.StdEncoding.EncodeToString(sum[:]) != req.MD5 { //nolint:gosec // see import
		logger.SetRequestField(ctx, fieldChangedAfterVerify, true)
		return res, refuseInvalid(fieldChangedAfterVerify)
	}
	sc, err := scanGIF(data, gifLimits{maxFrames: req.GIFMaxFrames, maxEdge: req.GIFMaxEdge, maxAreaSum: req.GIFMaxAreaSum})
	if err != nil {
		return res, err
	}
	res.Frames = len(sc.frames)

	dctx, dcancel := context.WithTimeout(ctx, req.GIFDecodeTimeout)
	defer dcancel()
	// The decode is contended when another screening held a slot when it started (the GIF's own slot is the one held here)
	// or acquired one while it ran (starts moves on every acquisition).
	othersAtStart := l.active.Load() - 1
	startsAtStart := l.starts.Load()
	began := time.Now() // wall time for the log only; the deadline is the context's
	res.Sheet, res.Sampled, err = sampleGIF(dctx, data, sc)
	res.DecodeMS = time.Since(began).Milliseconds()
	var ref *gifRefusal
	if errors.As(err, &ref) && ref.why == "deadline" && (othersAtStart > 0 || l.starts.Load() != startsAtStart) {
		return SheetResult{Frames: res.Frames, Sampled: res.Sampled, DecodeMS: res.DecodeMS}, errGifContended
	}
	return res, err
}

// videoContactSheet writes the verified clip to a private temporary directory and returns the contact sheet of its frames.
// The clip is removed before it returns: on Cloud Run /tmp is in memory, so the clip's memory is gone when the caller
// releases the video slot, and it is not held through the Vision calls.
func (l *localSheets) videoContactSheet(ctx context.Context, req SheetRequest) ([]byte, error) {
	dir, err := os.MkdirTemp("", "clip-")
	if err != nil {
		return nil, err
	}
	defer os.RemoveAll(dir)
	f, err := os.OpenFile(filepath.Join(dir, "clip.mp4"), os.O_CREATE|os.O_EXCL|os.O_WRONLY, 0600)
	if err != nil {
		return nil, err
	}
	written, err := l.objects.WriteUploadTo(ctx, req.Object, req.Bytes, req.Generation, f)
	closeErr := f.Close()
	if errors.Is(err, objstore.ErrGenerationChanged) {
		err = refuseInvalid("video_changed")
	}
	if err != nil {
		return nil, err
	}
	if closeErr != nil {
		return nil, closeErr
	}
	if written != req.Bytes {
		return nil, refuseInvalid("video_size")
	}
	return videoSheet(ctx, dir, &Doc{Width: req.Width, Height: req.Height})
}
