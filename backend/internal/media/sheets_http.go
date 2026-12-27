package media

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"google.golang.org/api/idtoken"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/mw"
)

// The media-screen wire protocol: the API (remoteSheets) asks the private media-screen Cloud Run service
// (NewSheetHandler) to build one contact sheet. One POST per sheet:
//
//	POST /sheet  {"kind":"video","object":"…","generation":…,"bytes":…,"md5":"…","width":…,"height":…,
//	              "gif_max_frames":…,"gif_max_edge":…,"gif_max_area_sum":…,"gif_decode_timeout_ms":…}
//	200  the JPEG sheet; X-Sheet-Frames, X-Sheet-Sampled, X-Sheet-Decode-Ms
//	422  {"refusal":"invalid"|"large"|"location","why":"…"}  the file is rejected (a *gifRefusal)
//	409  the GIF decode deadline expired under contention (errGifContended)
//	400  a malformed request; 5xx, 429 and timeouts are infrastructure failures (retryable)
//
// The request carries no user id and no Doc: only the object to read, pinned to the generation verify approved.

const (
	// SheetPath is the media-screen route.
	SheetPath = "/sheet"
	// maxSheetRequestBytes caps the request body: a few hundred bytes of JSON.
	maxSheetRequestBytes = 4 << 10
	// maxSheetResponseBytes caps the sheet the API accepts back. A video sheet is at most a few MiB of JPEG.
	maxSheetResponseBytes = 16 << 20
	// maxSheetDecodeTimeout bounds the GIF decode deadline a request may ask for.
	maxSheetDecodeTimeout = 10 * time.Second
	refusalInvalid        = "invalid"
	refusalLarge          = "large"
	refusalLocation       = "location" // the clip carries location tags (an older reader treats it as invalid)
)

type sheetWire struct {
	Kind               string `json:"kind"`
	Object             string `json:"object"`
	Generation         int64  `json:"generation"`
	Bytes              int64  `json:"bytes"`
	MD5                string `json:"md5"`
	Width              int    `json:"width"`
	Height             int    `json:"height"`
	GIFMaxFrames       int    `json:"gif_max_frames"`
	GIFMaxEdge         int    `json:"gif_max_edge"`
	GIFMaxAreaSum      int64  `json:"gif_max_area_sum"`
	GIFDecodeTimeoutMS int64  `json:"gif_decode_timeout_ms"`
}

type refusalWire struct {
	Refusal string `json:"refusal"`
	Why     string `json:"why"`
}

func toWire(r SheetRequest) sheetWire {
	return sheetWire{
		Kind: r.Kind, Object: r.Object, Generation: r.Generation, Bytes: r.Bytes, MD5: r.MD5, Width: r.Width, Height: r.Height,
		GIFMaxFrames: r.GIFMaxFrames, GIFMaxEdge: r.GIFMaxEdge, GIFMaxAreaSum: r.GIFMaxAreaSum,
		GIFDecodeTimeoutMS: r.GIFDecodeTimeout.Milliseconds(),
	}
}

// fromWire validates a request: every field the sheet code relies on is present and in range.
func fromWire(w sheetWire) (SheetRequest, error) {
	r := SheetRequest{
		Kind: w.Kind, Object: w.Object, Generation: w.Generation, Bytes: w.Bytes, MD5: w.MD5, Width: w.Width, Height: w.Height,
		GIFMaxFrames: w.GIFMaxFrames, GIFMaxEdge: w.GIFMaxEdge, GIFMaxAreaSum: w.GIFMaxAreaSum,
		GIFDecodeTimeout: time.Duration(w.GIFDecodeTimeoutMS) * time.Millisecond,
	}
	switch {
	case r.Kind != SheetKindGIF && r.Kind != SheetKindVideo:
		return r, errors.New("kind")
	case r.Object == "" || strings.Contains(r.Object, ".."):
		return r, errors.New("object")
	case r.Generation <= 0:
		return r, errors.New("generation")
	case r.Bytes <= 0 || r.Bytes > MaxVideoBytes:
		return r, errors.New("bytes")
	case r.Kind == SheetKindGIF && r.MD5 == "": // the GIF sheet checks the bytes it read against it; a video composed from parts has none
		return r, errors.New("md5")
	case r.Width <= 0 || r.Height <= 0 || r.Width > MaxDimension || r.Height > MaxDimension:
		return r, errors.New("size")
	case r.Kind == SheetKindGIF && (r.GIFMaxFrames <= 0 || r.GIFMaxEdge <= 0 || r.GIFMaxAreaSum <= 0 ||
		r.GIFDecodeTimeout <= 0 || r.GIFDecodeTimeout > maxSheetDecodeTimeout):
		return r, errors.New("gif_limits")
	}
	return r, nil
}

// NewSheetHandler serves SheetPath for media-screen: it builds sheets in this process over objs, one request at a time
// per instance in production (Cloud Run concurrency 1). Every request counts as a screening in flight, so a GIF decode
// that times out while another request runs is answered as contended (409), as in the API.
func NewSheetHandler(objs SheetObjects, log *slog.Logger) http.Handler {
	if log == nil {
		log = slog.Default()
	}
	var active atomic.Int32
	var starts atomic.Uint64
	maker := &localSheets{objects: objs, active: &active, starts: &starts}
	mux := http.NewServeMux()
	mux.HandleFunc("POST "+SheetPath, func(w http.ResponseWriter, r *http.Request) {
		var wire sheetWire
		// A field this build does not know is ignored: the API and media-screen deploy apart, and a refusal would fail every
		// sheet between the two. So a new field must be safe to ignore, or media-screen must deploy first.
		if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, maxSheetRequestBytes)).Decode(&wire); err != nil {
			http.Error(w, "bad request", http.StatusBadRequest)
			return
		}
		req, err := fromWire(wire)
		if err != nil {
			http.Error(w, "bad request: "+err.Error(), http.StatusBadRequest)
			return
		}
		active.Add(1)
		defer active.Add(-1)
		starts.Add(1)
		began := time.Now()
		var res SheetResult
		func() {
			defer func() {
				if rec := recover(); rec != nil {
					// The type only (audit L2): a panic value can carry an object name, and logs carry none.
					err = fmt.Errorf("media: sheet panic: %T", rec)
					log.ErrorContext(r.Context(), "media_screen_sheet_panic", "kind", req.Kind, "bytes", req.Bytes, "panic", fmt.Sprintf("%T", rec))
					mw.ReportError(r.Context(), log, "media-screen/sheet", err)
				}
			}()
			res, err = maker.MakeSheet(r.Context(), req)
		}()
		var ref *gifRefusal
		switch {
		case err == nil:
			w.Header().Set("Content-Type", "image/jpeg")
			w.Header().Set("X-Sheet-Frames", strconv.Itoa(res.Frames))
			w.Header().Set("X-Sheet-Sampled", strconv.Itoa(res.Sampled))
			w.Header().Set("X-Sheet-Decode-Ms", strconv.FormatInt(res.DecodeMS, 10))
			_, _ = w.Write(res.Sheet)
		case errors.As(err, &ref):
			refusal := refusalInvalid
			switch ref.reason {
			case reasonGifLarge:
				refusal = refusalLarge
			case reasonLocation:
				refusal = refusalLocation
			}
			w.Header().Set("Content-Type", "application/json")
			w.WriteHeader(http.StatusUnprocessableEntity)
			_ = json.NewEncoder(w).Encode(refusalWire{Refusal: refusal, Why: ref.why})
		case errors.Is(err, errGifContended):
			http.Error(w, "contended", http.StatusConflict)
		default:
			// Logs carry no object names: the kind, the size and the error class only.
			log.WarnContext(r.Context(), "media_screen_sheet_failed", "kind", req.Kind, "bytes", req.Bytes, "took_ms", time.Since(began).Milliseconds(), "error", logger.ScrubErr(err).Error())
			http.Error(w, "sheet failed", http.StatusInternalServerError)
		}
		log.InfoContext(r.Context(), "media_screen_sheet", "kind", req.Kind, "bytes", req.Bytes, "took_ms", time.Since(began).Milliseconds(), "ok", err == nil)
	})
	mux.HandleFunc("GET /health", func(w http.ResponseWriter, _ *http.Request) { w.WriteHeader(http.StatusNoContent) })
	return mux
}

// remoteSheets is the SheetMaker that asks media-screen. client carries the Google ID token for the service (NewRemoteSheets).
type remoteSheets struct {
	baseURL string
	url     string

	mu     sync.Mutex
	client *http.Client
}

// idTokenClientTimeout bounds the GCE metadata / credential probe when lazily building the ID token HTTP client.
const idTokenClientTimeout = 10 * time.Second

// NewRemoteSheets is the SheetMaker for MEDIA_SCREEN_MODE=remote: it calls media-screen at baseURL with a Google ID token
// for that audience, minted from the API's service account. It does no I/O until the first sheet.
func NewRemoteSheets(_ context.Context, baseURL string) (SheetMaker, error) {
	if strings.TrimSpace(baseURL) == "" {
		return nil, errors.New("media: media-screen baseURL is required")
	}
	return &remoteSheets{
		baseURL: baseURL,
		url:     strings.TrimRight(baseURL, "/") + SheetPath,
	}, nil
}

func newRemoteSheets(baseURL string, client *http.Client) *remoteSheets {
	return &remoteSheets{
		baseURL: baseURL,
		url:     strings.TrimRight(baseURL, "/") + SheetPath,
		client:  client,
	}
}

func (m *remoteSheets) httpClient(ctx context.Context) (*http.Client, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.client != nil {
		return m.client, nil
	}
	initCtx, cancel := context.WithTimeout(context.WithoutCancel(ctx), idTokenClientTimeout)
	defer cancel()
	c, err := idtoken.NewClient(initCtx, m.baseURL)
	if err != nil {
		return nil, fmt.Errorf("media: media-screen client: %w", err)
	}
	m.client = c
	return c, nil
}

func (m *remoteSheets) MakeSheet(ctx context.Context, req SheetRequest) (SheetResult, error) {
	client, err := m.httpClient(ctx)
	if err != nil {
		return SheetResult{}, err
	}
	body, err := json.Marshal(toWire(req))
	if err != nil {
		return SheetResult{}, err
	}
	hreq, err := http.NewRequestWithContext(ctx, http.MethodPost, m.url, bytes.NewReader(body))
	if err != nil {
		return SheetResult{}, err
	}
	hreq.Header.Set("Content-Type", "application/json")
	logger.SetTraceHeader(ctx, hreq.Header)
	resp, err := client.Do(hreq)
	if err != nil {
		return SheetResult{}, fmt.Errorf("media: media-screen: %w", err)
	}
	defer resp.Body.Close()
	data, err := io.ReadAll(io.LimitReader(resp.Body, maxSheetResponseBytes+1))
	if err != nil {
		return SheetResult{}, fmt.Errorf("media: media-screen read: %w", err)
	}
	switch resp.StatusCode {
	case http.StatusOK:
		if len(data) > maxSheetResponseBytes || len(data) == 0 {
			return SheetResult{}, fmt.Errorf("media: media-screen sheet of %d bytes", len(data))
		}
		res := SheetResult{Sheet: data}
		res.Frames, _ = strconv.Atoi(resp.Header.Get("X-Sheet-Frames"))
		res.Sampled, _ = strconv.Atoi(resp.Header.Get("X-Sheet-Sampled"))
		res.DecodeMS, _ = strconv.ParseInt(resp.Header.Get("X-Sheet-Decode-Ms"), 10, 64)
		return res, nil
	case http.StatusUnprocessableEntity:
		var rw refusalWire
		if json.Unmarshal(data, &rw) != nil || rw.Why == "" {
			return SheetResult{}, errors.New("media: media-screen refusal unreadable")
		}
		switch rw.Refusal {
		case refusalLarge:
			return SheetResult{}, refuseLarge(rw.Why)
		case refusalLocation:
			return SheetResult{}, refuseLocation(rw.Why)
		}
		return SheetResult{}, refuseInvalid(rw.Why)
	case http.StatusConflict:
		return SheetResult{}, errGifContended
	default:
		return SheetResult{}, fmt.Errorf("media: media-screen status %d", resp.StatusCode)
	}
}
