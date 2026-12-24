package communities

import (
	"context"
	"fmt"
	"testing"
	"time"
)

func TestCommunitiesWith(t *testing.T) {
	f := newListFixture()
	ids := make([]string, 7)
	var joined []string
	for i := range ids {
		ids[i] = fmt.Sprintf("%019d", 900+i)
		joined = append(joined, ids[i])
	}
	seedSearch(f, named(ids[1], "Too old", StatusActive), named(ids[2], "Second", StatusActive), named(ids[3], "Fourth", StatusActive),
		named(ids[4], "Closed", StatusSuspended), named(ids[5], "Third", StatusActive), named(ids[6], "Newest", StatusActive))
	f.repo.mships = map[string]Memberships{"u1": {Joined: joined}}
	in := func(cid, uid string, state MemberState) {
		if f.repo.lst.entries == nil {
			f.repo.lst.entries = map[string]MemberEntry{}
		}
		f.repo.lst.entries[cid+"|"+uid] = MemberEntry{State: state, At: time.Unix(1, 0)}
	}
	in(ids[6], "a", MemberJoined)
	in(ids[2], "a", MemberJoined) // an older one says less
	in(ids[6], "b", MemberBanned)
	in(ids[2], "b", MemberJoined)
	in(ids[4], "c", MemberJoined) // not ACTIVE
	in(ids[1], "d", MemberJoined) // past the newest five
	got, err := f.svc.CommunitiesWith(context.Background(), "u1", []string{"a", "b", "c", "d"})
	if err != nil {
		t.Fatal(err)
	}
	if len(got) != 2 || got["a"].Name != "Newest" || got["b"].Name != "Second" {
		t.Errorf("got %v", got)
	}
	if n := len(f.repo.lst.byUIDCalls); n != 4 {
		t.Errorf("member queries = %d, want 4", n)
	}
	if last := f.repo.lst.byUIDCalls[3]; fmt.Sprint(last) != "[b c d]" {
		t.Errorf("still asked about %v", last)
	}

	f.repo.lst.byUIDCalls = nil
	if _, err := f.svc.CommunitiesWith(context.Background(), "u1", []string{"a"}); err != nil || len(f.repo.lst.byUIDCalls) != 1 {
		t.Errorf("did not stop once everyone had one: %v, %v", f.repo.lst.byUIDCalls, err)
	}
}
