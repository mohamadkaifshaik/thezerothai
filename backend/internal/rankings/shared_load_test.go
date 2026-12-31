package rankings

import (
	"context"
	"testing"
)

// slowBoards lets a test hold one snapshot read open, and fails it like Firestore does once its context ends.
type slowBoards struct {
	*memRepo
	started, release chan struct{}
}

func (r *slowBoards) GetSnapshot(ctx context.Context, boardKey string) (*BoardSnapshot, error) {
	close(r.started)
	<-r.release
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	return &BoardSnapshot{BoardKey: boardKey, ScoredCreators: 7}, nil
}

// One board read serves every caller that asks meanwhile, so the first caller leaving must not fail the others.
func TestSharedBoardLoad_OutlivesItsFirstCaller(t *testing.T) {
	repo := &slowBoards{memRepo: &memRepo{}, started: make(chan struct{}), release: make(chan struct{})}
	s := NewService(Deps{Repo: repo})
	first, leave := context.WithCancel(context.Background())
	firstDone := make(chan error, 1)
	go func() {
		_, err := s.getSnapshotCached(first, "city_in.hyd_week_all")
		firstDone <- err
	}()
	<-repo.started
	type got struct {
		board BoardSnapshot
		err   error
	}
	second := make(chan got, 1)
	joined := s.boardLoads.DoChan("/city_in.hyd_week_all", func() (any, error) { panic("a second read started") })
	go func() {
		r := <-joined
		board, _ := r.Val.(BoardSnapshot)
		second <- got{board, r.Err}
	}()
	leave()
	if err := <-firstDone; err == nil {
		t.Fatal("the caller that left got an answer")
	}
	close(repo.release)
	if g := <-second; g.err != nil || g.board.ScoredCreators != 7 {
		t.Fatalf("the waiting caller got %+v, %v, want the board", g.board, g.err)
	}
}
