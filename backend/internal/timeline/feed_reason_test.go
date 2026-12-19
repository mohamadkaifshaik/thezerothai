package timeline

import (
	"testing"

	postsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

type flagMap map[string]bool

func (f flagMap) Enabled(_ string, name string) bool { return f[name] }

func TestApplyFeedReason_PrecedenceAndFlagGate(t *testing.T) {
	ps := []*posts.Post{
		{ID: "1", AuthorID: "viewer"},
		{ID: "2", AuthorID: "followed"},
		{ID: "3", AuthorID: "stranger"},
	}
	following := map[string]bool{"followed": true}

	// Flag off: all UNSPECIFIED.
	srvOff := &Server{deps: Deps{Flags: flagMap{}}}
	viewsOff := []*postsv1.PostView{{}, {}, {}}
	srvOff.applyFeedReason("viewer", viewsOff, ps, following, postsv1.FeedReason_FEED_REASON_COMMUNITY)
	for i, v := range viewsOff {
		if v.GetFeedReason() != postsv1.FeedReason_FEED_REASON_UNSPECIFIED {
			t.Fatalf("flag off: views[%d].FeedReason = %v, want UNSPECIFIED", i, v.GetFeedReason())
		}
	}

	// Home timeline: own post stays UNSPECIFIED, followed gets FOLLOWED.
	srvOn := &Server{deps: Deps{Flags: flagMap{FeedExplainerFlagName: true}}}
	viewsHome := []*postsv1.PostView{{}, {}, {}}
	srvOn.applyFeedReason("viewer", viewsHome, ps, following, postsv1.FeedReason_FEED_REASON_FOLLOWED)
	if viewsHome[0].GetFeedReason() != postsv1.FeedReason_FEED_REASON_UNSPECIFIED {
		t.Errorf("own post on Home = %v, want UNSPECIFIED", viewsHome[0].GetFeedReason())
	}
	if viewsHome[1].GetFeedReason() != postsv1.FeedReason_FEED_REASON_FOLLOWED {
		t.Errorf("followed post on Home = %v, want FOLLOWED", viewsHome[1].GetFeedReason())
	}

	// Community timeline: FOLLOWED > COMMUNITY precedence.
	viewsComm := []*postsv1.PostView{{}, {}, {}}
	srvOn.applyFeedReason("viewer", viewsComm, ps, following, postsv1.FeedReason_FEED_REASON_COMMUNITY)
	if viewsComm[1].GetFeedReason() != postsv1.FeedReason_FEED_REASON_FOLLOWED {
		t.Errorf("followed author in community = %v, want FOLLOWED", viewsComm[1].GetFeedReason())
	}
	if viewsComm[2].GetFeedReason() != postsv1.FeedReason_FEED_REASON_COMMUNITY {
		t.Errorf("non-followed author in community = %v, want COMMUNITY", viewsComm[2].GetFeedReason())
	}
}
