package apiserver

import (
	"context"
	"errors"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/internal/webpreview"
)

type stubPostReader struct {
	posts.Reader
	byID map[string]*posts.Post
}

func (s stubPostReader) Get(_ context.Context, id string) (*posts.Post, error) {
	if p, ok := s.byID[id]; ok {
		return p, nil
	}
	return nil, posts.ErrNotFound
}

type stubDirectory struct {
	identity.Directory
	profiles map[string]identity.Profile
}

func (d stubDirectory) GetProfiles(_ context.Context, uids []string) (map[string]identity.Profile, error) {
	out := make(map[string]identity.Profile, len(uids))
	for _, uid := range uids {
		if p, ok := d.profiles[uid]; ok {
			out[uid] = p
		}
	}
	return out, nil
}

func TestWebPreviewPostAdapter_HidesCommunityHiddenPosts(t *testing.T) {
	dir := stubDirectory{profiles: map[string]identity.Profile{
		"author1": {UserID: "author1", Handle: "alice", DisplayName: "Alice", Status: identity.AccountStatusActive},
	}}
	reader := stubPostReader{byID: map[string]*posts.Post{
		"p-hidden": {
			ID:              "p-hidden",
			AuthorID:        "author1",
			Kind:            posts.KindPost,
			Text:            "mod hidden",
			CommunityHidden: true,
		},
		"p-repost-hidden": {
			ID:         "p-repost-hidden",
			AuthorID:   "author1",
			Kind:       posts.KindRepost,
			RepostOfID: "p-hidden",
		},
	}}
	adapter := webPreviewPostAdapter{posts: reader, directory: dir}

	for _, id := range []string{"p-hidden", "p-repost-hidden"} {
		_, err := adapter.GetPublicPost(context.Background(), id)
		if !errors.Is(err, webpreview.ErrNotFound) {
			t.Fatalf("GetPublicPost(%s): err = %v, want webpreview.ErrNotFound", id, err)
		}
	}
}

func TestWebPreviewPostAdapter_TombstonesUnavailableQuoteAuthors(t *testing.T) {
	now := time.Now().UTC()
	dir := stubDirectory{profiles: map[string]identity.Profile{
		"quoter":    {UserID: "quoter", Handle: "quoter", DisplayName: "Quoter", Status: identity.AccountStatusActive},
		"active":    {UserID: "active", Handle: "active", DisplayName: "Active", Status: identity.AccountStatusActive},
		"suspended": {UserID: "suspended", Handle: "bad", DisplayName: "Suspended", Status: identity.AccountStatusSuspended},
		"deleting":  {UserID: "deleting", Handle: "bye", DisplayName: "Deleting", Status: identity.AccountStatusDeleting},
		"private":   {UserID: "private", Handle: "priv", DisplayName: "Private", Status: identity.AccountStatusActive, IsPrivate: true},
	}}

	makeQuote := func(id, embUID string) *posts.Post {
		return &posts.Post{
			ID:               id,
			AuthorID:         "quoter",
			Kind:             posts.KindQuote,
			Text:             "quoting",
			EmbeddedAuthorID: embUID,
			Embedded: &posts.Embedded{
				PostID: "orig-" + id,
				Author: posts.AuthorSnapshot{UserID: embUID, Handle: embUID, DisplayName: "Name " + embUID, AvatarURL: "https://img/" + embUID},
				Text:   "secret text",
			},
			CreatedAt: now,
		}
	}

	reader := stubPostReader{byID: map[string]*posts.Post{
		"q-active":    makeQuote("q-active", "active"),
		"q-suspended": makeQuote("q-suspended", "suspended"),
		"q-deleting":  makeQuote("q-deleting", "deleting"),
		"q-private":   makeQuote("q-private", "private"),
		"q-erased":    makeQuote("q-erased", "erased-uid"),
	}}
	adapter := webPreviewPostAdapter{posts: reader, directory: dir}

	// Active public embedded author is preserved.
	got, err := adapter.GetPublicPost(context.Background(), "q-active")
	if err != nil {
		t.Fatalf("q-active: %v", err)
	}
	if got.Embedded == nil || got.Embedded.Unavailable || got.Embedded.Author.Handle != "active" || got.Embedded.Text != "secret text" {
		t.Fatalf("q-active embedded = %+v, want intact embedded quote", got.Embedded)
	}

	// Suspended, deleting, private, and erased embedded authors must be tombstoned.
	for _, id := range []string{"q-suspended", "q-deleting", "q-private", "q-erased"} {
		got, err := adapter.GetPublicPost(context.Background(), id)
		if err != nil {
			t.Fatalf("%s: unexpected err %v", id, err)
		}
		if got.Embedded == nil || !got.Embedded.Unavailable {
			t.Fatalf("%s: embedded = %+v, want Unavailable tombstone", id, got.Embedded)
		}
		if got.Embedded.Text != "" || got.Embedded.Author.Handle != "" || got.Embedded.Author.DisplayName != "" || got.Embedded.Author.AvatarURL != "" {
			t.Fatalf("%s: tombstone leaked embedded data: %+v", id, got.Embedded)
		}
	}
}
