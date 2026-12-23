package messaging

import (
	"bytes"
	"cmp"
	"context"
	"fmt"
	"slices"
	"strings"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/internal/keys"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

type fakeArchives struct {
	of map[string]map[string]ArchiveDoc
}

func (f *fakeArchives) ListArchives(_ context.Context, uid string) ([]ArchiveRow, error) {
	var out []ArchiveRow
	for id, d := range f.of[uid] {
		out = append(out, ArchiveRow{ID: id, ArchiveDoc: d})
	}
	slices.SortFunc(out, func(a, b ArchiveRow) int { return cmp.Compare(b.CreatedAt.UnixNano(), a.CreatedAt.UnixNano()) })
	return out, nil
}

func (f *fakeArchives) PutArchive(_ context.Context, uid, id string, d ArchiveDoc) error {
	if f.of[uid] == nil {
		f.of[uid] = map[string]ArchiveDoc{}
	}
	f.of[uid][id] = d
	return nil
}

func (f *fakeArchives) DeleteArchive(_ context.Context, uid, id string) error {
	delete(f.of[uid], id)
	return nil
}

func archiveRig(t *testing.T, mode flags.Mode) (*groupRig, *fakeChatMedia, *fakeArchives) {
	t.Helper()
	r := newGroupRig(t, flags.Spec{Name: FlagName, Mode: flags.On}, flags.Spec{Name: keys.FlagName, Mode: flags.On},
		flags.Spec{Name: HistoryTransferFlagName, Mode: mode}, flags.Spec{Name: EncryptedBackupFlagName, Mode: mode})
	store, repo := &fakeChatMedia{}, &fakeArchives{of: map[string]map[string]ArchiveDoc{}}
	r.svc.d.ChatMedia, r.svc.d.Archives = store, repo
	return r, store, repo
}

func archiveID(n int) string { return fmt.Sprintf("%032x", n) }

func offer(n int) *messagingv1.OfferArchiveRequest {
	return &messagingv1.OfferArchiveRequest{
		ArchiveId: archiveID(n), SenderDeviceId: devOf(alice, 1), TargetDeviceId: devOf(alice, 2),
		Welcome: []byte("welcome"), Header: []byte("header"), Files: 2,
	}
}

func (r *groupRig) archives(t *testing.T, device string) []string {
	t.Helper()
	resp, err := r.svc.ListArchives(context.Background(), alice, &messagingv1.ListArchivesRequest{DeviceId: device})
	if err != nil {
		t.Fatalf("ListArchives: %v", err)
	}
	var out []string
	for _, a := range resp.GetArchives() {
		out = append(out, a.GetArchiveId())
	}
	return out
}

func TestArchive_FromOneDeviceToTheOther(t *testing.T) {
	r, store, _ := archiveRig(t, flags.On)
	up, err := r.svc.CreateArchiveUpload(verifiedCtx(), alice, &messagingv1.CreateArchiveUploadRequest{ArchiveId: archiveID(1), File: 1, SizeBytes: 100, ContentMd5: emptyMD5})
	if err != nil || !strings.HasPrefix(up.GetUploadUrl(), "https://put/"+archivePrefix) {
		t.Fatalf("CreateArchiveUpload = %v, %v", up, err)
	}
	if strings.Contains(up.GetUploadUrl(), alice) {
		t.Fatal("the object names the account")
	}
	if _, err := r.svc.OfferArchive(verifiedCtx(), alice, offer(1)); err != nil {
		t.Fatalf("OfferArchive: %v", err)
	}
	if got := r.archives(t, devOf(alice, 2)); !slices.Equal(got, []string{archiveID(1)}) {
		t.Fatalf("the target sees %v", got)
	}
	if got := r.archives(t, devOf(alice, 1)); len(got) != 0 {
		t.Fatalf("the sender sees %v", got)
	}
	get := func(uid, device string, file uint32) error {
		_, err := r.svc.GetArchiveDownload(context.Background(), uid, &messagingv1.GetArchiveDownloadRequest{ArchiveId: archiveID(1), DeviceId: device, File: file})
		return err
	}
	if err := get(alice, devOf(alice, 2), 1); err != nil {
		t.Fatalf("GetArchiveDownload: %v", err)
	}
	if "https://put/"+store.gets[0] != up.GetUploadUrl() {
		t.Fatalf("downloads %q, uploaded %q", store.gets[0], up.GetUploadUrl())
	}
	wantAPICode(t, get(alice, devOf(alice, 2), 2), connect.CodeNotFound)
	wantAPICode(t, get(alice, devOf(alice, 1), 0), connect.CodeNotFound)
	wantValidation(t, get(bob, devOf(alice, 2), 0), "device_id")
	wantAPICode(t, get(bob, devOf(bob, 2), 0), connect.CodeNotFound)

	if _, err := r.svc.DeleteArchive(verifiedCtx(), alice, &messagingv1.DeleteArchiveRequest{ArchiveId: archiveID(1)}); err != nil {
		t.Fatalf("DeleteArchive: %v", err)
	}
	if len(store.deleted) != 2 || len(r.archives(t, devOf(alice, 2))) != 0 {
		t.Fatalf("left after the delete: %v deleted", store.deleted)
	}
	wantAPICode(t, get(alice, devOf(alice, 2), 0), connect.CodeNotFound)
}

// Removing either device ends the transfer at once, wherever it is.
func TestArchive_ARemovedDeviceEndsIt(t *testing.T) {
	for _, gone := range []int{1, 2} {
		r, _, _ := archiveRig(t, flags.On)
		if _, err := r.svc.OfferArchive(verifiedCtx(), alice, offer(1)); err != nil {
			t.Fatal(err)
		}
		r.devices.active[alice] = []string{devOf(alice, 3-gone)}
		_, err := r.svc.GetArchiveDownload(context.Background(), alice, &messagingv1.GetArchiveDownloadRequest{ArchiveId: archiveID(1), DeviceId: devOf(alice, 2)})
		if gone == 1 {
			wantAPICode(t, err, connect.CodeNotFound)
		} else {
			wantValidation(t, err, "device_id")
		}
		_, err = r.svc.OfferArchive(verifiedCtx(), alice, offer(2))
		wantValidation(t, err, map[int]string{1: "sender_device_id", 2: "target_device_id"}[gone])
	}
}

func TestArchive_RefusesWhatIsNoOffer(t *testing.T) {
	r, _, _ := archiveRig(t, flags.On)
	for field, change := range map[string]func(*messagingv1.OfferArchiveRequest){
		"archive_id":       func(q *messagingv1.OfferArchiveRequest) { q.ArchiveId = "../x" },
		"sender_device_id": func(q *messagingv1.OfferArchiveRequest) { q.SenderDeviceId = devOf(bob, 1) },
		"target_device_id": func(q *messagingv1.OfferArchiveRequest) { q.TargetDeviceId = q.SenderDeviceId },
		"welcome": func(q *messagingv1.OfferArchiveRequest) {
			q.Welcome = bytes.Repeat([]byte("w"), maxArchiveWelcomeBytes+1)
		},
		"header": func(q *messagingv1.OfferArchiveRequest) { q.Header = nil },
		"files":  func(q *messagingv1.OfferArchiveRequest) { q.Files = MaxArchiveFiles + 1 },
	} {
		q := offer(1)
		change(q)
		_, err := r.svc.OfferArchive(verifiedCtx(), alice, q)
		wantValidation(t, err, field)
	}
	q := offer(1)
	q.TargetDeviceId = devOf(bob, 1)
	_, err := r.svc.OfferArchive(verifiedCtx(), alice, q)
	wantValidation(t, err, "target_device_id")
	for field, u := range map[string]*messagingv1.CreateArchiveUploadRequest{
		"file":        {ArchiveId: archiveID(1), File: MaxArchiveFiles, SizeBytes: 1, ContentMd5: emptyMD5},
		"size_bytes":  {ArchiveId: archiveID(1), SizeBytes: MaxChatFileBytes + 1, ContentMd5: emptyMD5},
		"content_md5": {ArchiveId: archiveID(1), SizeBytes: 1, ContentMd5: "no"},
	} {
		_, err := r.svc.CreateArchiveUpload(verifiedCtx(), alice, u)
		wantValidation(t, err, field)
	}
}

func TestArchive_ExpiresAndMakesRoom(t *testing.T) {
	r, store, _ := archiveRig(t, flags.On)
	for n := 1; n <= maxArchives+1; n++ {
		r.now = r.now.Add(time.Minute)
		if _, err := r.svc.OfferArchive(verifiedCtx(), alice, offer(n)); err != nil {
			t.Fatal(err)
		}
	}
	got := r.archives(t, devOf(alice, 2))
	if len(got) != maxArchives || slices.Contains(got, archiveID(1)) || len(store.deleted) != 2 {
		t.Fatalf("kept %v, deleted %v", got, store.deleted)
	}
	r.now = r.now.Add(ArchiveRetention)
	if got := r.archives(t, devOf(alice, 2)); len(got) != 0 {
		t.Fatalf("past their time: %v", got)
	}
}

func TestArchive_TheFlag(t *testing.T) {
	r, _, _ := archiveRig(t, flags.Off)
	_, err := r.svc.OfferArchive(verifiedCtx(), alice, offer(1))
	if ae := wantReason(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_FEATURE_DISABLED); ae.Metadata["feature"] != HistoryTransferFlagName {
		t.Fatalf("feature = %q", ae.Metadata["feature"])
	}
}

func (r *groupRig) backUp(t *testing.T, n, device int) {
	t.Helper()
	r.now = r.now.Add(time.Minute)
	resp, err := r.svc.PutBackup(verifiedCtx(), alice, &messagingv1.PutBackupRequest{
		ArchiveId: archiveID(n), DeviceId: devOf(alice, device), Header: []byte("sealed"), Files: 2,
	})
	if err != nil {
		t.Fatalf("PutBackup: %v", err)
	}
	if got := resp.GetExpiresAt().AsTime().Sub(r.now); got != BackupRetention {
		t.Fatalf("kept for %v", got)
	}
}

func (r *groupRig) backups(t *testing.T, uid string) []string {
	t.Helper()
	resp, err := r.svc.ListBackups(context.Background(), uid, &messagingv1.ListBackupsRequest{})
	if err != nil {
		t.Fatalf("ListBackups: %v", err)
	}
	var out []string
	for _, b := range resp.GetBackups() {
		out = append(out, b.GetArchiveId())
	}
	return out
}

func getBackup(r *groupRig, uid, device string, n int, backup bool) error {
	_, err := r.svc.GetArchiveDownload(context.Background(), uid, &messagingv1.GetArchiveDownloadRequest{ArchiveId: archiveID(n), DeviceId: device, Backup: backup})
	return err
}

// Each device has one backup: a new device never replaces that of a lost one, which stays when the lost one is removed.
func TestBackup_OnePerDevice(t *testing.T) {
	r, store, _ := archiveRig(t, flags.On)
	r.backUp(t, 1, 1)
	r.backUp(t, 2, 2)
	r.backUp(t, 3, 2)
	if got := r.backups(t, alice); !slices.Equal(got, []string{archiveID(3), archiveID(1)}) {
		t.Fatalf("backups = %v", got)
	}
	if len(store.deleted) != 2 || !strings.HasPrefix(store.deleted[0], backupPrefix) {
		t.Fatalf("deleted %v, want the two files of the replaced one", store.deleted)
	}
	r.devices.active[alice] = []string{devOf(alice, 2)}
	if err := getBackup(r, alice, devOf(alice, 2), 1, true); err != nil {
		t.Fatalf("the backup of a removed device: %v", err)
	}
	// The removed one takes and makes none.
	wantValidation(t, getBackup(r, alice, devOf(alice, 1), 1, true), "device_id")
	_, err := r.svc.PutBackup(verifiedCtx(), alice, &messagingv1.PutBackupRequest{ArchiveId: archiveID(9), DeviceId: devOf(alice, 1), Header: []byte("h"), Files: 1})
	wantValidation(t, err, "device_id")
}

func TestBackup_StaysApartFromOffersAndOtherPeople(t *testing.T) {
	r, store, _ := archiveRig(t, flags.On)
	up, err := r.svc.CreateArchiveUpload(verifiedCtx(), alice, &messagingv1.CreateArchiveUploadRequest{ArchiveId: archiveID(1), SizeBytes: 100, ContentMd5: emptyMD5, Backup: true})
	if err != nil || !strings.HasPrefix(up.GetUploadUrl(), "https://put/"+backupPrefix) {
		t.Fatalf("CreateArchiveUpload = %v, %v", up, err)
	}
	r.backUp(t, 1, 1)
	if _, err := r.svc.OfferArchive(verifiedCtx(), alice, offer(2)); err != nil {
		t.Fatal(err)
	}
	if got := r.archives(t, devOf(alice, 2)); !slices.Equal(got, []string{archiveID(2)}) {
		t.Fatalf("offers = %v", got)
	}
	wantAPICode(t, getBackup(r, alice, devOf(alice, 2), 1, false), connect.CodeNotFound)
	wantAPICode(t, getBackup(r, alice, devOf(alice, 2), 2, true), connect.CodeNotFound)
	wantAPICode(t, getBackup(r, bob, devOf(bob, 1), 1, true), connect.CodeNotFound)
	if got := r.backups(t, bob); len(got) != 0 {
		t.Fatalf("bob sees %v", got)
	}
	// A delete of the other kind leaves it.
	if _, err := r.svc.DeleteArchive(verifiedCtx(), alice, &messagingv1.DeleteArchiveRequest{ArchiveId: archiveID(1)}); err != nil || len(store.deleted) != 0 {
		t.Fatalf("DeleteArchive: %v, deleted %v", err, store.deleted)
	}
	// Six offers push out offers only.
	for n := 10; n < 10+maxArchives; n++ {
		r.now = r.now.Add(time.Minute)
		if _, err := r.svc.OfferArchive(verifiedCtx(), alice, offer(n)); err != nil {
			t.Fatal(err)
		}
	}
	if got := r.backups(t, alice); !slices.Equal(got, []string{archiveID(1)}) {
		t.Fatalf("backups = %v", got)
	}
	r.now = r.now.Add(BackupRetention)
	if got := r.backups(t, alice); len(got) != 0 {
		t.Fatalf("past their time: %v", got)
	}
}

func TestBackup_TheFlag(t *testing.T) {
	r, _, _ := archiveRig(t, flags.Off)
	_, err := r.svc.ListBackups(context.Background(), alice, &messagingv1.ListBackupsRequest{})
	if ae := wantReason(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_FEATURE_DISABLED); ae.Metadata["feature"] != EncryptedBackupFlagName {
		t.Fatalf("feature = %q", ae.Metadata["feature"])
	}
}
