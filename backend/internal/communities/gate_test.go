package communities

import (
	"context"
	"errors"
	"sync"
	"testing"
	"time"

	"cloud.google.com/go/firestore"
	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ratelimit"
)

type gateReader struct {
	c   Community
	err error
}

func (g gateReader) Get(context.Context, string) (Community, error) { return g.c, g.err }
func (gateReader) Role(context.Context, string, string) (Role, error) {
	return RoleNone, nil
}
func (gateReader) Memberships(context.Context, string) (Memberships, error) {
	return Memberships{}, nil
}

// gateMembers is a TxMemberReader; mu guards state because tests may call it from several goroutines under -race.
type gateMembers struct {
	mu       sync.Mutex
	state    MemberState
	joinedAt time.Time
	err      error
	calls    int
}

func (m *gateMembers) MemberSinceInTx(context.Context, *firestore.Transaction, string, string) (MemberState, time.Time, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.calls++
	return m.state, m.joinedAt, m.err
}

func wantErr(t *testing.T, err error, code connect.Code, reason commonv1.ErrorReason, meta, val string) {
	t.Helper()
	var ae *apierr.Error
	if !errors.As(err, &ae) || ae.Code != code || ae.Reason != reason {
		t.Fatalf("err = %v, want %v / %v", err, code, reason)
	}
	if meta != "" && ae.Metadata[meta] != val {
		t.Fatalf("metadata[%s] = %q, want %q", meta, ae.Metadata[meta], val)
	}
}

func TestPostGate_Admit(t *testing.T) {
	t.Parallel()
	tests := []struct {
		name     string
		r        gateReader
		wantName string
		wantFn   func(t *testing.T, err error)
	}{
		{"active", gateReader{c: Community{Name: "Go", Status: StatusActive}}, "Go", nil},
		{"missing", gateReader{err: ErrNotFound}, "", func(t *testing.T, err error) {
			wantErr(t, err, connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "", "")
		}},
		{"suspended is the same not found", gateReader{c: Community{Status: StatusSuspended}}, "", func(t *testing.T, err error) {
			wantErr(t, err, connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "", "")
			if err.Error() != NotFoundError().Error() {
				t.Fatalf("suspended message differs from missing: %v", err)
			}
		}},
		{"archived", gateReader{c: Community{Status: StatusArchived}}, "", func(t *testing.T, err error) {
			wantErr(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_COMMUNITY_STATE, "reason", "community_archived")
		}},
		{"read error is internal, not a refusal", gateReader{err: errors.New("boom")}, "", func(t *testing.T, err error) {
			var ae *apierr.Error
			if err == nil || errors.As(err, &ae) {
				t.Fatalf("err = %v, want a plain wrapped error", err)
			}
		}},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			t.Parallel()
			name, _, err := NewPostGate(tt.r, &gateMembers{}, nil).Admit(context.Background(), testCID)
			if tt.wantFn == nil {
				if err != nil || name != tt.wantName {
					t.Fatalf("name=%q err=%v", name, err)
				}
				return
			}
			tt.wantFn(t, err)
		})
	}
}

func TestPostGate_CheckMember(t *testing.T) {
	t.Parallel()
	tests := []struct {
		name  string
		state MemberState
		fn    func(t *testing.T, err error)
	}{
		{"joined", MemberJoined, func(t *testing.T, err error) {
			if err != nil {
				t.Fatal(err)
			}
		}},
		{"banned", MemberBanned, func(t *testing.T, err error) {
			wantErr(t, err, connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_FORBIDDEN, "reason", "banned")
		}},
		{"no member doc", MemberNone, func(t *testing.T, err error) {
			wantErr(t, err, connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_FORBIDDEN, "reason", "not_member")
		}},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			t.Parallel()
			m := &gateMembers{state: tt.state}
			hold, err := NewPostGate(gateReader{}, m, nil).CheckMember(context.Background(), nil, testCID, "u1")
			if hold {
				t.Fatal("hold with post approval off")
			}
			tt.fn(t, err)
			if m.calls != 1 {
				t.Fatalf("member reads = %d, want 1", m.calls)
			}
		})
	}
	t.Run("read error passes through", func(t *testing.T) {
		t.Parallel()
		boom := errors.New("boom")
		_, err := NewPostGate(gateReader{}, &gateMembers{err: boom}, nil).CheckMember(context.Background(), nil, testCID, "u1")
		if !errors.Is(err, boom) {
			t.Fatalf("err = %v", err)
		}
	})
}

// TestPostGate_AllowPost: the cap is keyed uid|cid, so one user's other community and another user are untouched.
func TestPostGate_AllowPost(t *testing.T) {
	t.Parallel()
	g := NewPostGate(gateReader{}, &gateMembers{}, ratelimit.NewDailyCap(2))
	ctx := context.Background()
	for i := 0; i < 2; i++ {
		if err := g.AllowPost(ctx, "u1", testCID); err != nil {
			t.Fatalf("call %d: %v", i, err)
		}
	}
	wantErr(t, g.AllowPost(ctx, "u1", testCID), connect.CodeResourceExhausted, commonv1.ErrorReason_ERROR_REASON_RATE_LIMITED, "limit", LimitPostsPerCommunityDaily)
	if err := g.AllowPost(ctx, "u1", "9999999999999999999"); err != nil {
		t.Fatalf("another community: %v", err)
	}
	if err := g.AllowPost(ctx, "u2", testCID); err != nil {
		t.Fatalf("another user: %v", err)
	}
	if err := NewPostGate(gateReader{}, &gateMembers{}, nil).AllowPost(ctx, "u1", testCID); err != nil {
		t.Fatalf("nil cap: %v", err)
	}
}

// The members-only reply rule over the real service (its 60 s member cache) and over a Reader that cannot answer a member lookup alone.
func TestPostGate_CanReply(t *testing.T) {
	t.Parallel()
	tests := []struct {
		name       string
		status     Status
		member     MemberState
		wantReason string // "" = allowed
		wantState  bool
	}{
		{"joined member", StatusActive, MemberJoined, "", false},
		{"non-member", StatusActive, MemberNone, "not_member", false},
		{"banned looks like a non-member", StatusActive, MemberBanned, "not_member", false},
		{"archived", StatusArchived, MemberJoined, "", true},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			t.Parallel()
			f := newFixture()
			f.seed(Community{ID: testCID, Name: "Go", Status: tt.status})
			f.repo.members[testCID+"|u1"] = tt.member
			g := NewPostGate(f.svc, &gateMembers{}, nil)
			err := g.CanReply(context.Background(), "u1", testCID)
			switch {
			case tt.wantState:
				wantErr(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_COMMUNITY_STATE, "reason", "community_archived")
			case tt.wantReason != "":
				wantErr(t, err, connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_FORBIDDEN, "reason", tt.wantReason)
			case err != nil:
				t.Fatal(err)
			}
			// Warm: the answer comes from the service caches, so neither the community nor the member doc is fetched again.
			fetched := f.repo.gets + f.repo.memberGet
			if err2 := g.CanReply(context.Background(), "u1", testCID); (err2 == nil) != (err == nil) {
				t.Fatalf("warm answer differs: %v vs %v", err2, err)
			}
			if got := f.repo.gets + f.repo.memberGet; got != fetched {
				t.Fatalf("warm CanReply fetched %d more document(s)", got-fetched)
			}
		})
	}
	t.Run("missing and suspended are the one not found", func(t *testing.T) {
		t.Parallel()
		f := newFixture()
		f.seed(Community{ID: testCID, Status: StatusSuspended})
		g := NewPostGate(f.svc, &gateMembers{}, nil)
		wantErr(t, g.CanReply(context.Background(), "u1", testCID), connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "", "")
		wantErr(t, g.CanReply(context.Background(), "u1", "1000000000000000099"), connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "", "")
	})
}

func TestPostGate_IsMember(t *testing.T) {
	t.Parallel()
	f := newFixture()
	f.seed(Community{ID: testCID, Name: "Go", OwnerID: ownerUID})
	f.repo.members[testCID+"|u1"] = MemberJoined
	f.repo.members[testCID+"|u2"] = MemberBanned
	g := NewPostGate(f.svc, &gateMembers{}, nil)
	for uid, want := range map[string]bool{"u1": true, "u2": false, "u3": false} {
		got, err := g.IsMember(context.Background(), uid, testCID)
		if err != nil || got != want {
			t.Fatalf("%s: member=%v err=%v, want %v", uid, got, err, want)
		}
	}
	// cold: each viewer cost one member doc fetch and the community document was never loaded
	if f.repo.memberGet != 3 || f.repo.gets != 0 {
		t.Fatalf("cold: member doc fetches = %d, community gets = %d, want 3 and 0", f.repo.memberGet, f.repo.gets)
	}
	// warm, and the community document was never read.
	memberDocs := f.repo.memberGet
	if ok, _ := g.IsMember(context.Background(), "u1", testCID); !ok || f.repo.gets != 0 || f.repo.memberGet != memberDocs {
		t.Fatalf("warm: ok=%v community gets=%d member doc gets +%d", ok, f.repo.gets, f.repo.memberGet-memberDocs)
	}
	t.Run("a Reader without member lookup falls back to Role", func(t *testing.T) {
		t.Parallel()
		ok, err := NewPostGate(roleReader{role: RoleModerator}, &gateMembers{}, nil).IsMember(context.Background(), "u", testCID)
		if err != nil || !ok {
			t.Fatalf("moderator: %v %v", ok, err)
		}
		ok, _ = NewPostGate(roleReader{role: RoleBanned}, &gateMembers{}, nil).IsMember(context.Background(), "u", testCID)
		if ok {
			t.Fatal("banned counted as a member")
		}
		if _, err = NewPostGate(roleReader{err: errors.New("boom")}, &gateMembers{}, nil).IsMember(context.Background(), "u", testCID); err == nil {
			t.Fatal("a read failure must be an error, not a refusal")
		}
	})
}

type roleReader struct {
	gateReader
	role Role
	err  error
}

func (r roleReader) Role(context.Context, string, string) (Role, error) { return r.role, r.err }

// TestPostGate_CheckMemberHold: post approval holds a plain member's post per the setting; the owner and moderators never wait; a new
// member is one who joined less than NewMemberWindow ago (an unknown join time counts as new).
func TestPostGate_CheckMemberHold(t *testing.T) {
	t.Parallel()
	now := time.Now()
	old, recent := now.Add(-NewMemberWindow-time.Hour), now.Add(-time.Hour)
	for _, tt := range []struct {
		name     string
		mode     PostApproval
		uid      string
		joinedAt time.Time
		want     bool
	}{
		{"off", PostApprovalOff, "u1", recent, false},
		{"all holds an old member", PostApprovalAll, "u1", old, true},
		{"all never holds the owner", PostApprovalAll, "owner", recent, false},
		{"all never holds a moderator", PostApprovalAll, "mod", recent, false},
		{"new members holds a recent joiner", PostApprovalNewMembers, "u1", recent, true},
		{"new members passes an old member", PostApprovalNewMembers, "u1", old, false},
		{"new members holds an unknown join time", PostApprovalNewMembers, "u1", time.Time{}, true},
	} {
		t.Run(tt.name, func(t *testing.T) {
			t.Parallel()
			c := Community{ID: testCID, OwnerID: "owner", ModeratorIDs: []string{"mod"}, Status: StatusActive, PostApproval: tt.mode}
			g := NewPostGate(gateReader{c: c}, &gateMembers{state: MemberJoined, joinedAt: tt.joinedAt}, nil)
			g.now = func() time.Time { return now }
			hold, err := g.CheckMember(context.Background(), nil, testCID, tt.uid)
			if err != nil || hold != tt.want {
				t.Fatalf("hold=%v err=%v, want %v", hold, err, tt.want)
			}
		})
	}
}
