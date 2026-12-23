package firestoreindexes_test

import "testing"

// TestEngagementIndexOverrides (Engagement audit E-14): the like, repost and view-dedupe rows are written on every like,
// repost and post view, so each indexed field costs an index write per row. The fields no query reads are exempt:
// likes.createdAt, reposts.createdAt and reposts.repostPostId (the rows are read by document id), and impressions.postId,
// impressions.day and impressions.createdAt (users/{uid}/impressions is read only by document id and by the eraser's
// unfiltered page). impressions.expireAt is the TTL field, owned by Terraform, and is never declared here. The fields
// that are queried by equality on their automatic index must stay indexed: likes.postId and reposts.postId (post
// deletion's deleteByPost and the like/repost recount) and likes.uid and reposts.uid (account erasure's purgePage and the
// data export, which orders by document id after the uid filter).
func TestEngagementIndexOverrides(t *testing.T) {
	_, path := locate(t)
	ov := readOverrides(t, path)

	for _, k := range [][2]string{
		{"likes", "createdAt"},
		{"reposts", "createdAt"}, {"reposts", "repostPostId"},
		{"impressions", "postId"}, {"impressions", "day"}, {"impressions", "createdAt"}, {"impressions", "posts"},
	} {
		o, ok := ov[k]
		if !ok || o.Indexes == nil || len(o.Indexes) != 0 {
			t.Errorf("%s.%s must be exempt from indexing (\"indexes\": []), got %+v (present %v)", k[0], k[1], o, ok)
		}
	}

	if o, ok := ov[[2]string{"impressions", "expireAt"}]; ok {
		t.Errorf("impressions.expireAt is the TTL field owned by Terraform and must not be declared here, got %+v", o)
	}

	for _, k := range [][2]string{{"likes", "postId"}, {"likes", "uid"}, {"reposts", "postId"}, {"reposts", "uid"}} {
		o, ok := ov[k]
		if !ok {
			continue // no override: the automatic indexes stay
		}
		kept := false
		for _, ix := range o.Indexes {
			if ix.QueryScope == "COLLECTION" && ix.Order == "ASCENDING" {
				kept = true
			}
		}
		if !kept {
			t.Errorf("%s.%s is queried by equality on its automatic index and must stay indexed; the override %+v removes it", k[0], k[1], o)
		}
	}
}
