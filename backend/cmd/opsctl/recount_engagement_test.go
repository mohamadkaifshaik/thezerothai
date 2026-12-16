package main

import (
	"bytes"
	"context"
	"errors"
	"strings"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

// fakeEngagementCounts is both halves of recount-likes / recount-reposts: the stored counters and the doc counts.
type fakeEngagementCounts struct {
	plain, pending map[posts.EngagementCount]int64
	likes, reposts int64
	missing        bool
	setErr         error
	set            map[posts.EngagementCount][]int64
}

func (f *fakeEngagementCounts) StoredEngagementCount(_ context.Context, _ string, w posts.EngagementCount) (posts.StoredCount, bool, error) {
	return posts.StoredCount{Plain: f.plain[w], Pending: f.pending[w]}, !f.missing, nil
}

func (f *fakeEngagementCounts) SetEngagementCount(_ context.Context, _ string, w posts.EngagementCount, n int64) error {
	if f.setErr != nil {
		return f.setErr
	}
	if f.set == nil {
		f.set = map[posts.EngagementCount][]int64{}
	}
	f.set[w] = append(f.set[w], n)
	return nil
}

func (f *fakeEngagementCounts) CountLikes(context.Context, string) (int64, error) {
	return f.likes, nil
}
func (f *fakeEngagementCounts) CountReposts(context.Context, string) (int64, error) {
	return f.reposts, nil
}

func TestRecountEngagement(t *testing.T) {
	const pid = "0000000000000000001"
	lk, rp := posts.EngagementLikes, posts.EngagementReposts
	tests := []struct {
		name    string
		cmd     string
		f       *fakeEngagementCounts
		args    []string
		code    int
		wantSet map[posts.EngagementCount][]int64
		wantOut string
		wantErr string
	}{
		{name: "likes dry run by default", cmd: "recount-likes", f: &fakeEngagementCounts{plain: map[posts.EngagementCount]int64{lk: 5}, likes: 3},
			args: []string{"--post", pid}, wantOut: "dry-run: would set like_count to 3"},
		{name: "likes write repairs", cmd: "recount-likes", f: &fakeEngagementCounts{plain: map[posts.EngagementCount]int64{lk: 5}, likes: 3},
			args: []string{"--post", pid, "--write"}, wantSet: map[posts.EngagementCount][]int64{lk: {3}}, wantOut: "set like_count to 3"},
		{name: "reposts write repairs the repost counter only", cmd: "recount-reposts", f: &fakeEngagementCounts{plain: map[posts.EngagementCount]int64{rp: 4, lk: 9}, likes: 9, reposts: 2},
			args: []string{"--post", pid, "--write"}, wantSet: map[posts.EngagementCount][]int64{rp: {2}}, wantOut: "repost_count=4 (plain 4 + pending 0) counted=2\nset repost_count to 2"},
		{name: "pending shard deltas count as stored", cmd: "recount-likes", f: &fakeEngagementCounts{plain: map[posts.EngagementCount]int64{lk: 5}, pending: map[posts.EngagementCount]int64{lk: 2}, likes: 7},
			args: []string{"--post", pid, "--write"}, wantOut: "like_count=7 (plain 5 + pending 2) counted=7\nin step"},
		{name: "missing post", cmd: "recount-reposts", f: &fakeEngagementCounts{missing: true}, args: []string{"--post", pid}, code: 1, wantErr: "not found"},
		{name: "write fails", cmd: "recount-likes", f: &fakeEngagementCounts{plain: map[posts.EngagementCount]int64{lk: 1}, setErr: errors.New("boom")},
			args: []string{"--post", pid, "--write"}, code: 1, wantErr: "boom"},
		{name: "post gone before the write", cmd: "recount-likes", f: &fakeEngagementCounts{plain: map[posts.EngagementCount]int64{lk: 1}, setErr: posts.ErrNotFound},
			args: []string{"--post", pid, "--write"}, code: 1, wantErr: "not found"},
		{name: "bad post id", cmd: "recount-reposts", f: &fakeEngagementCounts{}, args: []string{"--post", "12"}, code: 2, wantErr: "19-digit"},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			var out, errOut bytes.Buffer
			open := func(context.Context, string) (*backends, error) {
				return &backends{engagementDocs: tt.f, engagementCounts: tt.f, close: func() {}}, nil
			}
			args := append([]string{tt.cmd, "--project", "demo-dev"}, tt.args...)
			code := run(context.Background(), args, strings.NewReader(""), &out, &errOut, open, func() time.Time { return time.Unix(0, 0) })
			if code != tt.code {
				t.Fatalf("code = %d, want %d (out %q, err %q)", code, tt.code, out.String(), errOut.String())
			}
			if tt.wantOut != "" && !strings.Contains(out.String(), tt.wantOut) {
				t.Fatalf("out = %q, want %q", out.String(), tt.wantOut)
			}
			if tt.wantErr != "" && !strings.Contains(errOut.String(), tt.wantErr) {
				t.Fatalf("err = %q, want %q", errOut.String(), tt.wantErr)
			}
			if len(tt.f.set) != len(tt.wantSet) {
				t.Fatalf("set = %v, want %v", tt.f.set, tt.wantSet)
			}
			for w, want := range tt.wantSet {
				if got := tt.f.set[w]; len(got) != len(want) || got[0] != want[0] {
					t.Fatalf("set[%d] = %v, want %v", w, got, want)
				}
			}
		})
	}
}
