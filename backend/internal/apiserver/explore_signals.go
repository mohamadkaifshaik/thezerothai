package apiserver

import (
	"context"
	"sync"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/engagement"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

const (
	// exploreSignalsTTL is how long one uid's recent likes or bookmarks are reused.
	exploreSignalsTTL = 60 * time.Second
	// exploreSignalsMaxEntries bounds the per-instance cache (one entry per uid and half); a full cache drops expired
	// entries first and is emptied if that frees nothing.
	exploreSignalsMaxEntries = 4096
	// exploreSignalsMaxPage is the largest page requested from engagement (its own cap is 50).
	exploreSignalsMaxPage = 50
)

// signalFlags is the per-caller flag read of the adapter (the feature registry).
type signalFlags interface {
	Enabled(uid, name string) bool
}

type signalKey struct {
	uid       string
	bookmarks bool
	n         int
}

type signalEntry struct {
	posts   []*posts.Post
	expires time.Time
}

// exploreSignals implements search.AffinitySignals over the engagement likes list and bookmarks list: the caller's newest
// liked and bookmarked posts, each half read only when its feature (likes_list, bookmarks) is on for the caller, cached 60 s
// per uid. A flag that is off makes that half empty; a read error fails the call (search then runs without signals).
// Note: engagement.Bookmarks.ListBookmarks may prune rows whose post is gone (existing behavior of that read).
type exploreSignals struct {
	likes     engagement.LikesList
	bookmarks engagement.Bookmarks
	flags     signalFlags
	now       func() time.Time

	mu sync.Mutex
	m  map[signalKey]signalEntry
}

func newExploreSignals(likes engagement.LikesList, bookmarks engagement.Bookmarks, flags signalFlags) *exploreSignals {
	return &exploreSignals{likes: likes, bookmarks: bookmarks, flags: flags, now: time.Now, m: map[signalKey]signalEntry{}}
}

// Recent returns at most likes liked and bookmarks bookmarked posts of uid, newest first.
func (s *exploreSignals) Recent(ctx context.Context, uid string, likes, bookmarks int) (liked, bookmarked []*posts.Post, err error) {
	liked, err = s.half(ctx, signalKey{uid: uid, n: likes}, engagement.LikesListFlagName, func(n int32) ([]*posts.Post, error) {
		page, err := s.likes.ListLikedPosts(ctx, uid, n, "")
		return page.Posts, err
	})
	if err != nil {
		return nil, nil, err
	}
	bookmarked, err = s.half(ctx, signalKey{uid: uid, bookmarks: true, n: bookmarks}, engagement.BookmarksFlagName, func(n int32) ([]*posts.Post, error) {
		page, err := s.bookmarks.ListBookmarks(ctx, uid, n, "")
		if err != nil {
			return nil, err
		}
		out := make([]*posts.Post, 0, len(page.Rows))
		for _, r := range page.Rows {
			if r.Post != nil {
				out = append(out, r.Post)
			}
		}
		return out, nil
	})
	if err != nil {
		return nil, nil, err
	}
	return liked, bookmarked, nil
}

func (s *exploreSignals) half(_ context.Context, k signalKey, flag string, read func(n int32) ([]*posts.Post, error)) ([]*posts.Post, error) {
	n := k.n
	if n > exploreSignalsMaxPage {
		n = exploreSignalsMaxPage
	}
	if n <= 0 || !s.flags.Enabled(k.uid, flag) {
		return nil, nil
	}
	k.n = n
	now := s.now()
	s.mu.Lock()
	e, ok := s.m[k]
	s.mu.Unlock()
	if ok && now.Before(e.expires) {
		return e.posts, nil
	}
	got, err := read(int32(n))
	if err != nil {
		return nil, err
	}
	s.mu.Lock()
	if len(s.m) >= exploreSignalsMaxEntries {
		for key, v := range s.m {
			if !now.Before(v.expires) {
				delete(s.m, key)
			}
		}
		if len(s.m) >= exploreSignalsMaxEntries {
			s.m = map[signalKey]signalEntry{}
		}
	}
	s.m[k] = signalEntry{posts: got, expires: now.Add(exploreSignalsTTL)}
	s.mu.Unlock()
	return got, nil
}
