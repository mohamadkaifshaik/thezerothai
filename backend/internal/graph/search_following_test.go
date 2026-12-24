package graph

import (
	"context"
	"fmt"
	"strings"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

// handleDir is fakeDirectory with a handle search and a count of the profiles asked for.
type handleDir struct {
	*fakeDirectory
	asked    int
	prefixes []string
}

func (d *handleDir) GetProfiles(ctx context.Context, uids []string) (map[string]identity.Profile, error) {
	d.asked += len(uids)
	return d.fakeDirectory.GetProfiles(ctx, uids)
}

func (d *handleDir) SearchHandles(_ context.Context, prefix string, _ int) ([]identity.Profile, error) {
	d.prefixes = append(d.prefixes, prefix)
	var out []identity.Profile
	for _, p := range d.profiles {
		if strings.HasPrefix(p.Handle, prefix) {
			out = append(out, p)
		}
	}
	return out, nil
}

// followingFixture: uid-1 follows the people of names, the last one newest; each is "id|handle|name".
func followingFixture(names ...string) (*service, *fakeRepo, *handleDir) {
	repo := newFakeRepo()
	dir := &handleDir{fakeDirectory: &fakeDirectory{profiles: map[string]identity.Profile{}}}
	set := map[string]bool{}
	var following []string
	for _, n := range names {
		part := strings.Split(n, "|")
		p := activeProfile(part[0], time.Now())
		p.Handle, p.DisplayName = part[1], part[2]
		dir.profiles[part[0]] = p
		set[part[0]] = true
		following = append(following, part[0])
	}
	snap := Snapshot{Following: set}
	repo.snapshots["uid-1"] = snap
	repo.lists = map[string]Lists{"uid-1": {Snapshot: snap, Following: following}}
	svc := newTestServiceWithDirectory(repo, dir.fakeDirectory, Deps{CursorKey: []byte("k")})
	svc.SetDirectory(dir)
	return svc, repo, dir
}

func searched(t *testing.T, svc *service, q string, limit int32) string {
	t.Helper()
	items, err := svc.SearchFollowing(context.Background(), "uid-1", q, limit)
	if err != nil {
		t.Fatalf("%q: %v", q, err)
	}
	for _, it := range items {
		if !it.Relationship.isFollowingState() {
			t.Errorf("%q: %s is not marked as followed", q, it.User.UserID)
		}
	}
	return fmt.Sprint(rowUIDs(items))
}

func TestSearchFollowing_ByNameAndHandle(t *testing.T) {
	svc, _, dir := followingFixture("a|ananya|Ananya Rao", "v|vik|Vikram Shetty", "r|raoul|Raoul D", "s|sana.a|Sana Ali Rao")
	for q, want := range map[string]string{
		"ana":      "[a]",
		"@ana":     "[a]",
		"  RAO ":   "[s r a]", // the newest follow first; a word of the name, a handle
		"vikram s": "[v]",
		"shetty":   "[v]",
		"nya":      "[]", // not inside a word
		"zz":       "[]",
	} {
		if got := searched(t, svc, q, 0); got != want {
			t.Errorf("%q = %s, want %s", q, got, want)
		}
	}
	if got := searched(t, svc, "rao", 2); got != "[s r]" {
		t.Errorf("limit 2 = %s", got)
	}
	if len(dir.prefixes) != 0 {
		t.Errorf("handles were looked up with few follows: %v", dir.prefixes)
	}
}

func TestSearchFollowing_TypingOnReadsNothing(t *testing.T) {
	svc, repo, dir := followingFixture("a|ananya|Ananya Rao", "v|vik|Vikram Shetty")
	searched(t, svc, "zz", 0)
	lists, asked := repo.listCalls, dir.asked
	searched(t, svc, "zzz", 0)
	if repo.listCalls != lists || dir.asked != asked {
		t.Errorf("reads grew: lists %d -> %d, profiles %d -> %d", lists, repo.listCalls, asked, dir.asked)
	}
}

func TestSearchFollowing_OnlyWhoIsStillFollowed(t *testing.T) {
	svc, repo, _ := followingFixture("a|ananya|Ananya Rao", "b|anil|Anil", "c|anita|Anita")
	if got := searched(t, svc, "an", 0); got != "[c b a]" {
		t.Fatalf("before = %s", got)
	}
	repo.snapshots["uid-1"] = Snapshot{Following: map[string]bool{"a": true, "c": true}, BlockedBy: map[string]bool{"c": true}}
	svc.cache.Invalidate("uid-1")
	if got := searched(t, svc, "an", 0); got != "[a]" {
		t.Errorf("after an unfollow and a block = %s", got)
	}
}

func TestSearchFollowing_OlderThanTheNewest500ByHandle(t *testing.T) {
	names := []string{"old|oldest|Very First"}
	for i := range followNamesMax {
		names = append(names, fmt.Sprintf("u%03d|h%03d|N", i, i))
	}
	svc, _, dir := followingFixture(names...)
	stranger := activeProfile("x", time.Now())
	stranger.Handle = "oldie"
	dir.profiles["x"] = stranger
	if got := searched(t, svc, "old", 0); got != "[old]" {
		t.Errorf("by handle = %s, want the old follow and not the stranger", got)
	}
	if got := searched(t, svc, "very", 0); got != "[]" {
		t.Errorf("by name = %s: only the newest are searched by name", got)
	}
	if fmt.Sprint(dir.prefixes) != "[old very]" {
		t.Errorf("prefixes = %v", dir.prefixes)
	}
}

func TestSearchFollowing_Refusals(t *testing.T) {
	svc, repo, _ := followingFixture("a|ananya|Ananya Rao")
	for _, q := range []string{"", "  ", "@", "a\x00", strings.Repeat("a", 51)} {
		if _, err := svc.SearchFollowing(context.Background(), "uid-1", q, 0); err == nil {
			t.Errorf("%q was accepted", q)
		}
	}
	if repo.calls+repo.listCalls != 0 {
		t.Error("a read ran")
	}
}
