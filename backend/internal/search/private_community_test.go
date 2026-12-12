package search

import (
	"reflect"
	"testing"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

// TestExplorePosts_PrivateCommunityPostsAreNeverListed: search and Explore leave a private community's post out for
// everyone (it is never indexed); the other rows are unaffected.
func TestExplorePosts_PrivateCommunityPostsAreNeverListed(t *testing.T) {
	private := mkPost(3, "a")
	private.CommunityID, private.ConversationCommunityID, private.PrivateCommunityID = "7000000000000000001", "7000000000000000001", "7000000000000000001"
	feed := []*posts.Post{private, mkPost(2, "a"), mkPost(1, "b")}
	r := newFeedRig(feed)
	got, _ := drainPosts(t, r, "viewer", 20)
	if want := []string{feed[1].ID, feed[2].ID}; !reflect.DeepEqual(got, want) {
		t.Fatalf("ids = %v, want %v (the private post left out)", got, want)
	}
	// The author too: their members-only post is not searchable.
	if got, _ := drainPosts(t, r, "a", 20); len(got) != 2 {
		t.Fatalf("author: ids = %v, want the two public posts", got)
	}
}
