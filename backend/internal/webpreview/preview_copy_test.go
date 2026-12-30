package webpreview

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

func postPage(t *testing.T, p PostPreview) string {
	t.Helper()
	p.PostID, p.Author, p.CreatedAt = testPostID, AuthorInfo{Handle: "arjun", DisplayName: "Arjun Verma"}, time.Date(2026, 12, 12, 10, 30, 0, 0, time.UTC)
	h := NewHandler(Deps{Origin: "https://dzeroth.com", Flags: fakeFlags{}, Posts: fakePosts{posts: map[string]*PostPreview{testPostID: &p}}})
	rec := httptest.NewRecorder()
	h.ServePost(rec, httptest.NewRequest(http.MethodGet, "/post/"+testPostID, nil))
	if rec.Code != http.StatusOK {
		t.Fatalf("status = %d", rec.Code)
	}
	return rec.Body.String()
}

// The counts read as the app writes them: replies, reposts, likes, one or many, and nothing that is zero.
func TestPostPreview_Counts(t *testing.T) {
	views := int64(1)
	for _, tc := range []struct {
		name      string
		post      PostPreview
		want, not []string
	}{
		{"one of each", PostPreview{LikeCount: 1, ReplyCount: 1, RepostCount: 1, ViewCount: &views},
			[]string{"1 reply<", "1 repost<", "1 like<", "1 view<"}, []string{"1 replies", "1 reposts", "1 likes", "1 views"}},
		{"many", PostPreview{LikeCount: 1234, ReplyCount: 2, RepostCount: 5},
			[]string{"1.2K likes<", "2 replies<", "5 reposts<"}, []string{" view<", " views<"}},
		{"some are zero", PostPreview{LikeCount: 4}, []string{"4 likes<"}, []string{"0 repl", "0 repost"}},
		{"none", PostPreview{Text: "hello"}, nil, []string{`class="stats-row"`, "0 like"}},
	} {
		t.Run(tc.name, func(t *testing.T) {
			body := postPage(t, tc.post)
			for _, w := range tc.want {
				if !strings.Contains(body, w) {
					t.Errorf("missing %q", w)
				}
			}
			for _, n := range tc.not {
				if strings.Contains(body, n) {
					t.Errorf("has %q", n)
				}
			}
		})
	}
}

// A page for strangers says the month someone joined, never the minute, and each preview has its one heading.
func TestProfilePreview_JoinedMonthAndHeading(t *testing.T) {
	// 31 December 20:00 UTC is already January in India.
	p := &ProfilePreview{User: AuthorInfo{Handle: "rohan_dev", DisplayName: "Rohan Verma"}, JoinedAt: time.Date(2026, 12, 31, 20, 0, 0, 0, time.UTC)}
	h := NewHandler(Deps{Origin: "https://dzeroth.com", Profiles: stubProfileReader{profile: p}, Flags: stubFlagChecker{}})
	rec := httptest.NewRecorder()
	h.ServeProfile(rec, httptest.NewRequest(http.MethodGet, "/profile/rohan_dev", nil))
	body := rec.Body.String()
	if !strings.Contains(body, "Joined January 2027<") || strings.Contains(body, "1:30 AM") {
		t.Errorf("joined line is not the month alone")
	}
	one := &ProfilePreview{User: p.User, FollowersCount: 1, PostsCount: 1}
	if got := buildProfileMeta("https://dzeroth.com", one).Description; strings.Contains(got, "1 followers") || strings.Contains(got, "1 posts") {
		t.Errorf("link card text = %q", got)
	}
	for name, page := range map[string]string{"profile": body, "post": postPage(t, PostPreview{Text: "hello"})} {
		if n := strings.Count(page, "<h1"); n != 1 {
			t.Errorf("%s preview has %d h1, want 1", name, n)
		}
	}
}
