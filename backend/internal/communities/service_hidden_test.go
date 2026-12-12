package communities

import (
	"context"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
)

// fakeHidden answers canned rows and records each call.
type fakeHidden struct {
	rows  []HiddenRow
	n     int
	calls []struct {
		after string
		limit int
	}
}

func (h *fakeHidden) ListHiddenRows(_ context.Context, _, after string, limit int) ([]HiddenRow, string, int, error) {
	h.calls = append(h.calls, struct {
		after string
		limit int
	}{after, limit})
	last := ""
	if len(h.rows) > 0 {
		last = h.rows[len(h.rows)-1].PostID
	}
	return h.rows, last, h.n, nil
}

func hiddenFixture() (*fixture, *fakeHidden) {
	f := newFixture()
	f.seed(Community{ID: testCID, OwnerID: ownerUID, ModeratorIDs: []string{modUID}, Status: StatusActive})
	h := &fakeHidden{}
	f.svc.d.Hidden = h
	f.svc.d.CursorKey = []byte("0123456789abcdef0123456789abcdef")
	return f, h
}

// The page size is clamped, Moderated and Other rows are dropped, and a full query page (even one shortened by the drop) carries a token
// that resumes after the query's last row.
func TestListHiddenCommunityPosts_PageAndFilter(t *testing.T) {
	f, h := hiddenFixture()
	at := testNow.Add(-time.Hour)
	h.rows = []HiddenRow{
		{PostID: "0000000000000000901", HiddenAt: at},
		{PostID: "0000000000000000902", Reply: true},
		{PostID: "0000000000000000903", Moderated: true},
		{PostID: "0000000000000000904", Other: true},
	}
	h.n = 4
	page, err := f.svc.ListHiddenCommunityPosts(context.Background(), modUID, HiddenInput{CommunityID: testCID, PageSize: 4})
	if err != nil {
		t.Fatal(err)
	}
	if len(page.Items) != 2 || page.Items[0].PostID != "0000000000000000901" || !page.Items[1].Reply || page.NextPageToken == "" {
		t.Fatalf("page = %+v", page)
	}
	if _, err := f.svc.ListHiddenCommunityPosts(context.Background(), modUID, HiddenInput{CommunityID: testCID, PageSize: 4, PageToken: page.NextPageToken}); err != nil {
		t.Fatal(err)
	}
	if got := h.calls[1]; got.after != "0000000000000000904" || got.limit != 4 {
		t.Errorf("second call = %+v, want after the query's last row", got)
	}
	for _, tc := range []struct{ in, want int32 }{{0, HiddenPageDefault}, {-3, HiddenPageDefault}, {500, HiddenPageMax}} {
		h.n = 0
		if _, err := f.svc.ListHiddenCommunityPosts(context.Background(), ownerUID, HiddenInput{CommunityID: testCID, PageSize: tc.in}); err != nil {
			t.Fatal(err)
		}
		if got := h.calls[len(h.calls)-1].limit; got != int(tc.want) {
			t.Errorf("page_size %d read %d, want %d", tc.in, got, tc.want)
		}
	}
	h.n = 1
	if p, _ := f.svc.ListHiddenCommunityPosts(context.Background(), ownerUID, HiddenInput{CommunityID: testCID, PageSize: 4}); p.NextPageToken != "" {
		t.Error("a short query page carried a token")
	}
}

// Refusals come before the posts are read: a bad id or token (before any read), a member, a SUSPENDED community.
func TestListHiddenCommunityPosts_RefusalsReadNoPosts(t *testing.T) {
	f, h := hiddenFixture()
	_, err := f.svc.ListHiddenCommunityPosts(context.Background(), modUID, HiddenInput{CommunityID: "x"})
	wantAPIErr(t, err, connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION, map[string]string{"field": "community_id"})
	_, err = f.svc.ListHiddenCommunityPosts(context.Background(), modUID, HiddenInput{CommunityID: testCID, PageToken: "garbage"})
	wantAPIErr(t, err, connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION, map[string]string{"field": "page_token"})
	_, err = f.svc.ListHiddenCommunityPosts(context.Background(), "member1", HiddenInput{CommunityID: testCID})
	wantAPIErr(t, err, connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_FORBIDDEN, map[string]string{"reason": "not_moderator"})
	f.seed(Community{ID: otherCID, OwnerID: ownerUID, Status: StatusSuspended})
	_, err = f.svc.ListHiddenCommunityPosts(context.Background(), ownerUID, HiddenInput{CommunityID: otherCID})
	wantAPIErr(t, err, connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, nil)
	if len(h.calls) != 0 {
		t.Errorf("posts read %d times on refusals", len(h.calls))
	}
}
