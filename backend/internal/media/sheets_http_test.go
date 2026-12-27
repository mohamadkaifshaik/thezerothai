package media

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"maps"
	"net/http"
	"net/http/httptest"
	"os"
	"slices"
	"strings"
	"testing"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// proxySheets lets a test build the env first and point its maker at a server that reads the env's objects.
type proxySheets struct{ m SheetMaker }

func (p *proxySheets) MakeSheet(ctx context.Context, req SheetRequest) (SheetResult, error) {
	return p.m.MakeSheet(ctx, req)
}

// remoteEnv is an env whose sheets are built by NewSheetHandler over the env's own objects, through remoteSheets: the
// whole media-screen round trip in one process.
func remoteEnv(t *testing.T, o envOpts) *env {
	t.Helper()
	p := &proxySheets{}
	o.sheets = p
	e := newEnv(t, o)
	srv := httptest.NewServer(NewSheetHandler(e.obj, nil))
	t.Cleanup(srv.Close)
	p.m = newRemoteSheets(srv.URL, srv.Client())
	return e
}

// The sheet built on media-screen is the same sheet: the explicit third sample is found and the GIF rejected.
func TestRemoteSheets_GIFRoundTripFindsTheExplicitSample(t *testing.T) {
	e := remoteEnv(t, envOpts{})
	e.mod.bytesBy = redIsExplicit(t)
	tg := e.createGIFWith(t, uidA, "a", colourGIF(pxWhite, pxGreen, pxGreen, pxGreen, pxGreen, pxRed, pxGreen, pxGreen))
	if r := e.finalizeGIF(t, tg); r.Status != StatusRejected || r.RejectionReason != reasonPolicy {
		t.Fatalf("result = %+v, want REJECTED %q", r, reasonPolicy)
	}
	if len(e.mod.byteCalls) != 1 || len(sheetCells(t, e.mod.byteCalls[0])) != 4 {
		t.Fatalf("vision sheets = %d, want one sheet of 4 samples", len(e.mod.byteCalls))
	}
}

// A clean GIF built remotely is accepted.
func TestRemoteSheets_CleanGIFIsReady(t *testing.T) {
	e := remoteEnv(t, envOpts{})
	e.mod.bytesBy = redIsExplicit(t)
	tg := e.createGIFWith(t, uidA, "a", colourGIF(pxWhite, pxGreen))
	if r := e.finalizeGIF(t, tg); r.Status != StatusReady {
		t.Fatalf("result = %+v, want READY", r)
	}
}

// Refusals cross the wire with their reason: the pre-scan's "too large" stays reasonGifLarge.
func TestRemoteSheets_RefusalKeepsItsReason(t *testing.T) {
	e := remoteEnv(t, envOpts{gifMaxFrames: 3})
	tg := e.createGIFWith(t, uidA, "a", colourGIF(pxWhite, pxGreen, pxGreen, pxGreen))
	if r := e.finalizeGIF(t, tg); r.Status != StatusRejected || r.RejectionReason != reasonGifLarge || len(e.mod.byteCalls) != 0 {
		t.Fatalf("result = %+v, vision calls %d", r, len(e.mod.byteCalls))
	}
}

// A media-screen failure (5xx, busy, down) is never a rejection and sends nothing to Vision.
func TestRemoteSheets_ServiceFailureIsNotARejection(t *testing.T) {
	for _, code := range []int{http.StatusInternalServerError, http.StatusTooManyRequests, http.StatusServiceUnavailable} {
		p := &proxySheets{}
		e := newEnv(t, envOpts{sheets: p})
		srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) { w.WriteHeader(code) }))
		p.m = newRemoteSheets(srv.URL, srv.Client())
		tg := e.createGIFWith(t, uidA, "a", colourGIF(pxWhite, pxGreen))
		res, err := e.svc.FinalizeUpload(context.Background(), uidA, []FinalizeItem{{MediaID: tg.MediaID}})
		srv.Close()
		if err == nil && len(res) == 1 && res[0].Status == StatusRejected {
			t.Fatalf("status %d rejected the upload: %+v", code, res[0])
		}
		if len(e.mod.byteCalls) != 0 {
			t.Fatalf("status %d: vision calls = %d", code, len(e.mod.byteCalls))
		}
	}
}

// The handler refuses malformed or out-of-range requests before reading any object.
func TestSheetHandler_RejectsBadRequests(t *testing.T) {
	h := NewSheetHandler(newFakeObjects(), nil)
	good := `"object":"u/a","generation":1,"bytes":10,"md5":"x","width":10,"height":10`
	gif := `,"gif_max_frames":3,"gif_max_edge":64,"gif_max_area_sum":100,"gif_decode_timeout_ms":2000`
	for name, body := range map[string]string{
		"not json":         `{`,
		"bad kind":         `{"kind":"pdf",` + good + `}`,
		"no generation":    `{"kind":"video","object":"u/a","bytes":10,"md5":"x","width":10,"height":10}`,
		"too big":          `{"kind":"video","object":"u/a","generation":1,"bytes":200000000,"md5":"x","width":10,"height":10}`,
		"path traversal":   `{"kind":"video","object":"../x","generation":1,"bytes":10,"md5":"x","width":10,"height":10}`,
		"gif without caps": `{"kind":"gif",` + good + `}`,
		"gif without md5":  `{"kind":"gif",` + strings.Replace(good, `"md5":"x",`, "", 1) + gif + `}`,
		"gif long timeout": `{"kind":"gif",` + good + strings.Replace(gif, "2000", "60000", 1) + `}`,
	} {
		rec := httptest.NewRecorder()
		h.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, SheetPath, strings.NewReader(body)))
		if rec.Code != http.StatusBadRequest {
			t.Errorf("%s: status %d, want 400", name, rec.Code)
		}
	}
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, SheetPath, nil))
	if rec.Code != http.StatusMethodNotAllowed {
		t.Errorf("GET: status %d, want 405", rec.Code)
	}
}

// The API deploys on its own, so an older media-screen must serve a newer API's request: a field it does not know is ignored.
func TestSheetHandler_IgnoresUnknownFields(t *testing.T) {
	h := NewSheetHandler(newFakeObjects(), nil)
	const known = `{"kind":"video","object":"u/a","generation":1,"bytes":10,"md5":"x","width":10,"height":10`
	post := func(body string) int {
		rec := httptest.NewRecorder()
		h.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, SheetPath, strings.NewReader(body)))
		return rec.Code
	}
	want := post(known + `}`)
	if want == http.StatusBadRequest {
		t.Fatal("the known request itself is refused")
	}
	if got := post(known + `,"added_later":{"a":1}}`); got != want {
		t.Errorf("with an unknown field: status %d, want %d as without it", got, want)
	}
}

// The API's trace reaches media-screen, so the two services' log lines join.
func TestRemoteSheets_ForwardsTheTrace(t *testing.T) {
	const trace = "projects/p/traces/0af7651916cd43dd8448eb211c80319c"
	var got string
	srv := httptest.NewServer(logger.TraceMiddleware("p", http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		got = logger.TraceFromContext(r.Context())
		w.WriteHeader(http.StatusInternalServerError)
	})))
	defer srv.Close()
	_, _ = newRemoteSheets(srv.URL, srv.Client()).MakeSheet(logger.WithTrace(context.Background(), trace), SheetRequest{})
	if got != trace {
		t.Errorf("trace = %q, want %q", got, trace)
	}
}

// The request names the object to read and the limits, never a person: a new field is a decision made here.
func TestSheetWire_Fields(t *testing.T) {
	b, err := json.Marshal(toWire(SheetRequest{}))
	if err != nil {
		t.Fatal(err)
	}
	var m map[string]any
	if err := json.Unmarshal(b, &m); err != nil {
		t.Fatal(err)
	}
	want := []string{"bytes", "generation", "gif_decode_timeout_ms", "gif_max_area_sum", "gif_max_edge", "gif_max_frames", "height", "kind", "md5", "object", "width"}
	if got := slices.Sorted(maps.Keys(m)); !slices.Equal(got, want) {
		t.Errorf("fields = %v, want %v", got, want)
	}
}

// A real clip goes through media-screen: ffmpeg builds the sheet there, Vision gets it here, and the clip is published.
// A clip whose stream does not match the declared size comes back as the same invalid-file rejection as in process.
func TestRemoteSheets_VideoRoundTrip(t *testing.T) {
	clip, err := os.ReadFile("testdata/blue-clip.mp4")
	if err != nil {
		t.Fatal(err)
	}
	for _, tc := range []struct {
		name      string
		w, h      int
		wantReady bool
	}{{"matching size", 64, 48, true}, {"wrong declared size", 48, 64, false}} {
		t.Run(tc.name, func(t *testing.T) {
			e := remoteEnv(t, envOpts{})
			poster := jpegSized("poster", 32, 24)
			it := item(clip, poster, ContentTypeMP4)
			it.Width, it.Height, it.ThumbContentType = tc.w, tc.h, ContentTypeJPEG
			ctx := context.Background()
			targets, err := e.svc.CreateUpload(ctx, uidA, CreateUploadInput{IdempotencyKey: key1, Purpose: PurposePost, Items: []UploadItem{it}})
			if err != nil {
				t.Fatal(err)
			}
			id := targets[0].MediaID
			e.obj.upload[uploadObject(uidA, id, "mp4")] = fakeObject{data: clip, contentType: ContentTypeMP4}
			e.obj.upload[uploadThumbObject(uidA, id, "jpg")] = fakeObject{data: poster, contentType: ContentTypeJPEG}
			results, err := e.svc.FinalizeUpload(ctx, uidA, []FinalizeItem{{MediaID: id}})
			if err != nil {
				t.Fatal(err)
			}
			// reasonInvalid, as reject words it for a clip.
			const clipInvalid = "This clip could not be verified. Choose another video up to 5 minutes."
			if tc.wantReady {
				if results[0].Status != StatusReady || len(e.mod.byteCalls) != 1 || len(e.obj.public) != 2 {
					t.Fatalf("results = %+v, sheets %d", results, len(e.mod.byteCalls))
				}
				return
			}
			if results[0].Status != StatusRejected || results[0].RejectionReason != clipInvalid || len(e.mod.byteCalls) != 0 {
				t.Fatalf("results = %+v, sheets %d", results, len(e.mod.byteCalls))
			}
		})
	}
}

type panickingSheetObjects struct {
	panicNext bool
}

func (p *panickingSheetObjects) UploadHead(_ context.Context, _ string, _, _ int64) ([]byte, error) {
	if p.panicNext {
		panic("simulated decoder panic")
	}
	return nil, errors.New("boom")
}

func (p *panickingSheetObjects) WriteUploadTo(_ context.Context, _ string, _, _ int64, _ io.Writer) (int64, error) {
	return 0, errors.New("boom")
}

func TestSheetHandler_RecoversPanicAndDecrementsActive(t *testing.T) {
	objs := &panickingSheetObjects{panicNext: true}
	h := NewSheetHandler(objs, nil)
	body := `{"kind":"gif","object":"uploads/u1/m1.gif","generation":1,"bytes":128,"md5":"AAAAAAAAAAAAAAAAAAAAAA==","width":64,"height":64,"gif_max_frames":10,"gif_max_edge":512,"gif_max_area_sum":100000,"gif_decode_timeout_ms":1000}`

	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, SheetPath, strings.NewReader(body)))
	if rec.Code != http.StatusInternalServerError {
		t.Fatalf("panic request status = %d, want 500", rec.Code)
	}

	// Subsequent request must not see leaked active counter or crash.
	objs.panicNext = false
	rec2 := httptest.NewRecorder()
	h.ServeHTTP(rec2, httptest.NewRequest(http.MethodPost, SheetPath, strings.NewReader(body)))
	if rec2.Code != http.StatusInternalServerError {
		t.Fatalf("follow-up request status = %d, want 500", rec2.Code)
	}
}

// A video uploaded in parts has no whole-file MD5 (GCS keeps none for a composed object): media-screen still builds its
// sheet, since the request is pinned to the verified generation and size.
func TestRemoteSheets_VideoUploadedInPartsRoundTrip(t *testing.T) {
	e := remoteEnv(t, envOpts{})
	clip, poster := paddedClip(t, UploadPartBytes+777), jpegSized("poster", 32, 24)
	id := reserveParted(t, e, partedItem(clip, poster))
	e.putParts(id, clip, poster)
	results, err := e.svc.FinalizeUpload(context.Background(), uidA, []FinalizeItem{{MediaID: id}})
	if err != nil || results[0].Status != StatusReady || len(e.mod.byteCalls) != 1 {
		t.Fatalf("results = %+v, %v, sheets %d", results, err, len(e.mod.byteCalls))
	}
}
