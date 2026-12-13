package communities

import (
	"context"
	"errors"
	"fmt"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// ListByMemberCount implements Repo: `communities ORDER BY memberCount DESC, __name__ DESC LIMIT n` on the automatic single-field
// index (shape (ii), proven on dev), after the anchor when there is one; with a category, on its composite index (inCategory).
// Status is not filtered here (the equality plus the order would need a composite index): the caller drops non-ACTIVE rows in
// memory.
func (r *FirestoreRepo) ListByMemberCount(ctx context.Context, category Category, limit int, after *DirectoryAnchor) ([]Community, error) {
	return r.listDescending(ctx, category, "memberCount", limit, after, func(a *DirectoryAnchor) any { return a.MemberCount })
}

// ListNewest implements Repo: `communities ORDER BY createdAt DESC, __name__ DESC LIMIT n` on the automatic single-field index
// (the same shape as ListByMemberCount; Firestore cannot scan __name__ alone descending), after the anchor when there is one;
// with a category, on its composite index (inCategory). Status is not filtered: the caller drops non-ACTIVE rows in memory.
func (r *FirestoreRepo) ListNewest(ctx context.Context, category Category, limit int, after *DirectoryAnchor) ([]Community, error) {
	return r.listDescending(ctx, category, "createdAt", limit, after, func(a *DirectoryAnchor) any { return a.CreatedAt })
}

// listDescending is one directory page: `ORDER BY <field> DESC, __name__ DESC LIMIT n` in category, after the anchor (its
// value of field, then its id) when there is one.
func (r *FirestoreRepo) listDescending(ctx context.Context, category Category, field string, limit int, after *DirectoryAnchor, value func(*DirectoryAnchor) any) ([]Community, error) {
	if r == nil || r.client == nil {
		return nil, errors.New("communities: repo has no firestore client")
	}
	q := r.inCategory(category).OrderBy(field, firestore.Desc).OrderBy(firestore.DocumentID, firestore.Desc)
	if after != nil {
		q = q.StartAfter(value(after), r.ref(after.CommunityID))
	}
	return r.directoryPage(ctx, q, limit)
}

// categoryField is the stored category of a community document.
const categoryField = "category"

// inCategory is the communities collection, or with a category the `category == <name>` filter: with either directory order
// that needs a composite index, (category ASC, memberCount DESC, __name__ DESC) or (category ASC, createdAt DESC, __name__ DESC),
// in firebase/firestore.indexes.json.
func (r *FirestoreRepo) inCategory(category Category) firestore.Query {
	if category == "" {
		return r.col().Query
	}
	return r.col().Where(categoryField, "==", string(category))
}

func (r *FirestoreRepo) directoryPage(ctx context.Context, q firestore.Query, limit int) ([]Community, error) {
	snaps, err := q.Limit(min(max(limit, 1), DirectoryMax)).Documents(ctx).GetAll()
	if err != nil {
		return nil, logger.RedactErr(fmt.Errorf("communities: list directory: %w", err))
	}
	out := make([]Community, 0, len(snaps))
	for _, s := range snaps {
		var d communityDoc
		if err := s.DataTo(&d); err != nil {
			return nil, logger.RedactErr(fmt.Errorf("communities: decode community: %w", err))
		}
		out = append(out, d.community(s.Ref.ID))
	}
	return out, nil
}

// maxMembersByUID bounds one MembersByUID batch: the owner plus COMMUNITY_MAX_MODERATORS (F24), or one identity
// SearchHandles page (F36), with headroom.
const maxMembersByUID = 50

// MembersByUID implements Repo: one GetAll of communities/{cid}/communityMembers/{uid} for each uid. A missing doc, or one
// whose state is neither JOINED nor BANNED (or lacks its time field), is absent from the map.
func (r *FirestoreRepo) MembersByUID(ctx context.Context, communityID string, uids []string) (map[string]MemberEntry, error) {
	if r == nil || r.client == nil {
		return nil, errors.New("communities: repo has no firestore client")
	}
	if len(uids) > maxMembersByUID {
		return nil, fmt.Errorf("communities: members by uid: %d uids, at most %d", len(uids), maxMembersByUID)
	}
	out := make(map[string]MemberEntry, len(uids))
	if len(uids) == 0 {
		return out, nil
	}
	refs := make([]*firestore.DocumentRef, len(uids))
	for i, uid := range uids {
		refs[i] = r.memberRef(communityID, uid)
	}
	snaps, err := r.client.GetAll(ctx, refs)
	if err != nil {
		return nil, logger.RedactErr(fmt.Errorf("communities: members by uid: %w", err), append([]string{communityID}, uids...)...)
	}
	for _, s := range snaps {
		if !s.Exists() {
			continue
		}
		var d memberDoc
		if err := s.DataTo(&d); err != nil {
			return nil, logger.RedactErr(fmt.Errorf("communities: decode member: %w", err), communityID, s.Ref.ID)
		}
		switch MemberState(d.State) {
		case MemberJoined:
			if d.JoinedAt != nil {
				out[s.Ref.ID] = MemberEntry{State: MemberJoined, At: *d.JoinedAt}
			}
		case MemberBanned:
			if d.BannedAt != nil {
				out[s.Ref.ID] = MemberEntry{State: MemberBanned, At: *d.BannedAt}
			}
		}
	}
	return out, nil
}

// ListMembers implements Repo: one page of communities/{cid}/communityMembers ordered by joinedAt (JOINED) or bannedAt (BANNED), newest
// first, `__name__ DESC` as the tie-break (shape (ii)). The presence of the ordered field is the filter, so no equality
// and no composite index.
func (r *FirestoreRepo) ListMembers(ctx context.Context, q MembersQuery) ([]MemberRow, error) {
	if r == nil || r.client == nil {
		return nil, errors.New("communities: repo has no firestore client")
	}
	field, dir := "joinedAt", firestore.Desc
	switch {
	case q.Requested:
		field, dir = "requestedAt", firestore.Asc
	case q.Banned:
		field = "bannedAt"
	}
	query := r.ref(q.CommunityID).Collection(membersSubcollection).OrderBy(field, dir).OrderBy(firestore.DocumentID, dir).Limit(min(max(q.Limit, 1), 50))
	if q.After != nil {
		query = query.StartAfter(q.After.CreatedAt, q.After.DocID)
	}
	snaps, err := query.Documents(ctx).GetAll()
	if err != nil {
		return nil, logger.RedactErr(fmt.Errorf("communities: list members: %w", err), q.CommunityID)
	}
	out := make([]MemberRow, 0, len(snaps))
	for _, s := range snaps {
		var d memberDoc
		if err := s.DataTo(&d); err != nil {
			return nil, logger.RedactErr(fmt.Errorf("communities: decode member: %w", err), q.CommunityID)
		}
		at := d.JoinedAt
		switch {
		case q.Requested:
			at = d.RequestedAt
		case q.Banned:
			at = d.BannedAt
		}
		if at == nil {
			return nil, errors.New("communities: member document without its ordered field")
		}
		out = append(out, MemberRow{UID: s.Ref.ID, At: *at})
	}
	return out, nil
}
