package media

import (
	"context"
	"errors"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
)

// The COMMUNITY_AVATAR branch of the profile_media_retired step: the fresh read is communities/{cid}, and the document must
// belong to that community (not to the message's uid, the owner who changed it).

const (
	retireCID      = "4000000000000000001"
	retireOtherCID = "4000000000000000002"
)

type fakeCommunityImages struct {
	urls  map[string][]string
	reads int
	err   error
}

func (f *fakeCommunityImages) CommunityImageURLs(_ context.Context, cid string) ([]string, bool, error) {
	f.reads++
	if f.err != nil {
		return nil, false, f.err
	}
	u, ok := f.urls[cid]
	return u, ok, nil
}

func newCommunityRetireEnv(mode config.ProfileMediaRetire) (*retireEnv, *fakeCommunityImages) {
	e := newRetireEnv(mode)
	ci := &fakeCommunityImages{urls: map[string][]string{}}
	e.jobs.WithCommunityImages(ci)
	return e, ci
}

func seedCommunityAvatar(e *retireEnv, id, uploader, cid string) {
	seedProfileImage(e.repo, e.obj, id, uploader, PurposeCommunityAvatar, "webp")
	e.repo.docs[id].CommunityID = cid
}

func communityRetireMsg(uid, cid, id string, at time.Time) RetireMessage {
	m := retireMsg(uid, PurposeCommunityAvatar, id, at)
	m.CommunityID = cid
	return m
}

func TestRetire_CommunityAvatar(t *testing.T) {
	at := retireNow.Add(-time.Hour)
	tests := []struct {
		name   string
		mode   config.ProfileMediaRetire
		setup  func(e *retireEnv, ci *fakeCommunityImages)
		msg    RetireMessage
		want   string
		tagged int
	}{
		{"replaced by the owner, uploaded by a former owner: retired", config.ProfileMediaRetireAll, func(e *retireEnv, ci *fakeCommunityImages) {
			seedCommunityAvatar(e, idAvatarOld, uidB, retireCID)
			f, th := imgURLs(idAvatarNew, "webp")
			ci.urls[retireCID] = []string{f, th}
		}, communityRetireMsg(uidA, retireCID, idAvatarOld, at), "retired", 2},
		{"removed (the community shows none): retired", config.ProfileMediaRetireAll, func(e *retireEnv, ci *fakeCommunityImages) {
			seedCommunityAvatar(e, idAvatarOld, uidA, retireCID)
			ci.urls[retireCID] = nil
		}, communityRetireMsg(uidA, retireCID, idAvatarOld, at), "retired", 2},
		{"still the community's avatar: untouched", config.ProfileMediaRetireAll, func(e *retireEnv, ci *fakeCommunityImages) {
			seedCommunityAvatar(e, idAvatarOld, uidA, retireCID)
			f, th := imgURLs(idAvatarOld, "webp")
			ci.urls[retireCID] = []string{f, th}
		}, communityRetireMsg(uidA, retireCID, idAvatarOld, at), "still_current", 0},
		{"another community's image: refused", config.ProfileMediaRetireAll, func(e *retireEnv, _ *fakeCommunityImages) {
			seedCommunityAvatar(e, idAvatarOld, uidA, retireOtherCID)
		}, communityRetireMsg(uidA, retireCID, idAvatarOld, at), "refused", 0},
		{"a profile avatar named as a community one: refused", config.ProfileMediaRetireAll, func(e *retireEnv, _ *fakeCommunityImages) {
			seedProfileImage(e.repo, e.obj, idAvatarOld, uidA, PurposeAvatar, "webp")
		}, communityRetireMsg(uidA, retireCID, idAvatarOld, at), "refused", 0},
		{"a community avatar named as a profile one: refused", config.ProfileMediaRetireAll, func(e *retireEnv, _ *fakeCommunityImages) {
			seedCommunityAvatar(e, idAvatarOld, uidA, retireCID)
		}, retireMsg(uidA, PurposeAvatar, idAvatarOld, at), "refused", 0},
		{"no community id: invalid", config.ProfileMediaRetireAll, func(*retireEnv, *fakeCommunityImages) {},
			communityRetireMsg(uidA, "", idAvatarOld, at), "dropped:invalid_message", 0},
		{"a community id on a profile message: invalid", config.ProfileMediaRetireAll, func(*retireEnv, *fakeCommunityImages) {},
			func() RetireMessage {
				m := retireMsg(uidA, PurposeAvatar, idAvatarOld, at)
				m.CommunityID = retireCID
				return m
			}(),
			"dropped:invalid_message", 0},
		{"switch off: disabled", config.ProfileMediaRetireOff, func(e *retireEnv, _ *fakeCommunityImages) {
			seedCommunityAvatar(e, idAvatarOld, uidA, retireCID)
		}, communityRetireMsg(uidA, retireCID, idAvatarOld, at), "disabled", 0},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			e, ci := newCommunityRetireEnv(tt.mode)
			tt.setup(e, ci)
			got, err := e.jobs.Retire(context.Background(), tt.msg)
			if err != nil || got != tt.want {
				t.Fatalf("Retire = %q, %v; want %q", got, err, tt.want)
			}
			if len(e.tagger.calls) != tt.tagged {
				t.Errorf("tagged %d objects, want %d", len(e.tagger.calls), tt.tagged)
			}
			if tt.want == "retired" && e.repo.docs[idAvatarOld].RetiredAt == nil {
				t.Error("the document is not retired")
			}
			if tt.msg.Purpose == string(PurposeCommunityAvatar) && e.users.reads != 0 {
				t.Errorf("a community message read users/{uid} %d times", e.users.reads)
			}
		})
	}
}

func TestRetire_CommunityAvatarFailsClosed(t *testing.T) {
	t.Run("not wired", func(t *testing.T) {
		e := newRetireEnv(config.ProfileMediaRetireAll)
		seedCommunityAvatar(e, idAvatarOld, uidA, retireCID)
		if _, err := e.jobs.Retire(context.Background(), communityRetireMsg(uidA, retireCID, idAvatarOld, retireNow)); err == nil {
			t.Fatal("a community message without the community read must nack")
		}
	})
	t.Run("read error nacks", func(t *testing.T) {
		e, ci := newCommunityRetireEnv(config.ProfileMediaRetireAll)
		seedCommunityAvatar(e, idAvatarOld, uidA, retireCID)
		ci.err = errors.New("unavailable")
		if _, err := e.jobs.Retire(context.Background(), communityRetireMsg(uidA, retireCID, idAvatarOld, retireNow)); err == nil {
			t.Fatal("a failed community read must nack")
		}
		if len(e.tagger.calls) != 0 {
			t.Error("tagged on a failed read")
		}
	})
}
