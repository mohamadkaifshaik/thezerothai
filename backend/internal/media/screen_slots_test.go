package media

import (
	"context"
	"errors"
	"os"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
)

// holdSlots takes n slots of a screening semaphore, as other screenings in flight would, and returns the func that frees them.
// The holders count as in flight (service.active), so a GIF decode that runs meanwhile is contended.
func (s *service) holdSlots(slot chan struct{}, n int) (release func()) {
	for range n {
		slot <- struct{}{}
		s.active.Add(1)
	}
	return func() {
		for range n {
			s.active.Add(-1)
			<-slot
		}
	}
}

// createVideo is createGIFWith for an MP4 clip (the poster is its thumbnail).
func (e *env) createVideo(t *testing.T, uid string, clip []byte) UploadTarget {
	t.Helper()
	it := item(clip, jpegSized("poster", 32, 24), ContentTypeMP4)
	it.Width, it.Height, it.ThumbContentType = 64, 48, ContentTypeJPEG
	tgs, err := e.svc.CreateUpload(context.Background(), uid, CreateUploadInput{IdempotencyKey: "key-video-slot-0123456789", Purpose: PurposePost, Items: []UploadItem{it}})
	if err != nil {
		t.Fatal(err)
	}
	return tgs[0]
}

func TestScreenSlots_DefaultsAreTwoGIFsAndOneVideo(t *testing.T) {
	s := newEnv(t, envOpts{}).svc.(*service)
	if cap(s.gifSlot) != 2 || cap(s.videoSlot) != 1 {
		t.Fatalf("slots: GIF %d, video %d, want 2 and 1", cap(s.gifSlot), cap(s.videoSlot))
	}
}

// Two GIFs are read and sampled at the same time: the second reaches its read while the first still holds its slot.
func TestScreenSlots_TwoGIFsScreenAtOnce(t *testing.T) {
	gate := &gateObjects{entered: make(chan struct{}), release: make(chan struct{})}
	e := newEnv(t, envOpts{objects: func(f *fakeObjects) Objects { gate.fakeObjects = f; return gate }})
	a := e.createGIFWith(t, uidA, "a", colourGIF(pxWhite, pxGreen))
	b := e.createGIFWith(t, uidA, "b", colourGIF(pxGreen, pxWhite))
	results := make(chan Result, 2)
	for _, tg := range []UploadTarget{a, b} {
		go func() { results <- e.finalizeGIF(t, tg) }()
	}
	for range 2 {
		select {
		case <-gate.entered:
		case <-time.After(5 * time.Second):
			t.Fatal("the second GIF did not start while the first held its slot")
		}
	}
	gate.release <- struct{}{}
	gate.release <- struct{}{}
	for range 2 {
		if r := <-results; r.Status != StatusReady {
			t.Fatalf("GIF = %+v, want READY", r)
		}
	}
}

// A GIF takes its own slot: a video holding the video slot does not delay it.
func TestScreenSlots_GIFIsNotBlockedByARunningVideo(t *testing.T) {
	e := newEnv(t, envOpts{gifWait: 20 * time.Millisecond})
	tg := e.createGIFWith(t, uidA, "g", colourGIF(pxWhite, pxGreen))
	release := e.svc.(*service).holdSlots(e.svc.(*service).videoSlot, 1) // a video is being checked on this instance
	defer release()
	if r := e.finalizeGIF(t, tg); r.Status != StatusReady {
		t.Fatalf("GIF behind a video = %+v, want READY", r)
	}
}

// A second video waits GifQueueWait for the video slot and then answers MEDIA_NOT_READY, with no claim and no spend.
func TestScreenSlots_SecondVideoTimesOutBehindAVideo(t *testing.T) {
	clip, err := os.ReadFile("testdata/blue-clip.mp4")
	if err != nil {
		t.Fatal(err)
	}
	e := newEnv(t, envOpts{gifWait: 20 * time.Millisecond})
	tg := e.createVideo(t, uidA, clip)
	release := e.svc.(*service).holdSlots(e.svc.(*service).videoSlot, 1)
	defer release()
	_, err = e.finalizeErr(t, tg.MediaID)
	_ = wantAPI(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_MEDIA_NOT_READY)
	if e.repo.claims != 0 || e.units() != 0 || len(e.mod.calls) != 0 || len(e.mod.byteCalls) != 0 {
		t.Fatalf("busy video wrote or spent: claims %d, units %d, calls %d/%d", e.repo.claims, e.units(), len(e.mod.calls), len(e.mod.byteCalls))
	}
	if d := e.doc(tg.MediaID); d.ScreenAttempts != 0 || d.ScreeningUntil != nil {
		t.Fatalf("doc = %+v, want no claim", d)
	}
}

// acquireSlot waits for a slot that is freed inside GifQueueWait, and gives up with errScreenBusy when none is.
func TestScreenSlots_AcquireWaitsThenTimesOut(t *testing.T) {
	svc := newEnv(t, envOpts{gifWait: 2 * time.Second}).svc.(*service)
	slot := make(chan struct{}, 1)
	slot <- struct{}{}
	go func() {
		time.Sleep(20 * time.Millisecond)
		<-slot
	}()
	release, err := svc.acquireSlot(context.Background(), slot)
	if err != nil {
		t.Fatalf("acquire after the holder left = %v, want the slot", err)
	}
	release()

	short := newEnv(t, envOpts{gifWait: 20 * time.Millisecond}).svc.(*service)
	slot <- struct{}{} // held, and never freed
	if _, err := short.acquireSlot(context.Background(), slot); !errors.Is(err, errScreenBusy) {
		t.Fatalf("acquire on a held slot = %v, want errScreenBusy", err)
	}
}

// cancelOnRead cancels the request context while the GIF is read, before its decode starts. The sampler then sees its
// deadline as already passed, so the expiry is deterministic (a 1 ns timeout is not: the Windows clock can read the same
// instant at both ends of it).
type cancelOnRead struct {
	*fakeObjects
	cancel context.CancelFunc // nil = do not cancel
}

func (c *cancelOnRead) UploadHead(ctx context.Context, object string, n, generation int64) ([]byte, error) {
	if c.cancel != nil && gifFullRead(object, n) {
		c.cancel()
	}
	return c.fakeObjects.UploadHead(ctx, object, n, generation)
}

// finalizeDeadlinePassed finalizes one GIF whose decode deadline has passed by the time the sampler starts.
func finalizeDeadlinePassed(t *testing.T, e *env, obj *cancelOnRead, id string) (Result, error) {
	t.Helper()
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	obj.cancel = cancel
	res, err := e.svc.FinalizeUpload(ctx, uidA, []FinalizeItem{{MediaID: id}})
	obj.cancel = nil
	if err != nil {
		return Result{}, err
	}
	return res[0], nil
}

// newDeadlineEnv is an env whose object reads can cancel the request (cancelOnRead), and the object for it.
func newDeadlineEnv(t *testing.T) (*env, *cancelOnRead) {
	t.Helper()
	var obj *cancelOnRead
	e := newEnv(t, envOpts{gifWait: 20 * time.Millisecond, objects: func(f *fakeObjects) Objects {
		obj = &cancelOnRead{fakeObjects: f}
		return obj
	}})
	return e, obj
}

// A GIF decode whose deadline expires while another screening holds a slot is a retry, not a rejection: MEDIA_NOT_READY,
// no units, the document PENDING with its claim released and one retry (claim without an assessment) counted.
func TestScreenSlots_ContendedDeadlineIsRetryableNotRejected(t *testing.T) {
	e, obj := newDeadlineEnv(t)
	tg := e.createGIFWith(t, uidA, "c", colourGIF(pxWhite, pxGreen))
	svc := e.svc.(*service)
	release := svc.holdSlots(svc.gifSlot, 1) // another GIF is in flight during this decode
	defer release()
	_, err := finalizeDeadlinePassed(t, e, obj, tg.MediaID)
	_ = wantAPI(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_MEDIA_NOT_READY)
	if d := e.doc(tg.MediaID); d.Status != string(StatusPending) || d.ScreeningUntil != nil || d.ScreenAttempts != 1 || d.ScreenAssessed != 0 {
		t.Fatalf("doc = %+v, want PENDING, claim released, 1 claim and 0 assessed", d)
	}
	if e.units() != 0 || len(e.mod.byteCalls) != 0 {
		t.Fatalf("contended retry spent units %d or reached Vision (%d calls)", e.units(), len(e.mod.byteCalls))
	}
}

// With nothing else in flight the same expiry is still a decode bomb and REJECTED, with no Vision spend.
func TestScreenSlots_UncontendedDeadlineIsStillRejected(t *testing.T) {
	e, obj := newDeadlineEnv(t)
	tg := e.createGIFWith(t, uidA, "u", colourGIF(pxWhite, pxGreen))
	r, err := finalizeDeadlinePassed(t, e, obj, tg.MediaID)
	if err != nil || r.Status != StatusRejected || r.RejectionReason != reasonGifLarge {
		t.Fatalf("uncontended deadline = %+v, want REJECTED %q", r, reasonGifLarge)
	}
	if e.units() != 0 {
		t.Fatalf("units = %d, want 0", e.units())
	}
}

// Contended expiries are retries, so they are bounded by the claims ceiling MEDIA_MAX_SCREEN_ATTEMPTS + MEDIA_MAX_SCREEN_RETRIES
// (3 + 5 = 8 by default): the first 8 answer MEDIA_NOT_READY, and the 9th is REJECTED for attempts with no Vision call.
func TestScreenSlots_ContendedRetriesHitTheClaimsCap(t *testing.T) {
	e, obj := newDeadlineEnv(t)
	tg := e.createGIFWith(t, uidA, "r", colourGIF(pxWhite, pxGreen))
	svc := e.svc.(*service)
	release := svc.holdSlots(svc.gifSlot, 1)
	defer release()
	for i := int64(1); i <= 8; i++ {
		_, err := finalizeDeadlinePassed(t, e, obj, tg.MediaID)
		_ = wantAPI(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_MEDIA_NOT_READY)
		if d := e.doc(tg.MediaID); d.Status != string(StatusPending) || d.ScreenAttempts != i {
			t.Fatalf("after contended retry %d: doc = %+v, want PENDING with %d claims", i, d, i)
		}
	}
	r, err := finalizeDeadlinePassed(t, e, obj, tg.MediaID)
	if err != nil || r.Status != StatusRejected || r.RejectionReason != reasonAttempts {
		t.Fatalf("9th call = %+v, %v, want REJECTED %q", r, err, reasonAttempts)
	}
	if e.units() != 0 || len(e.mod.byteCalls) != 0 {
		t.Fatalf("contended retries spent units %d or reached Vision (%d calls)", e.units(), len(e.mod.byteCalls))
	}
}
