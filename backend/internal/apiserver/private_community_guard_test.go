package apiserver

// The private-community guard (Communities phase 6c-1). A PRIVATE community's posts carry posts.Post.PrivateCommunityID and
// may reach only its members and their authors. Every RPC that answers a post (a dzeroth.posts.v1.Post or EmbeddedPost
// anywhere in its response) must say how it keeps that rule, so this test lists them from the registered descriptors and
// fails when a new one appears without a rule here, or when a listed one is gone (the entry is stale). Adding a row means
// checking the new path against the rule first: the reason is the review note.

import (
	"sort"
	"strings"
	"testing"

	"google.golang.org/protobuf/reflect/protoreflect"
	"google.golang.org/protobuf/reflect/protoregistry"
)

// privatePostRules maps each post-answering procedure to how a private community's post is kept from non-members.
var privatePostRules = map[string]string{
	// posts
	"/dzeroth.posts.v1.PostService/CreatePost":     "answers the caller's own new post (the author always sees it); a quote of a private post is refused (RefuseShare)",
	"/dzeroth.posts.v1.PostService/GetPost":        "viewable: Audience.Decide on the direct surface, a non-member gets the one NOT_FOUND",
	"/dzeroth.posts.v1.PostService/GetThread":      "focal post through viewable (Decide); context posts through contextAllowed (Decide); reply and author-thread rows through rowVisible (privateMember)",
	"/dzeroth.posts.v1.PostService/ListSubReplies": "top reply through viewableResolved (Decide); rows through rowVisible (privateMember)",
	// timelines
	"/dzeroth.timeline.v1.TimelineService/GetHomeTimeline":      "offFeed drops every private post (never fanned out), then audienceFilter (Decide)",
	"/dzeroth.timeline.v1.TimelineService/GetListTimeline":      "offFeed drops every private post, then audienceFilter (Decide)",
	"/dzeroth.timeline.v1.TimelineService/GetUserTimeline":      "audienceFilter (Decide): the profile lists a private post to members and its author only",
	"/dzeroth.timeline.v1.TimelineService/GetCommunityTimeline": "a non-member of a PRIVATE community gets FORBIDDEN private_community before any post read; rows and pins through audienceFilter (Decide)",
	// search and Explore
	"/dzeroth.search.v1.SearchService/SearchPosts":  "filterSnap drops every private post (never indexed), then Decide",
	"/dzeroth.search.v1.SearchService/ExplorePosts": "filterSnap drops every private post, then Decide",
	"/dzeroth.search.v1.SearchService/ExploreMedia": "filterSnap drops every private post, then Decide",
	"/dzeroth.search.v1.SearchService/ExploreFeed":  "filterSnap drops every private post, then Decide",
	// engagement
	"/dzeroth.engagement.v1.EngagementService/ListBookmarks":  "Decide on SurfaceOwnList: a member who left keeps a withheld placeholder only",
	"/dzeroth.engagement.v1.EngagementService/ListLikedPosts": "Decide on SurfaceOwnList: a member who left keeps a withheld placeholder only",
	"/dzeroth.engagement.v1.EngagementService/VotePoll":       "resolveViewable (posts.Viewable, Decide) before the vote",
	// messaging: the shared post card
	"/dzeroth.messaging.v1.MessagingService/SendMessage":       "a private post cannot be shared (postShareCheck: RefuseShare); cards render through ViewableMany (Decide)",
	"/dzeroth.messaging.v1.MessagingService/EditMessage":       "cards render through ViewableMany (Decide) for the reader",
	"/dzeroth.messaging.v1.MessagingService/ListMessages":      "cards render through ViewableMany (Decide) for the reader",
	"/dzeroth.messaging.v1.MessagingService/ListEpochMessages": "cards render through ViewableMany (Decide) for the reader",
	// articles
	"/dzeroth.articles.v1.ArticleService/GetArticle":     "an article's post is never created into a community (no community_id); read through GetForViewer (viewable)",
	"/dzeroth.articles.v1.ArticleService/ListArticles":   "the caller's own article posts (checked against author_id), never in a community",
	"/dzeroth.articles.v1.ArticleService/PublishArticle": "the caller's own article post, never in a community",
	"/dzeroth.articles.v1.ArticleService/UpdateArticle":  "the caller's own published article post, never in a community; read back through GetForViewer",
}

// answersPost reports whether md holds a dzeroth.posts.v1.Post or EmbeddedPost at any depth.
func answersPost(md protoreflect.MessageDescriptor, seen map[protoreflect.FullName]bool) bool {
	switch md.FullName() {
	case "dzeroth.posts.v1.Post", "dzeroth.posts.v1.EmbeddedPost":
		return true
	}
	if seen[md.FullName()] {
		return false
	}
	seen[md.FullName()] = true
	fs := md.Fields()
	for i := 0; i < fs.Len(); i++ {
		if m := fs.Get(i).Message(); m != nil && answersPost(m, seen) {
			return true
		}
	}
	return false
}

// postAnsweringProcedures lists every registered dzeroth procedure whose response holds a post.
func postAnsweringProcedures() []string {
	var out []string
	protoregistry.GlobalFiles.RangeFiles(func(fd protoreflect.FileDescriptor) bool {
		if !strings.HasPrefix(string(fd.Package()), "dzeroth.") {
			return true
		}
		ss := fd.Services()
		for i := 0; i < ss.Len(); i++ {
			ms := ss.Get(i).Methods()
			for j := 0; j < ms.Len(); j++ {
				if answersPost(ms.Get(j).Output(), map[protoreflect.FullName]bool{}) {
					out = append(out, "/"+string(ss.Get(i).FullName())+"/"+string(ms.Get(j).Name()))
				}
			}
		}
		return true
	})
	sort.Strings(out)
	return out
}

func TestPrivateCommunityGuard_EveryPostAnsweringRPCHasARule(t *testing.T) {
	got := postAnsweringProcedures()
	if len(got) == 0 {
		t.Fatal("no post-answering procedure found: the generated packages are not registered in this test binary")
	}
	seen := map[string]bool{}
	for _, p := range got {
		seen[p] = true
		if _, ok := privatePostRules[p]; !ok {
			t.Errorf("%s answers a post but has no private-community rule: check it keeps a PRIVATE community's posts from non-members, then add it to privatePostRules", p)
		}
	}
	for p := range privatePostRules {
		if !seen[p] {
			t.Errorf("privatePostRules lists %s, which no longer answers a post (stale entry)", p)
		}
	}
}

// TestPrivateCommunityGuard_SelfTest proves the scan finds a post at depth (GetHomeTimeline answers PostView, which holds
// Post) and skips a response without one.
func TestPrivateCommunityGuard_SelfTest(t *testing.T) {
	got := postAnsweringProcedures()
	has := func(p string) bool {
		i := sort.SearchStrings(got, p)
		return i < len(got) && got[i] == p
	}
	if !has("/dzeroth.timeline.v1.TimelineService/GetHomeTimeline") {
		t.Error("scan missed GetHomeTimeline (PostView -> Post)")
	}
	if has("/dzeroth.communities.v1.CommunityService/GetCommunity") {
		t.Error("scan listed GetCommunity, which answers no post")
	}
}
