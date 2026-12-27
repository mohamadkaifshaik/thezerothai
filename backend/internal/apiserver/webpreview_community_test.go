package apiserver

import (
	"context"
	"errors"
	"testing"

	"github.com/dzeroth/dzeroth/backend/internal/communities"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/internal/webpreview"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

type fakeCommunityReader struct {
	c   communities.Community
	err error
}

func (f fakeCommunityReader) Get(context.Context, string) (communities.Community, error) {
	return f.c, f.err
}
func (f fakeCommunityReader) Role(context.Context, string, string) (communities.Role, error) {
	return communities.RoleNone, nil
}
func (f fakeCommunityReader) Memberships(context.Context, string) (communities.Memberships, error) {
	return communities.Memberships{}, nil
}

func TestWebPreviewCommunityAdapter(t *testing.T) {
	const cid = "1234567890123456789"
	on := flags.NewRegistry(flags.Spec{Name: communities.FlagName, Mode: flags.On})
	active := communities.Community{
		ID: cid, Name: "Runners", Description: "Long runs", MemberCount: 12,
		OwnerID: "owner-uid", ModeratorIDs: []string{"mod-uid"},
		Status: communities.StatusActive, Visibility: communities.VisibilityPublic,
	}
	archived := active
	archived.Status = communities.StatusArchived
	suspended := active
	suspended.Status = communities.StatusSuspended
	private := active
	private.Visibility = communities.VisibilityPrivate
	negative := active
	negative.MemberCount = -3

	got, err := webPreviewCommunityAdapter{reader: fakeCommunityReader{c: active}, flags: on}.GetPublicCommunity(context.Background(), cid)
	if err != nil {
		t.Fatalf("active: %v", err)
	}
	want := webpreview.CommunityPreview{CommunityID: cid, Name: "Runners", Description: "Long runs", MemberCount: 12}
	if *got != want {
		t.Fatalf("active = %+v, want %+v", *got, want)
	}
	if got, err := (webPreviewCommunityAdapter{reader: fakeCommunityReader{c: archived}, flags: on}).GetPublicCommunity(context.Background(), cid); err != nil || !got.Archived {
		t.Fatalf("archived = %+v, %v; want Archived", got, err)
	}
	if got, err := (webPreviewCommunityAdapter{reader: fakeCommunityReader{c: negative}, flags: on}).GetPublicCommunity(context.Background(), cid); err != nil || got.MemberCount != 0 {
		t.Fatalf("negative count = %+v, %v; want 0", got, err)
	}

	notFound := []struct {
		name string
		a    webPreviewCommunityAdapter
		id   string
	}{
		{"flag off", webPreviewCommunityAdapter{reader: fakeCommunityReader{c: active}, flags: flags.NewRegistry(flags.Spec{Name: communities.FlagName, Mode: flags.Off})}, cid},
		{"flag allowlist", webPreviewCommunityAdapter{reader: fakeCommunityReader{c: active}, flags: flags.NewRegistry(flags.Spec{Name: communities.FlagName, Mode: flags.Allowlist, Allowlist: map[string]struct{}{"a": {}}})}, cid},
		{"nil flags", webPreviewCommunityAdapter{reader: fakeCommunityReader{c: active}}, cid},
		{"nil reader", webPreviewCommunityAdapter{flags: on}, cid},
		{"bad id", webPreviewCommunityAdapter{reader: fakeCommunityReader{c: active}, flags: on}, "new"},
		{"missing", webPreviewCommunityAdapter{reader: fakeCommunityReader{err: communities.ErrNotFound}, flags: on}, cid},
		{"private", webPreviewCommunityAdapter{reader: fakeCommunityReader{c: private}, flags: on}, cid},
		{"suspended", webPreviewCommunityAdapter{reader: fakeCommunityReader{c: suspended}, flags: on}, cid},
	}
	for _, tc := range notFound {
		if _, err := tc.a.GetPublicCommunity(context.Background(), tc.id); !errors.Is(err, webpreview.ErrNotFound) {
			t.Errorf("%s: err = %v, want ErrNotFound", tc.name, err)
		}
	}

	boom := errors.New("firestore down")
	if _, err := (webPreviewCommunityAdapter{reader: fakeCommunityReader{err: boom}, flags: on}).GetPublicCommunity(context.Background(), cid); !errors.Is(err, boom) {
		t.Errorf("read error = %v, want it passed through (logged, then 404)", err)
	}
}

// onePostReader is a posts.Reader holding one post.
type onePostReader struct {
	posts.Reader
	p *posts.Post
}

func (r onePostReader) Get(context.Context, string) (*posts.Post, error) { return r.p, nil }

type noDirectory struct{ identity.Directory }

// TestWebPreviewPostAdapter_PrivateCommunity: the public preview never renders a private community's post (the missing-post
// page), before any author or protected-set read.
func TestWebPreviewPostAdapter_PrivateCommunity(t *testing.T) {
	const cid = "7000000000000000001"
	p := &posts.Post{ID: "1000000000000000001", AuthorID: "alice", Kind: posts.KindPost, CommunityID: cid, ConversationCommunityID: cid, PrivateCommunityID: cid}
	a := webPreviewPostAdapter{posts: onePostReader{p: p}, directory: noDirectory{}}
	if _, err := a.GetPublicPost(context.Background(), p.ID); !errors.Is(err, webpreview.ErrNotFound) {
		t.Fatalf("err = %v, want webpreview.ErrNotFound", err)
	}
}
