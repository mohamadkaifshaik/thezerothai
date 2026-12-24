package lists

import (
	"context"
	"fmt"
	"testing"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	listsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/lists/v1"
)

func TestTopic_RoundTripsEveryValue(t *testing.T) {
	t.Parallel()
	for n := range listsv1.ListTopic_name {
		p := listsv1.ListTopic(n)
		topic, err := topicFromProto(p)
		if err != nil || topicToProto(topic) != p || (topic == "") != (n == 0) {
			t.Errorf("%v = %q back as %v, %v", p, topic, topicToProto(topic), err)
		}
	}
	_, err := topicFromProto(99)
	wantAPI(t, err, connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION, map[string]string{"field": "topic"})
	if got := topicToProto("later"); got != listsv1.ListTopic_LIST_TOPIC_UNSPECIFIED {
		t.Errorf("an unknown stored topic = %v", got)
	}
}

// rankedLists answers DiscoverPage from memory, best first.
type rankedLists struct {
	fakeRepo
	rows []List
	read int
}

func (r *rankedLists) DiscoverPage(_ context.Context, after *DiscoverAnchor, limit int) ([]List, error) {
	from := 0
	if after != nil {
		for i, l := range r.rows {
			if l.ID == after.ListID {
				from = i + 1
			}
		}
	}
	page := r.rows[from:min(from+limit, len(r.rows))]
	r.read += len(page)
	return page, nil
}

func TestDiscoverRows_Topic(t *testing.T) {
	t.Parallel()
	repo := &rankedLists{}
	for i := range 450 {
		l := List{ID: fmt.Sprintf("%019d", i+1), FollowerCount: 1000 - i}
		if i%100 == 60 { // 61st, 161st, 261st, 361st
			l.Topic = TopicFood
		}
		repo.rows = append(repo.rows, l)
	}
	s := &service{d: Deps{Repo: repo}}
	ctx := context.Background()

	rows, next, err := s.discoverRows(ctx, TopicFood, nil, 1)
	if err != nil || len(rows) != 1 || next == nil || next.ListID != rows[0].ID {
		t.Fatalf("a full page = %d rows, next %+v, %v; want it to go on right after its last row", len(rows), next, err)
	}
	repo.read = 0
	rows, next, err = s.discoverRows(ctx, TopicFood, next, 20)
	if err != nil || len(rows) != 2 || next == nil || repo.read != discoverScanMax {
		t.Fatalf("second page = %d rows, next %+v after %d reads, %v; want what %d lists hold and a way on", len(rows), next, repo.read, err, discoverScanMax)
	}
	rows, next, err = s.discoverRows(ctx, TopicFood, next, 20)
	if err != nil || len(rows) != 1 || next != nil {
		t.Fatalf("last page = %d rows, next %+v, %v", len(rows), next, err)
	}

	repo.read = 0
	if rows, _, err = s.discoverRows(ctx, "", nil, 20); err != nil || len(rows) != 20 || repo.read != 20 {
		t.Errorf("without a topic = %d rows after %d reads, %v; want one page", len(rows), repo.read, err)
	}
	if discoverBinding("u", TopicFood) == discoverBinding("u", "") {
		t.Error("a page token must be bound to the topic")
	}
}
