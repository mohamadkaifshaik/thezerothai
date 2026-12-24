package communities

import (
	"context"
	"sort"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/namekey"
)

// listingState is the fakeRepo's directory and member-page data (guarded by fakeRepo.mu).
type listingState struct {
	rank       []Community            // ListByMemberCount answers these, in this order
	newest     []Community            // ListNewest answers these, in this order
	dirAfter   []*DirectoryAnchor     // the anchor of each ListByMemberCount call
	newAfter   []*DirectoryAnchor     // the anchor of each ListNewest call
	dirCats    []Category             // the category of each directory query
	pages      map[string][]MemberRow // cid|filter -> rows, newest first
	dirCalls   int
	memberQs   []MembersQuery
	entries    map[string]MemberEntry // cid|uid -> member doc (MembersByUID)
	byUIDCalls [][]string
	dirErr     error
	membersErr error
}

func pageKey(cid string, banned bool) string {
	if banned {
		return cid + "|banned"
	}
	return cid + "|joined"
}

func (r *fakeRepo) ListByMemberCount(ctx context.Context, category Category, limit int, after *DirectoryAnchor) ([]Community, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	r.lst.dirCalls++
	r.lst.dirAfter = append(r.lst.dirAfter, after)
	r.lst.dirCats = append(r.lst.dirCats, category)
	if r.lst.dirErr != nil {
		return nil, r.lst.dirErr
	}
	rows := inCategory(r.lst.rank, category)
	if after != nil {
		rows = afterID(rows, after.CommunityID)
	}
	return firstN(rows, limit), nil
}

func (r *fakeRepo) ListNewest(ctx context.Context, category Category, limit int, after *DirectoryAnchor) ([]Community, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	r.lst.dirCalls++
	r.lst.newAfter = append(r.lst.newAfter, after)
	r.lst.dirCats = append(r.lst.dirCats, category)
	if r.lst.dirErr != nil {
		return nil, r.lst.dirErr
	}
	rows := inCategory(r.lst.newest, category)
	if after != nil {
		rows = afterID(rows, after.CommunityID)
	}
	return firstN(rows, limit), nil
}

// inCategory is the rows in category ("": all of them).
func inCategory(rows []Community, category Category) []Community {
	if category == "" {
		return rows
	}
	var out []Community
	for _, c := range rows {
		if c.Category == category {
			out = append(out, c)
		}
	}
	return out
}

// afterID is the rows after the one with id (none when id is absent).
func afterID(rows []Community, id string) []Community {
	for i, c := range rows {
		if c.ID == id {
			return rows[i+1:]
		}
	}
	return nil
}

func firstN(rows []Community, n int) []Community {
	out := append([]Community(nil), rows...)
	if len(out) > n {
		out = out[:n]
	}
	return out
}

func (r *fakeRepo) ListMembers(ctx context.Context, q MembersQuery) ([]MemberRow, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	r.lst.memberQs = append(r.lst.memberQs, q)
	if r.lst.membersErr != nil {
		return nil, r.lst.membersErr
	}
	rows := append([]MemberRow(nil), r.lst.pages[pageKey(q.CommunityID, q.Banned)]...)
	sort.SliceStable(rows, func(i, j int) bool { return rows[i].At.After(rows[j].At) })
	if q.After != nil {
		for i, row := range rows {
			if row.UID == q.After.DocID {
				rows = rows[i+1:]
				break
			}
		}
	}
	if len(rows) > q.Limit {
		rows = rows[:q.Limit]
	}
	return rows, nil
}

// JoinedAmong answers from entries, and records each call in byUIDCalls.
func (r *fakeRepo) JoinedAmong(ctx context.Context, cid string, uids []string) (map[string]bool, error) {
	entries, err := r.MembersByUID(ctx, cid, uids)
	out := map[string]bool{}
	for uid, e := range entries {
		out[uid] = e.State == MemberJoined
	}
	return out, err
}

func (r *fakeRepo) MembersByUID(ctx context.Context, cid string, uids []string) (map[string]MemberEntry, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	r.lst.byUIDCalls = append(r.lst.byUIDCalls, append([]string(nil), uids...))
	if r.lst.membersErr != nil {
		return nil, r.lst.membersErr
	}
	out := map[string]MemberEntry{}
	for _, uid := range uids {
		if e, ok := r.lst.entries[cid+"|"+uid]; ok {
			out[uid] = e
		}
	}
	return out, nil
}

func (s *fakeService) ListCommunities(_ context.Context, uid string, in DirectoryInput) (DirectoryPage, error) {
	s.dirCalls++
	s.gotUser = uid
	s.dirIn = append(s.dirIn, in)
	return DirectoryPage{Views: s.dirViews, NextPageToken: s.dirNext}, s.err
}

func (s *fakeService) SearchCommunityMembers(_ context.Context, uid string, in SearchInput) ([]MemberItem, error) {
	s.searchIn, s.gotUser = append(s.searchIn, in), uid
	return s.searchItems, s.err
}

func (s *fakeService) SearchCommunities(context.Context, string, string, int32, string) (SearchPage, error) {
	return SearchPage{}, s.err
}

func (s *fakeService) ListCommunityMembers(_ context.Context, uid string, in MembersInput) (MembersPage, error) {
	s.membersIn, s.gotUser = append(s.membersIn, in), uid
	return s.members, s.err
}

// SearchByName answers from the stored docs whose NameLower has the prefix and whose status is ACTIVE, in (NameLower, ID) order,
// strictly after the anchor (the index's order and filter).
func (r *fakeRepo) SearchByName(_ context.Context, prefix string, after *NameAnchor, limit int) ([]Community, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	var out []Community
	for _, c := range r.docs {
		if c.Status != StatusActive || !namekey.HasPrefix(c.NameLower, prefix) {
			continue
		}
		if after != nil && (c.NameLower < after.NameLower || (c.NameLower == after.NameLower && c.ID <= after.CommunityID)) {
			continue
		}
		out = append(out, clone(c))
	}
	sort.Slice(out, func(i, j int) bool {
		if out[i].NameLower != out[j].NameLower {
			return out[i].NameLower < out[j].NameLower
		}
		return out[i].ID < out[j].ID
	})
	if len(out) > limit {
		out = out[:limit]
	}
	return out, nil
}
