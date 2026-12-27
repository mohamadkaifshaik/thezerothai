package messaging

import (
	"context"
	"maps"
	"slices"
	"sort"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/cursor"
)

// fakeGroups is GroupRepo in memory: it runs the service's change functions on copies, exactly as the Firestore repo
// runs them on a fresh read, and stores only what they say changed.
type fakeGroups struct {
	// uploads is who uploaded a media id that may be a photo.
	uploads  map[string]string
	groups   map[string]GroupDoc
	msgs     map[string]map[string]GroupMsgDoc
	commits  map[string]map[commitPair]GroupCommitDoc
	welcomes map[string]map[string]GroupWelcomeRow // by owner uid, then pointer id
	marks    map[string]map[string]GroupMark       // by uid, then group id
	writes   int
	err      error
}

func (f *fakeGroups) GroupMarks(_ context.Context, uid string) (map[string]GroupMark, error) {
	return maps.Clone(f.marks[uid]), f.err
}

func (f *fakeGroups) SetGroupMark(_ context.Context, uid, gid string, m GroupMark) error {
	if f.marks == nil {
		f.marks = map[string]map[string]GroupMark{}
	}
	if f.marks[uid] == nil {
		f.marks[uid] = map[string]GroupMark{}
	}
	f.marks[uid][gid] = m
	return f.err
}

func (f *fakeGroups) ForgetGroupMark(_ context.Context, uid, gid string) error {
	delete(f.marks[uid], gid)
	return f.err
}

func newFakeGroups() *fakeGroups {
	return &fakeGroups{groups: map[string]GroupDoc{}, msgs: map[string]map[string]GroupMsgDoc{},
		commits: map[string]map[commitPair]GroupCommitDoc{}, welcomes: map[string]map[string]GroupWelcomeRow{}}
}

var _ GroupRepo = (*fakeGroups)(nil)

func cloneGroup(g GroupDoc) GroupDoc {
	g.Members, g.Admins = slices.Clone(g.Members), slices.Clone(g.Admins)
	g.JoinedAt, g.Unread = maps.Clone(g.JoinedAt), maps.Clone(g.Unread)
	g.PendingDevices = slices.Clone(g.PendingDevices)
	g.Devices, g.Rejoin = cloneLists(g.Devices), cloneLists(g.Rejoin)
	return g
}

func cloneLists(m map[string][]string) map[string][]string {
	if m == nil {
		return nil
	}
	out := make(map[string][]string, len(m))
	for k, v := range m {
		out[k] = slices.Clone(v)
	}
	return out
}

func (f *fakeGroups) GetGroup(_ context.Context, gid string) (GroupDoc, bool, error) {
	if f.err != nil {
		return GroupDoc{}, false, f.err
	}
	g, ok := f.groups[gid]
	return cloneGroup(g), ok, nil
}

func (f *fakeGroups) ListGroups(_ context.Context, uid string, after *cursor.Cursor, limit int) ([]GroupRow, error) {
	if f.err != nil {
		return nil, f.err
	}
	var rows []GroupRow
	for id, g := range f.groups {
		if slices.Contains(g.Members, uid) {
			rows = append(rows, GroupRow{ID: id, GroupDoc: cloneGroup(g)})
		}
	}
	sort.Slice(rows, func(i, j int) bool {
		if !rows[i].UpdatedAt.Equal(rows[j].UpdatedAt) {
			return rows[i].UpdatedAt.After(rows[j].UpdatedAt)
		}
		return rows[i].ID > rows[j].ID
	})
	var out []GroupRow
	for _, r := range rows {
		if after != nil && (r.UpdatedAt.After(after.CreatedAt) || (r.UpdatedAt.Equal(after.CreatedAt) && r.ID >= after.DocID)) {
			continue
		}
		out = append(out, r)
		if len(out) == limit {
			break
		}
	}
	return out, nil
}

func (f *fakeGroups) UpdateGroup(ctx context.Context, gid string, fn GroupChange) (GroupDoc, error) {
	g, _, err := f.UpdateGroupMLS(ctx, gid, nil, fn)
	return g, err
}

func (f *fakeGroups) UpdateGroupMLS(_ context.Context, gid string, w *groupMlsWrite, fn GroupChange) (GroupDoc, bool, error) {
	if f.err != nil {
		return GroupDoc{}, false, f.err
	}
	stored, found := f.groups[gid]
	g := cloneGroup(stored)
	if w != nil {
		if c, ok := f.commits[gid][commitPair{w.Gen, w.Epoch}]; ok && c.Hash == w.Commit.Hash {
			return g, true, nil
		}
	}
	photo := g.AvatarMediaID
	events, changed, err := fn(&g, found)
	if err != nil {
		return GroupDoc{}, false, err
	}
	// The repo validates a new photo and fills its URLs (moveGroupPhoto).
	if changed && g.AvatarMediaID != photo && g.AvatarMediaID != "" {
		if f.uploads[g.AvatarMediaID] != g.AvatarBy {
			return GroupDoc{}, false, ErrGroupPhotoNotReady
		}
		g.AvatarURL, g.AvatarThumbURL = "full/"+g.AvatarMediaID, "thumb/"+g.AvatarMediaID
	}
	if changed {
		f.groups[gid] = cloneGroup(g)
		f.writes++
		for _, e := range events {
			f.putMsg(gid, e.ID, e.GroupMsgDoc)
		}
		if w != nil {
			if f.commits[gid] == nil {
				f.commits[gid] = map[commitPair]GroupCommitDoc{}
			}
			f.commits[gid][commitPair{w.Gen, w.Epoch}] = w.Commit
			for _, t := range w.Targets {
				if f.welcomes[t.Owner] == nil {
					f.welcomes[t.Owner] = map[string]GroupWelcomeRow{}
				}
				id := groupWelcomeID(t.DeviceID, gid)
				f.welcomes[t.Owner][id] = GroupWelcomeRow{ID: id, GroupWelcomeDoc: GroupWelcomeDoc{DeviceID: t.DeviceID, GroupID: gid, Gen: w.Gen, Epoch: w.Epoch, CreatedAt: w.Now}, Data: w.Welcome}
			}
		}
	}
	return g, false, nil
}

func (f *fakeGroups) GetGroupCommit(_ context.Context, gid string, gen, epoch int64) (GroupCommitDoc, bool, error) {
	c, ok := f.commits[gid][commitPair{gen, epoch}]
	return c, ok, f.err
}

func (f *fakeGroups) ListGroupCommits(_ context.Context, gid string, after *commitPair, limit int) ([]GroupCommitRow, error) {
	var out []GroupCommitRow
	for _, c := range f.commits[gid] {
		if after == nil || pairAfter(c.Gen, c.Epoch, after.Gen, after.Epoch) {
			out = append(out, c)
		}
	}
	sort.Slice(out, func(i, j int) bool { return pairAfter(out[j].Gen, out[j].Epoch, out[i].Gen, out[i].Epoch) })
	if len(out) > limit {
		out = out[:limit]
	}
	return out, nil
}

func (f *fakeGroups) ListGroupWelcomes(_ context.Context, uid, deviceID string, limit int) ([]GroupWelcomeRow, error) {
	var out []GroupWelcomeRow
	for _, w := range f.welcomes[uid] {
		if w.DeviceID == deviceID {
			out = append(out, w)
		}
	}
	if len(out) > limit {
		out = out[:limit]
	}
	return out, nil
}

func (f *fakeGroups) AckGroupWelcomes(_ context.Context, uid, deviceID string, ids []string) error {
	for _, id := range ids {
		if w, ok := f.welcomes[uid][id]; ok && w.DeviceID == deviceID {
			delete(f.welcomes[uid], id)
		}
	}
	return nil
}

func (f *fakeGroups) putMsg(gid, id string, m GroupMsgDoc) {
	if f.msgs[gid] == nil {
		f.msgs[gid] = map[string]GroupMsgDoc{}
	}
	f.msgs[gid][id] = m
	f.writes++
}

func (f *fakeGroups) UpdateGroupMessage(_ context.Context, gid, msgID string, fn GroupMsgChange) (GroupDoc, GroupMsgDoc, error) {
	if f.err != nil {
		return GroupDoc{}, GroupMsgDoc{}, f.err
	}
	stored, gFound := f.groups[gid]
	g := cloneGroup(stored)
	m, mFound := f.msgs[gid][msgID]
	msgChanged, groupChanged, err := fn(&g, gFound, &m, mFound)
	if err != nil {
		return GroupDoc{}, GroupMsgDoc{}, err
	}
	if msgChanged {
		f.putMsg(gid, msgID, m)
	}
	if groupChanged {
		f.groups[gid] = cloneGroup(g)
		f.writes++
	}
	return g, m, nil
}

func (f *fakeGroups) GetGroupMessage(_ context.Context, gid, msgID string) (GroupMsgDoc, bool, error) {
	if f.err != nil {
		return GroupMsgDoc{}, false, f.err
	}
	m, ok := f.msgs[gid][msgID]
	return m, ok, nil
}

func (f *fakeGroups) ListGroupMessages(_ context.Context, gid string, q GroupMsgQuery) ([]GroupMsgRow, error) {
	if f.err != nil {
		return nil, f.err
	}
	var rows []GroupMsgRow
	for id, m := range f.msgs[gid] {
		rows = append(rows, GroupMsgRow{ID: id, GroupMsgDoc: m})
	}
	var out []GroupMsgRow
	if q.Since != nil {
		sort.Slice(rows, func(i, j int) bool {
			if !rows[i].UpdatedAt.Equal(rows[j].UpdatedAt) {
				return rows[i].UpdatedAt.Before(rows[j].UpdatedAt)
			}
			return rows[i].ID < rows[j].ID
		})
		for _, r := range rows {
			if r.UpdatedAt.After(q.Since.CreatedAt) || (r.UpdatedAt.Equal(q.Since.CreatedAt) && r.ID > q.Since.DocID) {
				out = append(out, r)
			}
		}
	} else {
		sort.Slice(rows, func(i, j int) bool {
			if !rows[i].CreatedAt.Equal(rows[j].CreatedAt) {
				return rows[i].CreatedAt.After(rows[j].CreatedAt)
			}
			return rows[i].ID > rows[j].ID
		})
		for _, r := range rows {
			if r.CreatedAt.Before(q.MinCreated) {
				continue
			}
			if q.After != nil && (r.CreatedAt.After(q.After.CreatedAt) || (r.CreatedAt.Equal(q.After.CreatedAt) && r.ID >= q.After.DocID)) {
				continue
			}
			out = append(out, r)
		}
	}
	if len(out) > q.Limit {
		out = out[:q.Limit]
	}
	return out, nil
}

func (f *fakeGroups) DeleteGroupTreePage(_ context.Context, gid string) (int, error) {
	if f.err != nil {
		return 0, f.err
	}
	n := len(f.msgs[gid])
	delete(f.msgs, gid)
	if n == 0 {
		delete(f.groups, gid)
	}
	return n, nil
}

func (f *fakeGroups) ListOrganizedGroups(_ context.Context, uid, field string, limit int) ([]GroupRow, error) {
	var rows []GroupRow
	for id, g := range f.groups {
		by := g.PinnedBy
		if field == groupsArchived {
			by = g.ArchivedBy
		}
		if slices.Contains(by, uid) {
			rows = append(rows, GroupRow{ID: id, GroupDoc: cloneGroup(g)})
		}
	}
	sortGroupRows(rows)
	return rows[:min(len(rows), limit)], f.err
}

func (f *fakeGroups) CountArchivedGroups(ctx context.Context, uid string) (int64, error) {
	rows, err := f.ListOrganizedGroups(ctx, uid, groupsArchived, maxArchivedCount)
	return int64(len(rows)), err
}
