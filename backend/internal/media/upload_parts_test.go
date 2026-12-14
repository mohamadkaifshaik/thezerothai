package media

import (
	"context"
	"encoding/base64"
	"encoding/binary"
	"hash/crc32"
	"os"
	"strings"
	"testing"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
)

// paddedClip is blue-clip.mp4 followed by one MP4 "free" box, so it is a valid clip of n bytes (larger than one part).
func paddedClip(t *testing.T, n int) []byte {
	t.Helper()
	clip, err := os.ReadFile("testdata/blue-clip.mp4")
	if err != nil {
		t.Fatal(err)
	}
	pad := n - len(clip)
	if pad < 8 {
		t.Fatalf("n = %d is shorter than the clip", n)
	}
	box := make([]byte, pad)
	binary.BigEndian.PutUint32(box, uint32(pad))
	copy(box[4:], "free")
	return append(clip, box...)
}

func crc32cB64(data []byte) string {
	var b [4]byte
	binary.BigEndian.PutUint32(b[:], crc32.Checksum(data, crc32.MakeTable(crc32.Castagnoli)))
	return base64.StdEncoding.EncodeToString(b[:])
}

// partedItem declares clip as a video uploaded in parts with a JPEG poster.
func partedItem(clip, poster []byte) UploadItem {
	it := item(clip, poster, ContentTypeMP4)
	it.Width, it.Height, it.ThumbContentType = 64, 48, ContentTypeJPEG
	it.FullMD5 = ""
	for i := range PartCount(int64(len(clip))) {
		start := i * UploadPartBytes
		it.PartMD5s = append(it.PartMD5s, md5b64(clip[start:min(start+UploadPartBytes, len(clip))]))
	}
	it.FullCRC32C = crc32cB64(clip)
	return it
}

// putParts models the client's part PUTs (only the listed parts; all when none are listed) and the poster PUT.
func (e *env) putParts(id string, clip, poster []byte, only ...int) {
	full := uploadObject(uidA, id, "mp4")
	for i := range PartCount(int64(len(clip))) {
		if len(only) > 0 && !containsInt(only, i) {
			continue
		}
		start := i * UploadPartBytes
		e.obj.upload[partObject(full, i)] = fakeObject{data: clip[start:min(start+UploadPartBytes, len(clip))], contentType: ContentTypeMP4}
	}
	e.obj.upload[uploadThumbObject(uidA, id, "jpg")] = fakeObject{data: poster, contentType: ContentTypeJPEG}
}

func containsInt(xs []int, x int) bool {
	for _, v := range xs {
		if v == x {
			return true
		}
	}
	return false
}

func TestPartCountAndSizes(t *testing.T) {
	for _, tc := range []struct {
		n    int64
		want int
		last int64
	}{{1, 1, 1}, {UploadPartBytes, 1, UploadPartBytes}, {UploadPartBytes + 1, 2, 1}, {MaxVideoBytes, MaxUploadParts, UploadPartBytes}} {
		if got := PartCount(tc.n); got != tc.want {
			t.Errorf("PartCount(%d) = %d, want %d", tc.n, got, tc.want)
		}
		if got := partSize(tc.n, tc.want-1); got != tc.last {
			t.Errorf("last part of %d = %d, want %d", tc.n, got, tc.last)
		}
	}
	if MaxUploadParts > 32 {
		t.Fatalf("MaxUploadParts = %d: one GCS compose takes at most 32 sources", MaxUploadParts)
	}
}

func TestCreateUpload_PartsSignOneCappedPutPerPart(t *testing.T) {
	e := newEnv(t, envOpts{})
	clip, poster := paddedClip(t, UploadPartBytes+4096), jpegSized("poster", 32, 24)
	it := partedItem(clip, poster)
	in := CreateUploadInput{IdempotencyKey: key1, Purpose: PurposePost, Items: []UploadItem{it}}
	tgs, err := e.svc.CreateUpload(context.Background(), uidA, in)
	if err != nil {
		t.Fatal(err)
	}
	tg := tgs[0]
	if tg.Full.URL != "" || len(tg.Parts) != 2 || tg.Thumb.URL == "" {
		t.Fatalf("target = %+v: want two part URLs and no whole-file URL", tg)
	}
	full := uploadObject(uidA, tg.MediaID, "mp4")
	for i, p := range tg.Parts {
		if p.URL != "https://upload.test/"+partObject(full, i) || p.Headers["Content-MD5"] != it.PartMD5s[i] ||
			p.Headers["x-goog-content-length-range"] != "0,8388608" || p.Headers["Content-Type"] != ContentTypeMP4 {
			t.Fatalf("part %d = %+v", i, p)
		}
	}
	d := e.repo.docs[tg.MediaID]
	if len(d.PartMD5s) != 2 || d.FullCRC32C != it.FullCRC32C || d.FullMD5 != "" || d.UploadPath != full {
		t.Fatalf("doc = %+v", d)
	}
	// Replaying the key re-signs every part for the same media id: how a client resumes after the URLs expired.
	again, err := e.svc.CreateUpload(context.Background(), uidA, in)
	if err != nil || again[0].MediaID != tg.MediaID || len(again[0].Parts) != 2 {
		t.Fatalf("replay = %+v, %v", again, err)
	}
	// The parts are part of the request: other parts under the same key are a different request.
	other := it
	other.PartMD5s = []string{it.PartMD5s[1], it.PartMD5s[0]}
	_, err = e.svc.CreateUpload(context.Background(), uidA, CreateUploadInput{IdempotencyKey: key1, Purpose: PurposePost, Items: []UploadItem{other}})
	_ = wantAPI(t, err, connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_IDEMPOTENCY_KEY_REUSED)
}

func TestCreateUpload_PartsValidation(t *testing.T) {
	clip, poster := paddedClip(t, UploadPartBytes+4096), jpegSized("poster", 32, 24)
	good := partedItem(clip, poster)
	with := func(f func(*UploadItem)) UploadItem {
		it := good
		it.PartMD5s = append([]string(nil), good.PartMD5s...)
		f(&it)
		return it
	}
	for _, tc := range []struct {
		name  string
		it    UploadItem
		field string
	}{
		{"photo in parts", func() UploadItem {
			j := jpegBytes("a")
			it := item(j, jpegBytes("b"), ContentTypeJPEG)
			it.FullMD5, it.PartMD5s, it.FullCRC32C = "", []string{md5b64(j)}, crc32cB64(j)
			return it
		}(), "items[0].full_part_md5s"},
		{"too few parts", with(func(i *UploadItem) { i.PartMD5s = i.PartMD5s[:1] }), "items[0].full_part_md5s"},
		{"too many parts", with(func(i *UploadItem) { i.PartMD5s = append(i.PartMD5s, i.PartMD5s[0]) }), "items[0].full_part_md5s"},
		{"bad part md5", with(func(i *UploadItem) { i.PartMD5s[1] = "nope" }), "items[0].full_part_md5s"},
		{"whole-file md5 too", with(func(i *UploadItem) { i.FullMD5 = md5b64(clip) }), "items[0].full_md5"},
		{"no crc", with(func(i *UploadItem) { i.FullCRC32C = "" }), "items[0].full_crc32c"},
		{"bad crc", with(func(i *UploadItem) { i.FullCRC32C = md5b64(clip) }), "items[0].full_crc32c"},
		{"crc without parts", with(func(i *UploadItem) { i.PartMD5s, i.FullMD5 = nil, md5b64(clip) }), "items[0].full_crc32c"},
		{"no parts and no md5", with(func(i *UploadItem) { i.PartMD5s, i.FullCRC32C = nil, "" }), "items[0].full_md5"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			e := newEnv(t, envOpts{})
			_, err := e.svc.CreateUpload(context.Background(), uidA, CreateUploadInput{IdempotencyKey: key1, Purpose: PurposePost, Items: []UploadItem{tc.it}})
			ae := wantAPI(t, err, connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION)
			if ae.Metadata["field"] != tc.field {
				t.Fatalf("field = %q (%s), want %q", ae.Metadata["field"], ae.Message, tc.field)
			}
			if e.sign.calls != 0 || len(e.repo.docs) != 0 {
				t.Fatal("a refused request must sign nothing and write nothing")
			}
		})
	}
}

// reserveParted runs CreateUpload for clip in parts and answers the media id.
func reserveParted(t *testing.T, e *env, it UploadItem) string {
	t.Helper()
	tgs, err := e.svc.CreateUpload(context.Background(), uidA, CreateUploadInput{IdempotencyKey: key1, Purpose: PurposePost, Items: []UploadItem{it}})
	if err != nil {
		t.Fatal(err)
	}
	return tgs[0].MediaID
}

func TestFinalize_ComposesPartsThenScreensAndPublishes(t *testing.T) {
	e := newEnv(t, envOpts{})
	clip, poster := paddedClip(t, 2*UploadPartBytes+12345), jpegSized("poster", 32, 24)
	id := reserveParted(t, e, partedItem(clip, poster))
	e.putParts(id, clip, poster)
	res, err := e.svc.FinalizeUpload(context.Background(), uidA, []FinalizeItem{{MediaID: id}})
	if err != nil {
		t.Fatal(err)
	}
	if res[0].Status != StatusReady || res[0].Ref.ContentType != ContentTypeMP4 || len(e.obj.public) != 2 {
		t.Fatalf("result = %+v, public = %v", res[0], e.obj.public)
	}
	if e.obj.composes != 1 || len(e.mod.byteCalls) != 1 {
		t.Fatalf("composes = %d, frame sheets = %d", e.obj.composes, len(e.mod.byteCalls))
	}
	// Every private object is gone: the parts once composed, the composed video and poster once published.
	for _, o := range uploadObjects(e.repo.docs[id]) {
		if _, ok := e.obj.upload[o]; ok {
			t.Fatalf("%s is still in the upload bucket", o)
		}
	}
}

func TestFinalize_MissingPartIsNotCompleteAndSpendsNothing(t *testing.T) {
	e := newEnv(t, envOpts{})
	clip, poster := paddedClip(t, 2*UploadPartBytes+1), jpegSized("poster", 32, 24)
	id := reserveParted(t, e, partedItem(clip, poster))
	e.putParts(id, clip, poster, 0, 2) // part 1 never landed
	_, err := e.svc.FinalizeUpload(context.Background(), uidA, []FinalizeItem{{MediaID: id}})
	ae := wantAPI(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_MEDIA_NOT_READY)
	if !strings.Contains(ae.Message, "not complete") {
		t.Fatalf("message = %q", ae.Message)
	}
	d := e.repo.docs[id]
	if e.obj.composes != 0 || len(e.mod.byteCalls) != 0 || d.ScreenAttempts != 0 || d.Status != string(StatusPending) {
		t.Fatalf("composes = %d, sheets = %d, doc = %+v", e.obj.composes, len(e.mod.byteCalls), d)
	}
	// The client PUTs only the missing part and finalizes again.
	e.putParts(id, clip, poster, 1)
	res, err := e.svc.FinalizeUpload(context.Background(), uidA, []FinalizeItem{{MediaID: id}})
	if err != nil || res[0].Status != StatusReady {
		t.Fatalf("after the last part: %+v, %v", res, err)
	}
}

func TestFinalize_PartNotAsSignedIsRejected(t *testing.T) {
	for _, tc := range []struct {
		name  string
		spoil func(e *env, full string)
	}{
		{"short part", func(e *env, full string) {
			p := e.obj.upload[partObject(full, 0)]
			p.data = p.data[:len(p.data)-1]
			e.obj.upload[partObject(full, 0)] = p
		}},
		{"md5 mismatch", func(e *env, full string) {
			p := e.obj.upload[partObject(full, 1)]
			p.attrsMD5 = make([]byte, 16)
			e.obj.upload[partObject(full, 1)] = p
		}},
		{"wrong type", func(e *env, full string) {
			p := e.obj.upload[partObject(full, 1)]
			p.contentType = ContentTypeJPEG
			e.obj.upload[partObject(full, 1)] = p
		}},
	} {
		t.Run(tc.name, func(t *testing.T) {
			e := newEnv(t, envOpts{})
			clip, poster := paddedClip(t, UploadPartBytes+777), jpegSized("poster", 32, 24)
			id := reserveParted(t, e, partedItem(clip, poster))
			e.putParts(id, clip, poster)
			tc.spoil(e, uploadObject(uidA, id, "mp4"))
			res, err := e.svc.FinalizeUpload(context.Background(), uidA, []FinalizeItem{{MediaID: id}})
			if err != nil || res[0].Status != StatusRejected || !strings.Contains(res[0].RejectionReason, "could not be verified") {
				t.Fatalf("result = %+v, %v", res, err)
			}
			if e.obj.composes != 0 || len(e.obj.public) != 0 || len(e.obj.upload) != 0 {
				t.Fatalf("composes = %d, public = %v, left in upload = %v", e.obj.composes, e.obj.public, e.obj.upload)
			}
		})
	}
}

func TestFinalize_ComposedVideoMustMatchTheDeclaredCRC32C(t *testing.T) {
	e := newEnv(t, envOpts{})
	clip, poster := paddedClip(t, UploadPartBytes+777), jpegSized("poster", 32, 24)
	it := partedItem(clip, poster)
	it.FullCRC32C = crc32cB64(append([]byte{1}, clip...)) // well-formed, but not this file's
	id := reserveParted(t, e, it)
	e.putParts(id, clip, poster)
	res, err := e.svc.FinalizeUpload(context.Background(), uidA, []FinalizeItem{{MediaID: id}})
	if err != nil || res[0].Status != StatusRejected || !strings.Contains(res[0].RejectionReason, "could not be verified") {
		t.Fatalf("result = %+v, %v", res, err)
	}
	if e.obj.composes != 1 || len(e.mod.byteCalls) != 0 || len(e.obj.public) != 0 {
		t.Fatalf("composes = %d, sheets = %d, public = %v", e.obj.composes, len(e.mod.byteCalls), e.obj.public)
	}
}

func TestFinalize_AlreadyComposedVideoIsNotComposedAgain(t *testing.T) {
	e := newEnv(t, envOpts{})
	clip, poster := paddedClip(t, UploadPartBytes+777), jpegSized("poster", 32, 24)
	id := reserveParted(t, e, partedItem(clip, poster))
	// An earlier call composed the video and deleted the parts, then failed before screening.
	e.obj.upload[uploadObject(uidA, id, "mp4")] = fakeObject{data: clip, contentType: ContentTypeMP4, composed: true}
	e.obj.upload[uploadThumbObject(uidA, id, "jpg")] = fakeObject{data: poster, contentType: ContentTypeJPEG}
	res, err := e.svc.FinalizeUpload(context.Background(), uidA, []FinalizeItem{{MediaID: id}})
	if err != nil || res[0].Status != StatusReady {
		t.Fatalf("result = %+v, %v", res, err)
	}
	if e.obj.composes != 0 {
		t.Fatalf("composes = %d, want 0", e.obj.composes)
	}
}

// A whole-file video is unchanged: its MD5 is still checked, and the stored object's CRC32C plays no part.
func TestFinalize_WholeFileVideoStillChecksMD5(t *testing.T) {
	e := newEnv(t, envOpts{})
	clip, poster := paddedClip(t, UploadPartBytes+777), jpegSized("poster", 32, 24)
	it := item(clip, poster, ContentTypeMP4)
	it.Width, it.Height, it.ThumbContentType = 64, 48, ContentTypeJPEG
	tgs, err := e.svc.CreateUpload(context.Background(), uidA, CreateUploadInput{IdempotencyKey: key1, Purpose: PurposePost, Items: []UploadItem{it}})
	if err != nil || tgs[0].Full.URL == "" || len(tgs[0].Parts) != 0 {
		t.Fatalf("targets = %+v, %v", tgs, err)
	}
	id := tgs[0].MediaID
	e.obj.upload[uploadObject(uidA, id, "mp4")] = fakeObject{data: clip, contentType: ContentTypeMP4, attrsMD5: make([]byte, 16)}
	e.obj.upload[uploadThumbObject(uidA, id, "jpg")] = fakeObject{data: poster, contentType: ContentTypeJPEG}
	res, err := e.svc.FinalizeUpload(context.Background(), uidA, []FinalizeItem{{MediaID: id}})
	if err != nil || res[0].Status != StatusRejected || e.obj.composes != 0 {
		t.Fatalf("result = %+v, %v, composes = %d", res, err, e.obj.composes)
	}
}
