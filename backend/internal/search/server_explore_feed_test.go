package search

import (
	"context"
	"testing"

	"connectrpc.com/connect"

	searchv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/search/v1"
)

// feedSvc records the ExploreFeed and MarkNotInterested calls the handler makes.
type feedSvc struct {
	Service
	uid, token, postID string
	size               int32
	calls              int
}

func (f *feedSvc) ExploreFeed(_ context.Context, uid string, size int32, token string) (*searchv1.ExploreFeedResponse, error) {
	f.calls++
	f.uid, f.size, f.token = uid, size, token
	return &searchv1.ExploreFeedResponse{NextPageToken: "next"}, nil
}

func (f *feedSvc) MarkNotInterested(_ context.Context, uid, postID string) error {
	f.calls++
	f.uid, f.postID = uid, postID
	return nil
}

func TestServer_ExploreFeed_PassesRequestAndCaller(t *testing.T) {
	svc := &feedSvc{}
	srv := NewServer(svc)
	if _, err := srv.ExploreFeed(context.Background(), connect.NewRequest(&searchv1.ExploreFeedRequest{})); apiErr(t, err).Code != connect.CodeUnauthenticated {
		t.Fatalf("no caller: err = %v, want Unauthenticated", err)
	}
	if svc.calls != 0 {
		t.Fatal("an unauthenticated call reached the service")
	}
	resp, err := srv.ExploreFeed(signedIn("uid-a"), connect.NewRequest(&searchv1.ExploreFeedRequest{PageSize: 12, PageToken: "tok"}))
	if err != nil {
		t.Fatal(err)
	}
	if svc.uid != "uid-a" || svc.size != 12 || svc.token != "tok" || resp.Msg.GetNextPageToken() != "next" {
		t.Fatalf("service got uid=%q size=%d token=%q (resp %v)", svc.uid, svc.size, svc.token, resp.Msg)
	}
}

func TestServer_MarkNotInterested_EmptyResponse(t *testing.T) {
	svc := &feedSvc{}
	srv := NewServer(svc)
	if _, err := srv.MarkNotInterested(context.Background(), connect.NewRequest(&searchv1.MarkNotInterestedRequest{PostId: "p1"})); apiErr(t, err).Code != connect.CodeUnauthenticated {
		t.Fatalf("no caller: err = %v, want Unauthenticated", err)
	}
	resp, err := srv.MarkNotInterested(signedIn("uid-b"), connect.NewRequest(&searchv1.MarkNotInterestedRequest{PostId: "p1"}))
	if err != nil {
		t.Fatal(err)
	}
	if resp.Msg == nil || svc.uid != "uid-b" || svc.postID != "p1" {
		t.Fatalf("service got uid=%q post=%q, resp %v", svc.uid, svc.postID, resp.Msg)
	}
}

// End to end through the real service: the flag gate applies on the handler path.
func TestServer_ExploreFeed_FlagOff(t *testing.T) {
	r := newEFRig(nil, nil, ef(withoutFlag(FlagExploreFeed)))
	srv := NewServer(r.svc)
	_, err := srv.ExploreFeed(signedIn("u1"), connect.NewRequest(&searchv1.ExploreFeedRequest{}))
	if ae := apiErr(t, err); ae.Metadata["feature"] != FlagExploreFeed {
		t.Fatalf("err = %v, want FEATURE_DISABLED feature=explore_feed", err)
	}
	_, err = srv.MarkNotInterested(signedIn("u1"), connect.NewRequest(&searchv1.MarkNotInterestedRequest{PostId: "p"}))
	if ae := apiErr(t, err); ae.Metadata["feature"] != FlagExploreFeed {
		t.Fatalf("err = %v, want FEATURE_DISABLED feature=explore_feed", err)
	}
}
