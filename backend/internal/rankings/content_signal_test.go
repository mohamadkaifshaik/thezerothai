package rankings

import (
	"context"
	"errors"
	"testing"

	"connectrpc.com/connect"
)

type stubPostMetaReader struct {
	gotCaller string
	gotPostID string
	meta      *PostMeta
	err       error
}

func (s *stubPostMetaReader) RankingPostMeta(_ context.Context, callerUID, postID string) (*PostMeta, error) {
	s.gotCaller = callerUID
	s.gotPostID = postID
	return s.meta, s.err
}

func TestRecordContentSignal_PassesCallerAndUniformNotFound(t *testing.T) {
	repo := newMemRepo()
	repo.profiles["creator1"] = RankingProfile{UID: "creator1", OptedIn: true}
	pm := &stubPostMetaReader{err: errors.New("unauthorized")}
	svc := NewService(Deps{
		Repo:     repo,
		PostMeta: pm,
		Flags:    &fakeFlags{},
	})

	// Unauthorized/hidden post returns uniform NotFound (never FailedPrecondition media oracle).
	const validPostID = "1234567890123456789"
	recorded, err := svc.RecordContentSignal(context.Background(), "viewer1", validPostID, EventVideoWatch, "idem-key-000000000001")
	if recorded || apiCode(t, err) != connect.CodeNotFound {
		t.Fatalf("unauthorized post: recorded=%v err=%v, want false + CodeNotFound", recorded, err)
	}
	if pm.gotCaller != "viewer1" || pm.gotPostID != validPostID {
		t.Fatalf("RankingPostMeta called with (%q, %q), want (viewer1, %s)", pm.gotCaller, pm.gotPostID, validPostID)
	}

	// Authorized video post records score.
	pm.err = nil
	pm.meta = &PostMeta{PostID: validPostID, AuthorID: "creator1", HasVideo: true}
	recorded, err = svc.RecordContentSignal(context.Background(), "viewer1", validPostID, EventVideoWatch, "idem-key-000000000002")
	if err != nil || !recorded {
		t.Fatalf("authorized video post: recorded=%v err=%v, want true + nil", recorded, err)
	}
}
