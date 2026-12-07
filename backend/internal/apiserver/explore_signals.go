package apiserver

import (
	"context"
	"fmt"
	"sync"
	"time"

	"golang.org/x/sync/singleflight"

	"github.com/dzeroth/dzeroth/backend/internal/engagement"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

const (
	// exploreSignalsTTL is how long one uid's recent likes or bookmarks are reused.
	exploreSignalsTTL = 60 * time.Second
	// exploreSignalsMaxEntries bounds the per-instance cache (one entry per uid and half); a full cache drops expired
	// entries first and, if that frees nothing, an arbitrary half of the live ones (never all of them at once, so a full
	// cache is no cliff where every caller misses together).
	exploreSignalsMaxEntries = 4096
	// exploreSignalsReadTimeout bounds one shared read, which is detached from the first caller's cancellation.
	exploreSignalsReadTimeout = 10 * time.Second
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
// per uid. Concurrent misses of one {uid, kind, n} share one read (singleflight). A flag that is off makes that half empty; a read error fails the call (search then runs without signals).
// Note: engagement.Bookmarks.ListBookmarks may prune rows whose post is gone (existing behavior of that read).
type exploreSignals struct {
	likes     engagement.LikesList
	bookmarks engagement.Bookmarks
	flags     signalFlags
	now       func() time.Time

	mu sync.Mutex
	m  map[signalKey]signalEntry
	sf singleflight.Group
}

func newExploreSignals(likes engagement.LikesList, bookmarks engagement.Bookmarks, flags signalFlags) *exploreSignals {
	return &exploreSignals{likes: likes, bookmarks: bookmarks, flags: flags, now: time.Now, m: map[signalKey]signalEntry{}}
}

// Recent returns at most likes liked and bookmarks bookmarked posts of uid, newest first.
func (s *exploreSignals) Recent(ctx context.Context, uid string, likes, bookmarks int) (liked, bookmarked []*posts.Post, err error) {
	liked, err = s.half(ctx, signalKey{uid: uid, n: likes}, engagement.LikesListFlagName, func(ctx context.Context, n int32) ([]*posts.Post, error) {
		page, err := s.likes.ListLikedPosts(ctx, uid, n, "")
		return page.Posts, err
	})
	if err != nil {
		return nil, nil, err
	}
	bookmarked, err = s.half(ctx, signalKey{uid: uid, bookmarks: true, n: bookmarks}, engagement.BookmarksFlagName, func(ctx context.Context, n int32) ([]*posts.Post, error) {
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

func (s *exploreSignals) half(ctx context.Context, k signalKey, flag string, read func(ctx context.Context, n int32) ([]*posts.Post, error)) ([]*posts.Post, error) {
	n := k.n
	if n > exploreSignalsMaxPage {
		n = exploreSignalsMaxPage
	}
	if n <= 0 || !s.flags.Enabled(k.uid, flag) {
		return nil, nil
	}
	k.n = n
	if got, ok := s.cached(k); ok {
		return got, nil
	}
	v, err, _ := s.sf.Do(fmt.Sprintf("%s|%t|%d", k.uid, k.bookmarks, k.n), func() (any, error) {
		if got, ok := s.cached(k); ok { // the previous flight filled it between our miss and Do
			return got, nil
		}
		rctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), exploreSignalsReadTimeout)
		defer cancel()
		got, err := read(rctx, int32(n)) //nolint:gosec // n is clamped to 1..exploreSignalsMaxPage above
		if err != nil {
			return nil, err
		}
		s.put(k, got)
		return got, nil
	})
	if err != nil {
		return nil, err
	}
	return v.([]*posts.Post), nil
}

func (s *exploreSignals) cached(k signalKey) ([]*posts.Post, bool) {
	now := s.now()
	s.mu.Lock()
	defer s.mu.Unlock()
	e, ok := s.m[k]
	if !ok || !now.Before(e.expires) {
		return nil, false
	}
	return e.posts, true
}

// put stores k. A full cache drops its expired entries, then (if that freed nothing) an arbitrary half of the rest.
func (s *exploreSignals) put(k signalKey, got []*posts.Post) {
	now := s.now()
	s.mu.Lock()
	defer s.mu.Unlock()
	if len(s.m) >= exploreSignalsMaxEntries {
		for key, v := range s.m {
			if !now.Before(v.expires) {
				delete(s.m, key)
			}
		}
		if len(s.m) >= exploreSignalsMaxEntries {
			for key := range s.m {
				if len(s.m) < exploreSignalsMaxEntries/2 {
					break
				}
				delete(s.m, key)
			}
		}
	}
	s.m[k] = signalEntry{posts: got, expires: now.Add(exploreSignalsTTL)}
}
