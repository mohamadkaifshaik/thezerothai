package moderation

import (
	"context"
	"errors"
	"reflect"
	"strings"
	"testing"
	"time"

	"google.golang.org/protobuf/encoding/protowire"
	"google.golang.org/protobuf/proto"

	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	moderationv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/moderation/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

func editID(n int) string { return strings.Repeat("0", 31) + string(rune('a'+n)) }

func editPayload(t *testing.T, target, text string) []byte {
	t.Helper()
	b, err := proto.Marshal(&messagingv1.MessageContent{ReportKey: reportKey, Edit: &messagingv1.MessageEdit{TargetMessageId: target, NewText: text}})
	if err != nil {
		t.Fatal(err)
	}
	return b
}

func reportedMsgID(t *testing.T) string {
	t.Helper()
	_, id, ok := ParseMessageTarget(msgInput().TargetID)
	if !ok {
		t.Fatal("bad fixture target")
	}
	return id
}

// The original and every edit are kept, each with its own verdict, in the reporter's order.
func TestReport_EditedMessageKeepsEveryVersion(t *testing.T) {
	t.Parallel()
	for _, group := range []bool{false, true} {
		f := newFixture()
		id := reportedMsgID(t)
		at := f.now.Add(time.Minute)
		l := &fakeLookup{
			msg: ReportedMessage{SenderUID: sender, SenderHandle: "mallory", CreatedAt: f.now, Encrypted: true, Verified: true},
			edits: map[string]ReportedMessage{
				editID(0): {SenderUID: sender, CreatedAt: at, Encrypted: true, Verified: true},
				editID(1): {SenderUID: sender, CreatedAt: at.Add(time.Minute), Encrypted: true},
			},
		}
		in := encInput(contentPayload(t, "first words", ""))
		if group {
			in.TargetType = TargetGroupMessage
		}
		in.MessageEdits = []MessageEditInput{
			{editID(0), editPayload(t, id, "a threat")},
			{editID(1), editPayload(t, id, "never mind")},
			{editID(2), editPayload(t, id, "deleted by its sender since")}, // the server no longer has it
		}
		ctx, info := logger.WithRequestInfo(gctx())
		if _, err := f.msgSvc(l).Report(ctx, reporter, in); err != nil {
			t.Fatal(err)
		}
		ev := f.repo.calls[0].Report.Evidence
		want := []MessageEditEvidence{
			{Text: "a threat", SentAt: at, Verified: true},
			{Text: "never mind", SentAt: at.Add(time.Minute)},
			{Text: "deleted by its sender since"},
		}
		if ev.Text != "first words" || !ev.MessageVerified || !reflect.DeepEqual(ev.MessageEdits, want) {
			t.Errorf("group=%v evidence = %+v", group, ev)
		}
		if l.groupEdits != group {
			t.Errorf("group=%v used the other lookup", group)
		}
		if logged := requestFields(info); strings.Contains(logged, "threat") || strings.Contains(logged, "never mind") {
			t.Errorf("request log carries content: %s", logged)
		}
		p := evidenceToProto(ev)
		if len(p.GetMessageEdits()) != 3 || !p.GetMessageEdits()[0].GetVerified() || p.GetMessageEdits()[1].GetVerified() || p.GetMessageEdits()[2].SentAt != nil ||
			!proto.Equal(p.GetMessageEdits()[0], &moderationv1.CaseMessageEdit{Text: "a threat", Verified: true, SentAt: p.GetMessageEdits()[0].GetSentAt()}) {
			t.Errorf("console evidence = %v", p.GetMessageEdits())
		}
	}
}

// What a sender puts in an edit never refuses the report, and what says nothing about this message is left out.
func TestReport_EditContentNeverRefuses(t *testing.T) {
	t.Parallel()
	id := reportedMsgID(t)
	bytesField := func(b []byte, num protowire.Number, v []byte) []byte {
		return protowire.AppendBytes(protowire.AppendTag(b, num, protowire.BytesType), v)
	}
	// The edit split over two occurrences of its field: a protobuf parser merges them, so the app applied it.
	split := bytesField(bytesField(nil, 6, bytesField(nil, 1, []byte(id))), 6, bytesField(nil, 2, []byte("split\xff")))
	malformed := []byte{0x0a, 0x7f, 'x'}
	verified := ReportedMessage{SenderUID: sender, Encrypted: true, Verified: true}
	unverified := ReportedMessage{SenderUID: sender, Encrypted: true}
	for _, tt := range []struct {
		name    string
		msg     *ReportedMessage
		payload []byte
		want    []MessageEditEvidence
	}{
		{"split field, invalid UTF-8", &verified, split, []MessageEditEvidence{{Text: "split\uFFFD", Verified: true}}},
		{"malformed but committed to", &verified, malformed, []MessageEditEvidence{{Verified: true, Undecodable: true}}},
		{"malformed and not committed to", &unverified, malformed, nil},
		{"no edit in it, committed to", &verified, contentPayload(t, "x", ""), []MessageEditEvidence{{Verified: true, Undecodable: true}}},
		{"an edit of another message", &verified, editPayload(t, editID(9), "x"), nil},
		{"another sender", &ReportedMessage{SenderUID: "u-else", Encrypted: true, Verified: true}, editPayload(t, id, "x"), nil},
		{"the reporter's own", nil, editPayload(t, id, "x"), nil},
	} {
		t.Run(tt.name, func(t *testing.T) {
			t.Parallel()
			f := newFixture()
			l := &fakeLookup{msg: ReportedMessage{SenderUID: sender, Encrypted: true, Verified: true}, edits: map[string]ReportedMessage{}, editErr: ErrOwnMessage}
			if tt.msg != nil {
				l.edits[editID(0)], l.editErr = *tt.msg, nil
			}
			in := encInput(contentPayload(t, "first", ""))
			in.MessageEdits = []MessageEditInput{{editID(0), tt.payload}}
			if _, err := f.msgSvc(l).Report(gctx(), reporter, in); err != nil {
				t.Fatal(err)
			}
			if got := f.repo.calls[0].Report.Evidence.MessageEdits; !reflect.DeepEqual(got, tt.want) {
				t.Errorf("edits = %+v, want %+v", got, tt.want)
			}
		})
	}
}

func TestReport_EditFormatRefusals(t *testing.T) {
	t.Parallel()
	id := reportedMsgID(t)
	ok := editPayload(t, id, "x")
	many := make([]MessageEditInput, MaxMessageEdits+1)
	for i := range many {
		many[i] = MessageEditInput{editID(i % 6), ok}
	}
	for _, tt := range []struct {
		name      string
		edits     []MessageEditInput
		target    TargetType
		plaintext bool
	}{
		{"six edits", many, TargetMessage, false},
		{"the same id twice", []MessageEditInput{{editID(0), ok}, {editID(0), ok}}, TargetMessage, false},
		{"the reported message itself", []MessageEditInput{{id, ok}}, TargetMessage, false},
		{"a malformed id", []MessageEditInput{{"ABC", ok}}, TargetMessage, false},
		{"an empty payload", []MessageEditInput{{editID(0), nil}}, TargetMessage, false},
		{"a payload over the limit", []MessageEditInput{{editID(0), make([]byte, MaxMessagePayloadBytes+1)}}, TargetGroupMessage, false},
		{"a post", []MessageEditInput{{editID(0), ok}}, TargetPost, false},
		{"a plaintext message", []MessageEditInput{{editID(0), ok}}, TargetMessage, true},
	} {
		t.Run(tt.name, func(t *testing.T) {
			t.Parallel()
			f := newFixture()
			l := &fakeLookup{msg: ReportedMessage{SenderUID: sender, Encrypted: !tt.plaintext, Text: "t"}}
			in := encInput(contentPayload(t, "first", ""))
			if tt.plaintext {
				in = msgInput()
			}
			if tt.target == TargetPost {
				in = okInput()
			}
			in.TargetType, in.MessageEdits = tt.target, tt.edits
			_, err := f.msgSvc(l).Report(gctx(), reporter, in)
			var ae *apierr.Error
			if !errors.As(err, &ae) || ae.Metadata["field"] != "message_edits" {
				t.Fatalf("err = %v, want VALIDATION message_edits", err)
			}
			if len(f.repo.calls) != 0 {
				t.Error("a refusal wrote a report")
			}
		})
	}
}

// An infrastructure error of an edit's lookup fails the report (it is retried), with the ids redacted.
func TestReport_EditLookupError(t *testing.T) {
	t.Parallel()
	f := newFixture()
	id := reportedMsgID(t)
	l := &fakeLookup{msg: ReportedMessage{SenderUID: sender, Encrypted: true}, editErr: errors.New("read " + editID(0) + " failed")}
	in := encInput(contentPayload(t, "first", ""))
	in.MessageEdits = []MessageEditInput{{editID(0), editPayload(t, id, "x")}}
	_, err := f.msgSvc(l).Report(context.WithoutCancel(gctx()), reporter, in)
	if err == nil || strings.Contains(err.Error(), editID(0)) || len(f.repo.calls) != 0 {
		t.Fatalf("err = %v, writes = %d", err, len(f.repo.calls))
	}
}
