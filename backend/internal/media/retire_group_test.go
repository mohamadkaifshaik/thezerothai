package media

import (
	"context"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
)

// The GROUP_AVATAR branch of the profile_media_retired step: the fresh read is groups/{gid}, and the document must belong
// to that group.

const (
	retireGID      = "0123456789abcdef0123456789abcdef"
	retireOtherGID = "fedcba9876543210fedcba9876543210"
)

type fakeGroupImages struct{ urls map[string][]string }

func (f *fakeGroupImages) GroupImageURLs(_ context.Context, gid string) ([]string, bool, error) {
	u, ok := f.urls[gid]
	return u, ok, nil
}

func seedGroupPhoto(e *retireEnv, uploader, gid string) {
	seedProfileImage(e.repo, e.obj, idAvatarOld, uploader, PurposeGroupAvatar, "webp")
	e.repo.docs[idAvatarOld].GroupID = gid
}

func TestRetire_GroupPhoto(t *testing.T) {
	at := retireNow.Add(-time.Hour)
	msg := func(edit func(*RetireMessage)) RetireMessage {
		m := retireMsg(uidA, PurposeGroupAvatar, idAvatarOld, at)
		m.GroupID = retireGID
		if edit != nil {
			edit(&m)
		}
		return m
	}
	tests := []struct {
		name  string
		setup func(e *retireEnv, gi *fakeGroupImages)
		msg   RetireMessage
		want  string
	}{
		{"replaced, uploaded by someone who left: retired", func(e *retireEnv, gi *fakeGroupImages) {
			seedGroupPhoto(e, uidB, retireGID)
			f, th := imgURLs(idAvatarNew, "webp")
			gi.urls[retireGID] = []string{f, th}
		}, msg(nil), "retired"},
		{"the group is gone: retired", func(e *retireEnv, _ *fakeGroupImages) { seedGroupPhoto(e, uidA, retireGID) }, msg(nil), "retired"},
		{"still the group's photo: untouched", func(e *retireEnv, gi *fakeGroupImages) {
			seedGroupPhoto(e, uidA, retireGID)
			f, th := imgURLs(idAvatarOld, "webp")
			gi.urls[retireGID] = []string{f, th}
		}, msg(nil), "still_current"},
		{"another group's photo: refused", func(e *retireEnv, _ *fakeGroupImages) { seedGroupPhoto(e, uidA, retireOtherGID) }, msg(nil), "refused"},
		{"no group id: invalid", func(*retireEnv, *fakeGroupImages) {}, msg(func(m *RetireMessage) { m.GroupID = "" }), "dropped:invalid_message"},
		{"a community id on it: invalid", func(*retireEnv, *fakeGroupImages) {}, msg(func(m *RetireMessage) { m.CommunityID = retireCID }), "dropped:invalid_message"},
		{"a group id on a profile message: invalid", func(*retireEnv, *fakeGroupImages) {}, msg(func(m *RetireMessage) { m.Purpose = string(PurposeAvatar) }), "dropped:invalid_message"},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			e := newRetireEnv(config.ProfileMediaRetireAll)
			gi := &fakeGroupImages{urls: map[string][]string{}}
			e.jobs.WithGroupImages(gi)
			tt.setup(e, gi)
			got, err := e.jobs.Retire(context.Background(), tt.msg)
			if err != nil || got != tt.want {
				t.Fatalf("Retire = %q, %v; want %q", got, err, tt.want)
			}
			if tagged := len(e.tagger.calls) == 2; tagged != (tt.want == "retired") {
				t.Errorf("tagged %d objects for %q", len(e.tagger.calls), got)
			}
		})
	}
	// Not wired yet: the delivery comes back.
	e := newRetireEnv(config.ProfileMediaRetireAll)
	seedGroupPhoto(e, uidA, retireGID)
	if got, err := e.jobs.Retire(context.Background(), msg(nil)); err == nil {
		t.Errorf("unwired = %q, want an error", got)
	}
}
