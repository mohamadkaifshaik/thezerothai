package identity

import (
	"context"
	"sync/atomic"
	"testing"
	"time"
)

// together answers once every one of n callers is waiting, or gives up after a second.
type together struct {
	n       int32
	waiting atomic.Int32
	all     chan struct{}
	missed  atomic.Bool
}

func (g *together) wait() {
	if g.waiting.Add(1) == g.n {
		close(g.all)
	}
	select {
	case <-g.all:
	case <-time.After(time.Second):
		g.missed.Store(true)
	}
}

type gatedBadges struct{ g *together }

func (b gatedBadges) UnreadConversations(context.Context, string) (int64, error) {
	b.g.wait()
	return 2, nil
}

func (b gatedBadges) UnreadNotifications(context.Context, string, time.Time) (int64, error) {
	b.g.wait()
	return 3, nil
}

func (b gatedBadges) PendingFollowRequests(context.Context, string) (int64, error) {
	b.g.wait()
	return 4, nil
}

type messagingOn struct{}

func (messagingOn) EnabledFeatures(string) []string { return []string{MessagingFlag} }

// GetMe is what the app waits for when it starts: its three badge counts are independent reads and run side by side.
func TestGetMe_CountsRunSideBySide(t *testing.T) {
	repo := newFakeRepo()
	repo.profiles["uid-1"] = Profile{UserID: "uid-1", Handle: "alice", HandleLower: "alice", Status: AccountStatusActive, IsPrivate: true}
	b := gatedBadges{&together{n: 3, all: make(chan struct{})}}
	s := New(repo, NewCache(time.Minute), 0, WithMessageBadge(b, nil), WithNotificationBadge(b, nil), WithFollowRequestCounter(b, nil), WithFeatureFlags(messagingOn{}))
	me, err := s.GetMe(context.Background(), "uid-1")
	if err != nil {
		t.Fatal(err)
	}
	if me.UnreadConversationCount != 2 || me.UnreadNotificationCount != 3 || me.PendingFollowRequestCount != 4 {
		t.Errorf("counts = %d, %d, %d; want 2, 3, 4", me.UnreadConversationCount, me.UnreadNotificationCount, me.PendingFollowRequestCount)
	}
	if b.g.missed.Load() {
		t.Error("the counts ran one after another")
	}
}

type panickingBadge struct{}

func (panickingBadge) UnreadConversations(context.Context, string) (int64, error) { panic("boom") }

// A count runs on a goroutine of its own: a panic there costs its badge, not the process or the call.
func TestGetMe_APanickingCountIsAnEmptyBadge(t *testing.T) {
	repo := newFakeRepo()
	repo.profiles["uid-1"] = Profile{UserID: "uid-1", Handle: "alice", HandleLower: "alice", Status: AccountStatusActive}
	s := New(repo, NewCache(time.Minute), 0, WithMessageBadge(panickingBadge{}, nil), WithFeatureFlags(messagingOn{}))
	me, err := s.GetMe(context.Background(), "uid-1")
	if err != nil || me.Profile.Handle != "alice" || me.UnreadConversationCount != 0 {
		t.Fatalf("GetMe = %+v, %v; want the profile with an empty badge", me, err)
	}
}
