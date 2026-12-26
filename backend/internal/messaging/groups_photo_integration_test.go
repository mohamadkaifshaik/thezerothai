//go:build integration

package messaging

import (
	"context"
	"fmt"
	"testing"
	"time"

	"cloud.google.com/go/firestore"
	"connectrpc.com/connect"

	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/internal/media"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// testPhotoLoader is apiserver's groupPhotoLoader, rebuilt here so the transaction runs against the real media library.
type testPhotoLoader struct{ lib *media.Library }

func (l testPhotoLoader) LoadGroupPhoto(ctx context.Context, tx *firestore.Transaction, uid, mediaID string) (GroupPhoto, func(store.Batch, string), error) {
	c, err := l.lib.LoadGroupAvatar(ctx, tx, uid, mediaID)
	if err != nil {
		if media.IsNotReady(err) {
			return GroupPhoto{}, nil, ErrGroupPhotoNotReady
		}
		return GroupPhoto{}, nil, err
	}
	return GroupPhoto{MediaID: c.Ref.ID, By: uid, URL: c.Ref.URL, ThumbURL: c.Ref.ThumbURL}, c.Attach, nil
}

// A photo is set, replaced and left behind in one transaction with its media attach and the old one's retire job; every
// unusable media id is refused and writes nothing.
func TestGroupPhoto_Firestore(t *testing.T) {
	e, svc := groupIT(t)
	ctx, bg := verifiedCtx(), context.Background()
	e.repo.WithGroupPhotos(testPhotoLoader{lib: media.NewLibrary(media.NewFirestoreRepo(e.fs, media.WriteDeps{}), "https://cdn.test")})
	var staged []GroupPhoto
	e.repo.SetGroupPhotoRetirement(func(_ store.Batch, _ string, old GroupPhoto, _ time.Time) error {
		staged = append(staged, old)
		return nil
	})
	mid := func(n int) string { return fmt.Sprintf("%019d", 9100+n) }
	seed := func(n int, owner string, p media.Purpose) {
		check := time.Now().UTC().Add(24 * time.Hour)
		if _, err := e.fs.Collection("media").Doc(mid(n)).Set(bg, media.Doc{OwnerID: owner, Purpose: string(p), Status: string(media.StatusReady),
			ContentType: "image/webp", PublicPath: "m/" + mid(n) + ".webp", ThumbPath: "m/" + mid(n) + "_t.webp", CreatedAt: time.Now().UTC(), OrphanCheckAt: &check}); err != nil {
			t.Fatal(err)
		}
	}
	seed(1, bob, media.PurposeGroupAvatar)
	seed(2, alice, media.PurposeGroupAvatar)
	seed(3, alice, media.PurposeAvatar)
	created, err := svc.CreateGroup(ctx, alice, &messagingv1.CreateGroupRequest{IdempotencyKey: skey(1), Name: "Doubles", MemberIds: []string{bob}})
	if err != nil {
		t.Fatal(err)
	}
	gid := created.GetGroup().GetId()

	resp, err := svc.UpdateGroupSettings(ctx, bob, photoReq(gid, mid(1)))
	if err != nil || resp.GetGroup().GetAvatarUrl() != "https://cdn.test/m/"+mid(1)+".webp" {
		t.Fatalf("set = %q, %v", resp.GetGroup().GetAvatarUrl(), err)
	}
	snap, err := e.fs.Collection("media").Doc(mid(1)).Get(bg)
	if err != nil || snap.Data()["groupId"] != gid || snap.Data()["orphanCheckAt"] != nil {
		t.Fatalf("media doc = %v, %v", snap.Data(), err)
	}
	// Someone else's, one of another purpose, one a group has already, and none: one answer, nothing written.
	for _, n := range []int{1, 3, 99} {
		req := photoReq(gid, mid(n))
		if n == 1 {
			// taken off first, so that the id differs from the group's
			if _, err := svc.UpdateGroupSettings(ctx, alice, photoReq(gid, "")); err != nil {
				t.Fatal(err)
			}
		}
		_, err := svc.UpdateGroupSettings(ctx, alice, req)
		wantGroupCode(t, err, connect.CodeFailedPrecondition)
	}
	if len(staged) != 1 || staged[0].MediaID != mid(1) || staged[0].By != bob {
		t.Fatalf("staged = %+v", staged)
	}
	if _, err := svc.UpdateGroupSettings(ctx, alice, photoReq(gid, mid(2))); err != nil {
		t.Fatal(err)
	}
	if urls, found, err := e.repo.GroupImageURLs(bg, gid); err != nil || !found || len(urls) != 2 {
		t.Errorf("GroupImageURLs = %v %v %v", urls, found, err)
	}
	// The group is deleted with its photo still on it (an erased last member): the photo is handed over.
	for {
		n, err := e.repo.DeleteGroupTreePage(bg, gid)
		if err != nil {
			t.Fatal(err)
		}
		if n == 0 {
			break
		}
	}
	if len(staged) != 2 || staged[1].MediaID != mid(2) {
		t.Errorf("staged = %+v", staged)
	}
	if _, found, err := e.repo.GetGroup(bg, gid); err != nil || found {
		t.Errorf("group after delete: found %v, %v", found, err)
	}
}
