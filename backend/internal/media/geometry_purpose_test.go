package media

import (
	"context"
	"fmt"
	"testing"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
)

// CreateUpload holds a still image's declared size to what the official client produces for its purpose (posts at most
// 2,048 px a side, avatars a square of at most 400 px). verify then holds the real pixels to the declaration (B14).
func TestCreateUpload_PurposeGeometry(t *testing.T) {
	sized := func(ct string, w, h int) UploadItem {
		full, thumb := jpegBytes("a"), jpegBytes("b")
		it := item(full, thumb, ct)
		it.Width, it.Height = w, h
		return it
	}
	tests := []struct {
		purpose Purpose
		item    UploadItem
		ok      bool
	}{
		// Posts: the long edge, in either orientation; no aspect-ratio bound (the composer allows very thin photos).
		{PurposePost, sized(ContentTypeJPEG, 2048, 1536), true},
		{PurposePost, sized(ContentTypeWebP, 1536, 2048), true},
		{PurposePost, sized(ContentTypeJPEG, 1800, 1350), true},
		{PurposePost, sized(ContentTypeJPEG, 2048, 1), true},
		{PurposePost, sized(ContentTypeJPEG, 1, 2048), true},
		{PurposePost, sized(ContentTypeJPEG, 2049, 1536), false},
		{PurposePost, sized(ContentTypeWebP, 1536, 2049), false},
		{PurposePost, sized(ContentTypeJPEG, 4096, 4096), false},
		{PurposePost, sized(ContentTypeJPEG, 4096, 1), false},
		// Avatars: a square, at most 400; a smaller source is never upscaled.
		{PurposeAvatar, sized(ContentTypeJPEG, 400, 400), true},
		{PurposeAvatar, sized(ContentTypeWebP, 96, 96), true},
		{PurposeCommunityAvatar, sized(ContentTypeJPEG, 400, 400), true},
		{PurposeAvatar, sized(ContentTypeJPEG, 401, 401), false},
		{PurposeAvatar, sized(ContentTypeJPEG, 400, 399), false},
		{PurposeAvatar, sized(ContentTypeJPEG, 4096, 4096), false},
		{PurposeCommunityAvatar, sized(ContentTypeWebP, 400, 300), false},
	}
	for i, tt := range tests {
		t.Run(fmt.Sprintf("%s %s %dx%d", tt.purpose, tt.item.ContentType, tt.item.Width, tt.item.Height), func(t *testing.T) {
			e := newEnv(t, envOpts{})
			_, err := e.svc.CreateUpload(context.Background(), uidA, CreateUploadInput{
				IdempotencyKey: fmt.Sprintf("geometry-key-%04d", i), Purpose: tt.purpose, Items: []UploadItem{tt.item},
			})
			if tt.ok {
				if err != nil {
					t.Fatalf("refused a size the client produces: %v", err)
				}
				return
			}
			ae := wantAPI(t, err, connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION)
			if ae.Metadata["field"] != "items[0].width" {
				t.Fatalf("field = %q", ae.Metadata["field"])
			}
			if e.sign.calls != 0 || len(e.repo.docs) != 0 {
				t.Fatal("a refused size must sign nothing and write nothing")
			}
		})
	}
}

// The per-purpose caps never apply to GIFs and videos, which keep their own bounds (GIF_MAX_EDGE, 1,920).
func TestCreateUpload_PurposeGeometrySparesMotionMedia(t *testing.T) {
	e := newEnv(t, envOpts{})
	gif := item(jpegBytes("g"), jpegBytes("h"), ContentTypeGIF)
	gif.ThumbContentType, gif.Width, gif.Height = ContentTypeJPEG, 1280, 1280
	if _, err := e.svc.CreateUpload(context.Background(), uidA, CreateUploadInput{IdempotencyKey: "geometry-gif-0001", Purpose: PurposePost, Items: []UploadItem{gif}}); err != nil {
		t.Fatalf("GIF at its own cap refused: %v", err)
	}
}
