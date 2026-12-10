package media

import (
	"context"
	"errors"
	"sync"
	"testing"
)

// fakeSheets is a SheetMaker that records each request and answers with a fixed result.
type fakeSheets struct {
	mu   sync.Mutex
	reqs []SheetRequest
	res  SheetResult
	err  error
}

func (f *fakeSheets) MakeSheet(_ context.Context, req SheetRequest) (SheetResult, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.reqs = append(f.reqs, req)
	return f.res, f.err
}

// A Deps.Sheets maker replaces the in-process one: FinalizeUpload sends it the verified object, pinned to its generation,
// with the GIF limits, and sends its sheet to Vision.
func TestSheets_DepsMakerIsUsedWithThePinnedRequest(t *testing.T) {
	sheet := []byte("the maker's sheet") // any bytes: the fake moderator judges them
	fake := &fakeSheets{res: SheetResult{Sheet: sheet, Frames: 1, Sampled: 1}}
	e := newEnv(t, envOpts{sheets: fake, gifMaxFrames: 7})
	e.mod.bytesBy = func(b []byte) SafeSearch {
		if string(b) == string(sheet) {
			return SafeSearch{Adult: LikelihoodVeryLikely}
		}
		return SafeSearch{Adult: LikelihoodVeryUnlikely}
	}
	full := colourGIF(pxWhite, pxGreen)
	tg := e.createGIFWith(t, uidA, "a", full)
	r := e.finalizeGIF(t, tg)
	if r.Status != StatusRejected || r.RejectionReason != reasonPolicy {
		t.Fatalf("result = %+v, want REJECTED %q from the maker's sheet", r, reasonPolicy)
	}
	if len(fake.reqs) != 1 {
		t.Fatalf("maker calls = %d, want 1", len(fake.reqs))
	}
	req := fake.reqs[0]
	if req.Kind != SheetKindGIF || req.Object == "" || req.Generation == 0 || req.Bytes != int64(len(full)) || req.MD5 == "" {
		t.Fatalf("request = %+v, want the verified GIF pinned to its generation", req)
	}
	if req.GIFMaxFrames != 7 || req.GIFMaxEdge != 1280 || req.GIFMaxAreaSum != defaultGifMaxFrameArea || req.GIFDecodeTimeout != defaultGifDecodeTimeout {
		t.Fatalf("limits = %+v", req)
	}
	if len(e.mod.byteCalls) != 1 || string(e.mod.byteCalls[0]) != string(sheet) {
		t.Fatalf("vision got %d sheets, want the maker's", len(e.mod.byteCalls))
	}
}

// A maker's refusal rejects the GIF without a Vision call; any other maker error is not a rejection.
func TestSheets_MakerRefusalRejectsAndFailureDoesNot(t *testing.T) {
	e := newEnv(t, envOpts{sheets: &fakeSheets{err: refuseInvalid("video_format")}})
	tg := e.createGIFWith(t, uidA, "a", colourGIF(pxWhite, pxGreen))
	if r := e.finalizeGIF(t, tg); r.Status != StatusRejected || r.RejectionReason != reasonInvalid || len(e.mod.byteCalls) != 0 {
		t.Fatalf("result = %+v, vision calls %d", r, len(e.mod.byteCalls))
	}

	e = newEnv(t, envOpts{sheets: &fakeSheets{err: errors.New("media-screen unavailable")}})
	tg = e.createGIFWith(t, uidA, "a", colourGIF(pxWhite, pxGreen))
	res, err := e.svc.FinalizeUpload(context.Background(), uidA, []FinalizeItem{{MediaID: tg.MediaID}})
	if err == nil && len(res) == 1 && res[0].Status == StatusRejected {
		t.Fatalf("an infrastructure failure must not reject: %+v", res[0])
	}
	if len(e.mod.byteCalls) != 0 {
		t.Fatalf("vision calls = %d, want 0", len(e.mod.byteCalls))
	}
}
