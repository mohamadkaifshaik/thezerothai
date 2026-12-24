package communities

import (
	"context"
	"errors"
	"fmt"
	"slices"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// amongMax is the Firestore limit of one `in` query.
const amongMax = 30

// JoinedAmong implements Repo: which of uids are JOINED, 30 to a query, billed as the member docs that exist (minimum 1).
func (r *FirestoreRepo) JoinedAmong(ctx context.Context, communityID string, uids []string) (map[string]bool, error) {
	if r == nil || r.client == nil {
		return nil, errors.New("communities: repo has no firestore client")
	}
	out := map[string]bool{}
	for chunk := range slices.Chunk(uids, amongMax) {
		refs := make([]*firestore.DocumentRef, len(chunk))
		for i, uid := range chunk {
			refs[i] = r.memberRef(communityID, uid)
		}
		docs, err := r.memberRef(communityID, chunk[0]).Parent.Where(firestore.DocumentID, "in", refs).Documents(ctx).GetAll()
		if err != nil {
			return nil, logger.RedactErr(fmt.Errorf("communities: joined among: %w", err), append([]string{communityID}, uids...)...)
		}
		for _, s := range docs {
			var d memberDoc
			if err := s.DataTo(&d); err != nil {
				return nil, logger.RedactErr(fmt.Errorf("communities: decode member: %w", err), communityID, s.Ref.ID)
			}
			if MemberState(d.State) == MemberJoined {
				out[s.Ref.ID] = true
			}
		}
	}
	return out, nil
}
