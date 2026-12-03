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

// holdAll takes every slot of a screening semaphore, as a set of other screenings would, and returns the func that frees them.
func holdAll(slot chan struct{}) (release func()) {
	n := cap(slot)
	for range n {
		slot <- struct{}{}
	}
	return func() {
		for range n {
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
	release := holdAll(e.svc.(*service).videoSlot) // a video is being checked on this instance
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
	release := holdAll(e.svc.(*service).videoSlot)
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
