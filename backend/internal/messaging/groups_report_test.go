package messaging

import (
	"bytes"
	"context"
	"errors"
	"strings"
	"testing"
	"time"

	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
)

func TestReportableGroupMessage_Matrix(t *testing.T) {
	t.Parallel()
	r := newGroupRig(t)
	g := r.create(t, bob, gCarol)
	gid := g.GetId()
	fromBob := r.send(t, bob, gid, "buy followers at bit.ly/x").GetId()
	fromAlice := r.send(t, alice, gid, "hi all").GetId()
	unsent := r.send(t, bob, gid, "oops").GetId()
	if _, err := r.svc.UnsendGroupMessage(verifiedCtx(), bob, &messagingv1.UnsendGroupMessageRequest{IdempotencyKey: groupKey(), GroupId: gid, MessageId: unsent}); err != nil {
		t.Fatal(err)
	}
	ctx := context.Background()

	got, err := r.svc.ReportableGroupMessage(ctx, gCarol, gid, fromBob)
	if err != nil || got.SenderUID != bob || got.Text != "buy followers at bit.ly/x" || got.Encrypted || got.SenderHandle == "" {
		t.Fatalf("carol reports bob = %+v %v", got, err)
	}
	unknown := strings.Repeat("a", 32)
	for _, tc := range []struct {
		name, caller, gid, msg string
		want                   error
	}{
		{"own message", alice, gid, fromAlice, ErrOwnMessage},
		{"not a member", gDan, gid, fromBob, ErrNotFound},
		{"unknown group", gCarol, unknown, fromBob, ErrNotFound},
		{"unknown message", gCarol, gid, unknown, ErrNotFound},
		{"unsent", gCarol, gid, unsent, ErrNotFound},
		{"malformed ids", gCarol, "x", fromBob, ErrNotFound},
	} {
		if _, err := r.svc.ReportableGroupMessage(ctx, tc.caller, tc.gid, tc.msg); !errors.Is(err, tc.want) {
			t.Errorf("%s: err = %v, want %v", tc.name, err, tc.want)
		}
	}

	// A system line is not reportable, and neither is a message sent before the caller joined.
	for id, m := range r.groups.msgs[gid] {
		if m.Event != groupEvText {
			if _, err := r.svc.ReportableGroupMessage(ctx, gCarol, gid, id); !errors.Is(err, ErrNotFound) {
				t.Errorf("system line: %v", err)
			}
		}
	}
	grp := r.groups.groups[gid]
	grp.Members = append(grp.Members, gDan)
	grp.JoinedAt[gDan] = r.now.Add(time.Hour)
	r.groups.groups[gid] = grp
	if _, err := r.svc.ReportableGroupMessage(ctx, gDan, gid, fromBob); !errors.Is(err, ErrNotFound) {
		t.Errorf("joined after the message: %v", err)
	}

	// An encrypted message has no server text; its commitment is kept for the verdict while the ciphertext is.
	enc := strings.Repeat("e", 32)
	commit := bytes.Repeat([]byte{7}, CommitmentBytes)
	r.groups.putMsg(gid, enc, GroupMsgDoc{SenderID: bob, Event: groupEvText, CreatedAt: r.now, UpdatedAt: r.now, Ciphertext: []byte{1},
		Commitment: commit, MlsGen: 1, MlsEpoch: 1})
	got, err = r.svc.ReportableGroupMessage(ctx, gCarol, gid, enc)
	if err != nil || !got.Encrypted || got.Text != "" || !bytes.Equal(got.Commitment, commit) {
		t.Fatalf("encrypted = %+v %v", got, err)
	}
	m := r.groups.msgs[gid][enc]
	m.CtRemoved, m.Ciphertext = true, nil
	r.groups.putMsg(gid, enc, m)
	if got, err = r.svc.ReportableGroupMessage(ctx, gCarol, gid, enc); err != nil || got.Commitment != nil {
		t.Fatalf("swept = %+v %v", got, err)
	}
	// A control payload is never reportable.
	ctl := strings.Repeat("f", 32)
	r.groups.putMsg(gid, ctl, GroupMsgDoc{SenderID: bob, Event: groupEvText, CreatedAt: r.now, Control: true, MlsGen: 1, Ciphertext: []byte{1}})
	if _, err := r.svc.ReportableGroupMessage(ctx, gCarol, gid, ctl); !errors.Is(err, ErrNotFound) {
		t.Fatalf("control: %v", err)
	}
	// It is one as the edit of a reported message, by the same rules; an ordinary message is not.
	editCommit := bytes.Repeat([]byte{8}, CommitmentBytes)
	r.groups.putMsg(gid, ctl, GroupMsgDoc{SenderID: bob, Event: groupEvText, CreatedAt: r.now, Control: true, MlsGen: 1, Ciphertext: []byte{1}, Commitment: editCommit})
	if got, err = r.svc.ReportableGroupMessageEdit(ctx, gCarol, gid, ctl); err != nil || got.SenderUID != bob || !got.Encrypted || !bytes.Equal(got.Commitment, editCommit) {
		t.Fatalf("edit = %+v %v", got, err)
	}
	for name, tc := range map[string]struct {
		caller, msg string
		want        error
	}{
		"an ordinary message": {gCarol, enc, ErrNotFound},
		"joined later":        {gDan, ctl, ErrNotFound},
		"own edit":            {bob, ctl, ErrOwnMessage},
	} {
		if _, err := r.svc.ReportableGroupMessageEdit(ctx, tc.caller, gid, tc.msg); !errors.Is(err, tc.want) {
			t.Errorf("edit, %s: err = %v, want %v", name, err, tc.want)
		}
	}
}
