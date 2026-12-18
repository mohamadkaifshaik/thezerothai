package apiserver

import (
	"context"
	"errors"
	"testing"

	"github.com/dzeroth/dzeroth/backend/internal/articles"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/internal/webpreview"
)

type fakePublicArticleReader struct {
	art articles.PublicArticle
	err error
}

func (f fakePublicArticleReader) GetPublished(_ context.Context, _ string) (articles.PublicArticle, error) {
	return f.art, f.err
}

type fakePreviewDirectory struct {
	identity.Directory
	handles  map[string]string
	profiles map[string]identity.Profile
}

func (f fakePreviewDirectory) GetProfiles(_ context.Context, uids []string) (map[string]identity.Profile, error) {
	out := make(map[string]identity.Profile, len(uids))
	for _, u := range uids {
		if p, ok := f.profiles[u]; ok {
			out[u] = p
		}
	}
	return out, nil
}

func (f fakePreviewDirectory) ResolveHandles(_ context.Context, lowers []string) (map[string]string, error) {
	out := make(map[string]string, len(lowers))
	for _, h := range lowers {
		if uid, ok := f.handles[h]; ok {
			out[h] = uid
		}
	}
	return out, nil
}

func TestWebPreviewArticleAdapter_PrivacyAndSuccess(t *testing.T) {
	const uid = "uid-secret-123"
	baseArt := articles.PublicArticle{
		ArticleID:   "art_1234567890abcdef",
		PostID:      "1234567890123456789",
		AuthorID:    uid,
		Title:       "Public Article",
		Excerpt:     "Clean summary",
		ReadTimeMin: 3,
	}
	basePost := &posts.Post{
		ID:       baseArt.PostID,
		AuthorID: uid,
		Kind:     posts.KindPost,
	}
	baseProf := identity.Profile{
		UserID:      uid,
		PublicID:    "u00000000000000000000000001",
		Handle:      "writer",
		DisplayName: "Writer",
		Status:      identity.AccountStatusActive,
	}

	adapter := webPreviewArticleAdapter{
		articles:  fakePublicArticleReader{art: baseArt},
		posts:     stubPostReader{byID: map[string]*posts.Post{baseArt.PostID: basePost}},
		directory: fakePreviewDirectory{profiles: map[string]identity.Profile{uid: baseProf}},
	}
	got, err := adapter.GetPublicArticle(context.Background(), baseArt.ArticleID)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if got.Title != "Public Article" || got.Author.Handle != "writer" {
		t.Fatalf("unexpected preview: %+v", got)
	}

	// Private author fails closed
	privProf := baseProf
	privProf.IsPrivate = true
	adapter.directory = fakePreviewDirectory{profiles: map[string]identity.Profile{uid: privProf}}
	if _, err := adapter.GetPublicArticle(context.Background(), baseArt.ArticleID); !errors.Is(err, webpreview.ErrNotFound) {
		t.Fatalf("private author: got %v, want ErrNotFound", err)
	}

	// Private community root post fails closed
	adapter.directory = fakePreviewDirectory{profiles: map[string]identity.Profile{uid: baseProf}}
	privPost := *basePost
	privPost.PrivateCommunityID = "9999999999999999999"
	adapter.posts = stubPostReader{byID: map[string]*posts.Post{baseArt.PostID: &privPost}}
	if _, err := adapter.GetPublicArticle(context.Background(), baseArt.ArticleID); !errors.Is(err, webpreview.ErrNotFound) {
		t.Fatalf("private community post: got %v, want ErrNotFound", err)
	}
}

func TestWebPreviewProfileAdapter_PrivacyAndSuccess(t *testing.T) {
	const uid = "uid-secret-456"
	dir := fakePreviewDirectory{
		handles: map[string]string{"aanya": uid},
		profiles: map[string]identity.Profile{
			uid: {
				UserID:         uid,
				PublicID:       "u00000000000000000000000002",
				Handle:         "Aanya",
				DisplayName:    "Aanya",
				Bio:            "Hello world",
				Status:         identity.AccountStatusActive,
				FollowersCount: 42,
			},
		},
	}
	adapter := webPreviewProfileAdapter{directory: dir}

	got, err := adapter.GetPublicProfile(context.Background(), "Aanya")
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if got.User.Handle != "Aanya" || got.FollowersCount != 42 {
		t.Fatalf("unexpected profile preview: %+v", got)
	}

	// Suspended user fails closed
	susp := dir.profiles[uid]
	susp.Status = identity.AccountStatusSuspended
	dir.profiles[uid] = susp
	if _, err := adapter.GetPublicProfile(context.Background(), "aanya"); !errors.Is(err, webpreview.ErrNotFound) {
		t.Fatalf("suspended user: got %v, want ErrNotFound", err)
	}

	// Unknown handle fails closed
	if _, err := adapter.GetPublicProfile(context.Background(), "nobody"); !errors.Is(err, webpreview.ErrNotFound) {
		t.Fatalf("unknown handle: got %v, want ErrNotFound", err)
	}
}
