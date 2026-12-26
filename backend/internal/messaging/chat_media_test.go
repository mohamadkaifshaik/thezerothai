package messaging

import (
	"context"
	"errors"
	"strings"
	"testing"
	"time"

	"connectrpc.com/connect"

	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/internal/keys"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

type fakeChatMedia struct {
	puts, gets []string
	maxBytes   int64
	deleted    []string
}

func (f *fakeChatMedia) SignedPutURL(_ context.Context, object, contentType, md5b64 string, maxBytes int64, _ time.Duration, _ time.Time) (string, map[string]string, error) {
	f.puts = append(f.puts, object)
	f.maxBytes = maxBytes
	return "https://put/" + object, map[string]string{"Content-Type": contentType, "Content-MD5": md5b64}, nil
}

func (f *fakeChatMedia) SignedMediaURL(_ context.Context, object string, _ time.Duration) (string, error) {
	f.gets = append(f.gets, object)
	return "https://get/" + object, nil
}

func (f *fakeChatMedia) Delete(_ context.Context, object string) error {
	f.deleted = append(f.deleted, object)
	return nil
}

const emptyMD5 = "1B2M2Y8AsgTpgAmY7PhCfg=="

func chatMediaRig(t *testing.T, on bool) (*groupRig, *fakeChatMedia) {
	t.Helper()
	mode := flags.Off
	if on {
		mode = flags.On
	}
	r := newGroupRig(t, flags.Spec{Name: FlagName, Mode: flags.On}, flags.Spec{Name: GroupsFlagName, Mode: flags.On},
		flags.Spec{Name: keys.FlagName, Mode: flags.On}, flags.Spec{Name: ChatMediaFlagName, Mode: mode})
	store := &fakeChatMedia{}
	r.svc.d.ChatMedia = store
	return r, store
}

func wantAPICode(t *testing.T, err error, code connect.Code) {
	t.Helper()
	var ae *apierr.Error
	if !errors.As(err, &ae) || ae.Code != code {
		t.Fatalf("err = %v, want %v", err, code)
	}
}

func uploadReq(gid string) *messagingv1.CreateChatMediaUploadRequest {
	return &messagingv1.CreateChatMediaUploadRequest{IdempotencyKey: groupKey(), GroupId: gid, SizeBytes: 1000, ContentMd5: emptyMD5}
}

// A member of an encrypted group gets a create-only PUT bound to its size; a retry answers the same object; any member
// can then get the download URL, a non-member cannot.
func TestChatMedia_GroupUploadAndDownload(t *testing.T) {
	r, store := chatMediaRig(t, true)
	gid := r.createEnc(t, bob).GetId()
	req := uploadReq(gid)
	resp, err := r.svc.CreateChatMediaUpload(verifiedCtx(), alice, req)
	if err != nil {
		t.Fatalf("CreateChatMediaUpload: %v", err)
	}
	if !strings.HasPrefix(resp.GetObjectId(), "g/"+gid+"/") || store.maxBytes != 1000 || store.puts[0] != "chat/"+resp.GetObjectId() {
		t.Fatalf("object %q puts %v max %d", resp.GetObjectId(), store.puts, store.maxBytes)
	}
	if resp.GetUploadHeaders()["Content-MD5"] != emptyMD5 || !resp.GetDeleteAfter().AsTime().Equal(r.now.Add(ChatMediaRetention)) {
		t.Errorf("headers %v delete_after %v", resp.GetUploadHeaders(), resp.GetDeleteAfter().AsTime())
	}
	again, err := r.svc.CreateChatMediaUpload(verifiedCtx(), alice, req)
	if err != nil || again.GetObjectId() != resp.GetObjectId() {
		t.Errorf("retry = %v, %v; want the same object", again.GetObjectId(), err)
	}
	get, err := r.svc.GetChatMediaDownload(verifiedCtx(), bob, &messagingv1.GetChatMediaDownloadRequest{GroupId: gid, ObjectId: resp.GetObjectId()})
	if err != nil || get.GetUrl() != "https://get/chat/"+resp.GetObjectId() {
		t.Fatalf("download = %v, %v", get, err)
	}
	_, err = r.svc.GetChatMediaDownload(verifiedCtx(), gDan, &messagingv1.GetChatMediaDownloadRequest{GroupId: gid, ObjectId: resp.GetObjectId()})
	wantAPICode(t, err, connect.CodeNotFound)
}

// An object id of another chat, or a malformed one, is NOT_FOUND (no URL is signed).
func TestChatMedia_DownloadOtherChatsObject(t *testing.T) {
	r, store := chatMediaRig(t, true)
	gid := r.createEnc(t, bob).GetId()
	other := r.createEnc(t, gCarol).GetId()
	for _, id := range []string{"g/" + other + "/0123456789abcdef0123456789abcdef", "g/" + gid + "/../x", "c/" + gid + "/0123456789abcdef0123456789abcdef"} {
		_, err := r.svc.GetChatMediaDownload(verifiedCtx(), alice, &messagingv1.GetChatMediaDownloadRequest{GroupId: gid, ObjectId: id})
		wantAPICode(t, err, connect.CodeNotFound)
	}
	if len(store.gets) != 0 {
		t.Errorf("signed %v", store.gets)
	}
}

func TestChatMedia_Refusals(t *testing.T) {
	r, store := chatMediaRig(t, true)
	plain := r.create(t, bob).GetId()
	_, err := r.svc.CreateChatMediaUpload(verifiedCtx(), alice, uploadReq(plain))
	wantAPICode(t, err, connect.CodeFailedPrecondition)

	enc := r.createEnc(t, bob).GetId()
	big := uploadReq(enc)
	big.SizeBytes = MaxChatVideoBytes + 1
	_, err = r.svc.CreateChatMediaUpload(verifiedCtx(), alice, big)
	wantAPICode(t, err, connect.CodeInvalidArgument)

	badMD5 := uploadReq(enc)
	badMD5.ContentMd5 = "nope"
	_, err = r.svc.CreateChatMediaUpload(verifiedCtx(), alice, badMD5)
	wantAPICode(t, err, connect.CodeInvalidArgument)

	both := uploadReq(enc)
	both.ConversationId = enc
	_, err = r.svc.CreateChatMediaUpload(verifiedCtx(), alice, both)
	wantAPICode(t, err, connect.CodeInvalidArgument)

	_, err = r.svc.CreateChatMediaUpload(verifiedCtx(), gDan, uploadReq(enc))
	wantAPICode(t, err, connect.CodeNotFound)
	if len(store.puts) != 0 {
		t.Errorf("signed %v", store.puts)
	}
}

func TestChatMedia_FlagOff(t *testing.T) {
	r, store := chatMediaRig(t, false)
	gid := r.createEnc(t, bob).GetId()
	_, err := r.svc.CreateChatMediaUpload(verifiedCtx(), alice, uploadReq(gid))
	wantAPICode(t, err, connect.CodeFailedPrecondition)
	if len(store.puts) != 0 {
		t.Errorf("signed %v", store.puts)
	}
}

// A one-to-one chat: participants of an encrypted conversation only.
func TestChatMedia_Conversation(t *testing.T) {
	r, _ := chatMediaRig(t, true)
	repo := r.svc.d.Repo.(*fakeRepo)
	enc, plain := "0123456789abcdef0123456789abcdef", "fedcba9876543210fedcba9876543210"
	repo.convs[enc] = ConvDoc{Participants: []string{alice, bob}, Encryption: encMLS}
	repo.convs[plain] = ConvDoc{Participants: []string{alice, bob}}
	req := &messagingv1.CreateChatMediaUploadRequest{IdempotencyKey: groupKey(), ConversationId: enc, SizeBytes: 10, ContentMd5: emptyMD5}
	resp, err := r.svc.CreateChatMediaUpload(verifiedCtx(), alice, req)
	if err != nil || !strings.HasPrefix(resp.GetObjectId(), "c/"+enc+"/") {
		t.Fatalf("upload = %v, %v", resp.GetObjectId(), err)
	}
	if _, err := r.svc.GetChatMediaDownload(verifiedCtx(), bob, &messagingv1.GetChatMediaDownloadRequest{ConversationId: enc, ObjectId: resp.GetObjectId()}); err != nil {
		t.Errorf("peer download: %v", err)
	}
	_, err = r.svc.GetChatMediaDownload(verifiedCtx(), gCarol, &messagingv1.GetChatMediaDownloadRequest{ConversationId: enc, ObjectId: resp.GetObjectId()})
	wantAPICode(t, err, connect.CodeNotFound)
	req.ConversationId, req.IdempotencyKey = plain, groupKey()
	_, err = r.svc.CreateChatMediaUpload(verifiedCtx(), alice, req)
	wantAPICode(t, err, connect.CodeFailedPrecondition)
}

// A file of more than one part needs chat_files; the daily volume is per caller, counts what was signed, and a small
// object never touches it.
func TestChatMedia_Files(t *testing.T) {
	r, store := chatMediaRig(t, true)
	gid := r.createEnc(t, bob).GetId()
	file := func(size int64) *messagingv1.CreateChatMediaUploadRequest {
		req := uploadReq(gid)
		req.SizeBytes = size
		return req
	}
	_, err := r.svc.CreateChatMediaUpload(verifiedCtx(), alice, file(MaxChatMediaBytes+1))
	wantAPICode(t, err, connect.CodeFailedPrecondition)
	if _, err := r.svc.CreateChatMediaUpload(verifiedCtx(), alice, file(MaxChatMediaBytes)); err != nil {
		t.Fatalf("one part without chat_files: %v", err)
	}

	r.svc.flags = flags.NewRegistry(flags.Spec{Name: FlagName, Mode: flags.On}, flags.Spec{Name: GroupsFlagName, Mode: flags.On},
		flags.Spec{Name: keys.FlagName, Mode: flags.On}, flags.Spec{Name: ChatMediaFlagName, Mode: flags.On}, flags.Spec{Name: ChatFilesFlagName, Mode: flags.On})
	if _, err := r.svc.CreateChatMediaUpload(verifiedCtx(), alice, file(MaxChatFileBytes)); err != nil || store.maxBytes != MaxChatFileBytes {
		t.Fatalf("largest file: %v, max %d", err, store.maxBytes)
	}
	// More than a file needs chat_video, which also covers what a file may be.
	_, err = r.svc.CreateChatMediaUpload(verifiedCtx(), alice, file(MaxChatFileBytes+1))
	wantAPICode(t, err, connect.CodeFailedPrecondition)
	video := newGroupRig(t, flags.Spec{Name: FlagName, Mode: flags.On}, flags.Spec{Name: GroupsFlagName, Mode: flags.On},
		flags.Spec{Name: keys.FlagName, Mode: flags.On}, flags.Spec{Name: ChatMediaFlagName, Mode: flags.On}, flags.Spec{Name: ChatVideoFlagName, Mode: flags.On})
	video.svc.d.ChatMedia = &fakeChatMedia{}
	vid := video.createEnc(t, bob).GetId()
	for _, size := range []int64{MaxChatMediaBytes + 1, MaxChatVideoBytes} {
		req := file(size)
		req.GroupId = vid
		if _, err := video.svc.CreateChatMediaUpload(verifiedCtx(), alice, req); err != nil {
			t.Errorf("chat_video, %d bytes: %v", size, err)
		}
	}
	// 26 of 1000 MiB are spent; a refused chat spends nothing.
	outside := file(MaxChatFileBytes)
	_, err = r.svc.CreateChatMediaUpload(verifiedCtx(), gDan, outside)
	wantAPICode(t, err, connect.CodeNotFound)
	if spent := r.svc.chatFiles.Spent(gDan); spent != 0 {
		t.Errorf("spent %d on a refused file", spent)
	}
	for i := 0; i < 37; i++ {
		if _, err := r.svc.CreateChatMediaUpload(verifiedCtx(), alice, file(MaxChatFileBytes)); err != nil {
			t.Fatalf("file %d: %v", i, err)
		}
	}
	_, err = r.svc.CreateChatMediaUpload(verifiedCtx(), alice, file(MaxChatFileBytes))
	wantAPICode(t, err, connect.CodeResourceExhausted)
	if _, err := r.svc.CreateChatMediaUpload(verifiedCtx(), alice, uploadReq(gid)); err != nil {
		t.Errorf("a photo after that: %v", err)
	}
	if _, err := r.svc.CreateChatMediaUpload(verifiedCtx(), bob, file(MaxChatFileBytes)); err != nil {
		t.Errorf("another caller: %v", err)
	}
}

// A download is a read: someone the staged rollout has not reached, or has dropped, can still open what they were sent.
func TestChatMedia_DownloadNeedsTheFlagOnlyNotGloballyOff(t *testing.T) {
	r, _ := chatMediaRig(t, true)
	gid := r.createEnc(t, bob).GetId()
	up, err := r.svc.CreateChatMediaUpload(verifiedCtx(), alice, uploadReq(gid))
	if err != nil {
		t.Fatal(err)
	}
	r.svc.flags = flags.NewRegistry(flags.Spec{Name: FlagName, Mode: flags.On}, flags.Spec{Name: GroupsFlagName, Mode: flags.On},
		flags.Spec{Name: keys.FlagName, Mode: flags.On}, flags.Spec{Name: ChatMediaFlagName, Mode: flags.Allowlist, Allowlist: map[string]struct{}{alice: {}}})
	if _, err := r.svc.GetChatMediaDownload(verifiedCtx(), bob, &messagingv1.GetChatMediaDownloadRequest{GroupId: gid, ObjectId: up.GetObjectId()}); err != nil {
		t.Fatalf("bob, off the list, cannot open what alice sent: %v", err)
	}
	if _, err := r.svc.CreateChatMediaUpload(verifiedCtx(), bob, uploadReq(gid)); err == nil {
		t.Fatal("bob, off the list, can upload")
	}
}
