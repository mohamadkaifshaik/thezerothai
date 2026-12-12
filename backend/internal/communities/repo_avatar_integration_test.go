//go:build integration

package communities

import (
	"context"
	"fmt"
	"testing"
	"time"

	"cloud.google.com/go/firestore"
	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"

	"github.com/dzeroth/dzeroth/backend/internal/media"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// testAvatarLoader is apiserver's communityAvatarLoader, rebuilt here so the transaction runs against the real media library.
type testAvatarLoader struct{ lib *media.Library }

func (l testAvatarLoader) LoadCommunityAvatar(ctx context.Context, tx *firestore.Transaction, uid, mediaID string) (Avatar, func(store.Batch, string), error) {
	c, err := l.lib.LoadCommunityAvatar(ctx, tx, uid, mediaID)
	if err != nil {
		if media.IsNotReady(err) {
			return Avatar{}, nil, ErrAvatarNotReady
		}
		return Avatar{}, nil, err
	}
	return Avatar{MediaID: c.Ref.ID, URL: c.Ref.URL, ThumbURL: c.Ref.ThumbURL}, c.Attach, nil
}

type stagedRetire struct {
	uid, cid string
	old      Avatar
}

func (e *env) seedMedia(t *testing.T, id, owner string, purpose media.Purpose, edit func(*media.Doc)) {
	t.Helper()
	check := time.Now().UTC().Add(24 * time.Hour)
	d := media.Doc{
		OwnerID: owner, Purpose: string(purpose), Status: string(media.StatusReady), ContentType: "image/webp",
		PublicPath: "m/" + id + ".webp", ThumbPath: "m/" + id + "_t.webp", CreatedAt: time.Now().UTC(), OrphanCheckAt: &check,
	}
	if edit != nil {
		edit(&d)
	}
	if _, err := e.client.Collection("media").Doc(id).Set(context.Background(), d); err != nil {
		t.Fatal(err)
	}
}

// UpdateCommunity sets, replaces and removes the avatar in one transaction with the media attach; a replaced or removed
// avatar's retire job is staged in it; every unusable media id is MEDIA_NOT_READY and writes nothing.
func TestUpdate_AvatarOnTheEmulator(t *testing.T) {
	e := newEnv(t, 100)
	e.repo.WithAvatars(testAvatarLoader{lib: media.NewLibrary(media.NewFirestoreRepo(e.client, media.WriteDeps{}), "https://cdn.test")})
	var staged []stagedRetire
	e.repo.SetAvatarRetirement(func(_ store.Batch, uid, cid string, old Avatar, _ time.Time) error {
		staged = append(staged, stagedRetire{uid, cid, old})
		return nil
	})
	ctx := context.Background()
	com := e.create(t, "owner", 1, "Pics")
	mid := func(n int) string { return fmt.Sprintf("%019d", 9000+n) }
	e.seedMedia(t, mid(1), "owner", media.PurposeCommunityAvatar, nil)
	e.seedMedia(t, mid(2), "owner", media.PurposeCommunityAvatar, nil)
	e.seedMedia(t, mid(3), "stranger", media.PurposeCommunityAvatar, nil)
	e.seedMedia(t, mid(4), "owner", media.PurposeAvatar, nil)
	e.seedMedia(t, mid(5), "owner", media.PurposeCommunityAvatar, func(d *media.Doc) { at := time.Now().UTC(); d.OrphanedAt = &at })
	e.seedMedia(t, mid(6), "owner", media.PurposeCommunityAvatar, func(d *media.Doc) { d.Status = string(media.StatusPending) })
	set := func(n int, id string) (View, error) {
		return e.svc.UpdateCommunity(ctx, "owner", UpdateInput{Key: key(n), CommunityID: com.ID, AvatarMediaID: &id})
	}

	v, err := set(10, mid(1))
	if err != nil {
		t.Fatal(err)
	}
	want1 := Avatar{MediaID: mid(1), URL: "https://cdn.test/m/" + mid(1) + ".webp", ThumbURL: "https://cdn.test/m/" + mid(1) + "_t.webp"}
	if v.Community.Avatar != want1 || e.community(t, com.ID).Avatar != want1 {
		t.Fatalf("avatar = %+v, stored %+v; want %+v", v.Community.Avatar, e.community(t, com.ID).Avatar, want1)
	}
	md, _ := e.data(t, "media/"+mid(1))
	if md["communityId"] != com.ID || md["orphanCheckAt"] != nil {
		t.Errorf("media doc after attach = %v", md)
	}
	if len(staged) != 0 {
		t.Errorf("a first avatar staged a retire: %+v", staged)
	}
	if urls, found, err := e.repo.CommunityImageURLs(ctx, com.ID); err != nil || !found || len(urls) != 2 || urls[0] != want1.URL {
		t.Errorf("CommunityImageURLs = %v, %v, %v", urls, found, err)
	}

	// the same id again changes nothing
	if _, err := set(11, mid(1)); err != nil {
		t.Fatal(err)
	}
	if c := e.community(t, com.ID); c.ModlogSeq != 1 {
		t.Errorf("an unchanged avatar logged: seq %d", c.ModlogSeq)
	}

	// replace: the old one is staged for retirement
	if _, err := set(12, mid(2)); err != nil {
		t.Fatal(err)
	}
	if len(staged) != 1 || staged[0] != (stagedRetire{"owner", com.ID, want1}) {
		t.Errorf("staged = %+v", staged)
	}

	before := e.community(t, com.ID)
	for i, id := range []string{mid(1), mid(3), mid(4), mid(5), mid(6), mid(99)} {
		_, err := set(20+i, id)
		wantAPIErr(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_MEDIA_NOT_READY, nil)
		if c := e.community(t, com.ID); c.Avatar != before.Avatar || c.ModlogSeq != before.ModlogSeq {
			t.Errorf("refused %s wrote: %+v", id, c.Avatar)
		}
	}

	// remove
	v, err = set(30, "")
	if err != nil {
		t.Fatal(err)
	}
	if v.Community.Avatar != (Avatar{}) || e.community(t, com.ID).Avatar != (Avatar{}) {
		t.Errorf("avatar after removal = %+v", e.community(t, com.ID).Avatar)
	}
	if len(staged) != 2 || staged[1].old.MediaID != mid(2) {
		t.Errorf("staged = %+v", staged)
	}
	if urls, _, _ := e.repo.CommunityImageURLs(ctx, com.ID); len(urls) != 0 {
		t.Errorf("urls after removal = %v", urls)
	}
}
