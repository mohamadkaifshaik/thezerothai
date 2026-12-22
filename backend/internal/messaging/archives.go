package messaging

// Message archives (messages plan P3.1): one device of the caller hands the messages it holds to another one. The app
// encrypts them; this service signs URLs for the files, keeps the offer (a Welcome and one application message of an MLS
// group of the two devices) and checks at every step that both devices are still active ones of the caller. It never sees
// a key or a message. The files' objects are deleted with the offer, and by the bucket's 30-day lifecycle rule otherwise.

import (
	"context"
	"encoding/base64"
	"errors"
	"fmt"
	"slices"
	"strconv"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/protobuf/types/known/timestamppb"

	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/internal/keys"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// HistoryTransferFlagName is the wire name of FEATURE_HISTORY_TRANSFER (checked after FlagName).
const HistoryTransferFlagName = "history_transfer"

const (
	// MaxArchiveFiles bounds an archive: 64 files of MaxChatFileBytes. The daily limit of large uploads is lower.
	MaxArchiveFiles        = 64
	maxArchiveWelcomeBytes = 16 * 1024
	maxArchiveHeaderBytes  = MaxCiphertextBytes
	// maxArchives is how many offers one account keeps.
	maxArchives = 5
	// ArchiveRetention is how long an offer is there to be taken.
	ArchiveRetention = 7 * 24 * time.Hour

	archivesCollection = "messageArchives"
	archivePrefix      = "archives/"

	kindArchiveUpload   = "archive_upload"
	kindArchiveOffer    = "archive_offer"
	kindArchiveList     = "archive_list"
	kindArchiveDownload = "archive_download"
	kindArchiveDelete   = "archive_delete"
)

// ArchiveDoc is users/{uid}/messageArchives/{archiveId}: an offer. Its files are objects under archiveObject.
type ArchiveDoc struct {
	Sender    string    `firestore:"sender"`
	Target    string    `firestore:"target"`
	Welcome   []byte    `firestore:"welcome"`
	Header    []byte    `firestore:"header"`
	Files     int64     `firestore:"files"`
	CreatedAt time.Time `firestore:"createdAt"`
	ExpireAt  time.Time `firestore:"expireAt"`
}

// ArchiveRow is an offer with its id.
type ArchiveRow struct {
	ID string
	ArchiveDoc
}

// ArchiveRepo keeps the offers of an account.
type ArchiveRepo interface {
	// ListArchives is every offer of uid, newest first (at most maxArchives and what a race adds).
	ListArchives(ctx context.Context, uid string) ([]ArchiveRow, error)
	PutArchive(ctx context.Context, uid, id string, d ArchiveDoc) error
	DeleteArchive(ctx context.Context, uid, id string) error
}

var errArchivesNotConfigured = errors.New("messaging: message archives are not configured")

// archiveObject names one file. The account is in it only as a hash.
func archiveObject(uid, id string, file uint32) string {
	return archivePrefix + keyDigest(uid, "MessageArchive", id) + "/" + strconv.FormatUint(uint64(file), 10)
}

// archiveGate: "messaging" then "history_transfer", per caller; the configuration; then the id's form.
func (s *service) archiveGate(ctx context.Context, uid, kind, id string) error {
	if err := s.guard(ctx, uid, perCaller); err != nil {
		return err
	}
	if err := s.guardClassFlag(ctx, uid, perCaller, HistoryTransferFlagName); err != nil {
		return err
	}
	logger.SetRequestField(ctx, fieldKind, kind)
	if s.d.Archives == nil || s.d.ChatMedia == nil || s.d.Devices == nil {
		return errArchivesNotConfigured
	}
	if !ValidID(id) {
		return apierr.Validation("archive_id", "archive_id must be 32 lower-case hex characters")
	}
	return nil
}

// CreateArchiveUpload implements the RPC.
func (s *service) CreateArchiveUpload(ctx context.Context, uid string, req *messagingv1.CreateArchiveUploadRequest) (*messagingv1.CreateArchiveUploadResponse, error) {
	if err := s.archiveGate(ctx, uid, kindArchiveUpload, req.GetArchiveId()); err != nil {
		return nil, err
	}
	if err := authn.RequireVerifiedEmail(ctx, s.d.AllowAnonymous, "sending your messages to another device"); err != nil {
		return nil, err
	}
	if req.GetFile() >= MaxArchiveFiles {
		return nil, apierr.Validation("file", "file must be 0-63")
	}
	size := req.GetSizeBytes()
	if size < 1 || size > MaxChatFileBytes {
		return nil, apierr.Validation("size_bytes", "size_bytes must be 1-26215100")
	}
	if md5, err := base64.StdEncoding.DecodeString(req.GetContentMd5()); err != nil || len(md5) != 16 {
		return nil, apierr.Validation("content_md5", "content_md5 must be the base64 MD5 of the ciphertext")
	}
	if !s.chatFiles.AllowN(uid, (size+1<<20-1)>>20) {
		return nil, s.chatFiles.ExceededError(ctx, limitChatFilesDaily)
	}
	url, headers, err := s.d.ChatMedia.SignedPutURL(ctx, archiveObject(uid, req.GetArchiveId(), req.GetFile()), chatMediaContentType, req.GetContentMd5(), size, ChatMediaURLTTL, s.d.Now())
	if err != nil {
		return nil, s.failure(ctx, kindArchiveUpload, uid, "", err)
	}
	return &messagingv1.CreateArchiveUploadResponse{UploadUrl: url, UploadHeaders: headers}, nil
}

// OfferArchive implements the RPC.
func (s *service) OfferArchive(ctx context.Context, uid string, req *messagingv1.OfferArchiveRequest) (*messagingv1.OfferArchiveResponse, error) {
	if err := s.archiveGate(ctx, uid, kindArchiveOffer, req.GetArchiveId()); err != nil {
		return nil, err
	}
	if err := authn.RequireVerifiedEmail(ctx, s.d.AllowAnonymous, "sending your messages to another device"); err != nil {
		return nil, err
	}
	switch {
	case !keys.ValidDeviceID(req.GetSenderDeviceId()):
		return nil, apierr.Validation("sender_device_id", "sender_device_id must be one of your encryption devices")
	case !keys.ValidDeviceID(req.GetTargetDeviceId()) || req.GetTargetDeviceId() == req.GetSenderDeviceId():
		return nil, apierr.Validation("target_device_id", "target_device_id must be another one of your encryption devices")
	case len(req.GetWelcome()) < 1 || len(req.GetWelcome()) > maxArchiveWelcomeBytes:
		return nil, apierr.Validation("welcome", "welcome must be 1-16384 bytes")
	case len(req.GetHeader()) < 1 || len(req.GetHeader()) > maxArchiveHeaderBytes:
		return nil, apierr.Validation("header", "header must be 1-8192 bytes")
	case req.GetFiles() < 1 || req.GetFiles() > MaxArchiveFiles:
		return nil, apierr.Validation("files", "files must be 1-64")
	}
	active, err := s.d.Devices.ActiveDeviceIDs(ctx, uid)
	if err != nil {
		return nil, s.failure(ctx, kindArchiveOffer, uid, "", err)
	}
	if !slices.Contains(active, req.GetSenderDeviceId()) {
		return nil, apierr.Validation("sender_device_id", "sender_device_id must be an active encryption device of yours")
	}
	if !slices.Contains(active, req.GetTargetDeviceId()) {
		return nil, apierr.Validation("target_device_id", "target_device_id must be an active encryption device of yours")
	}
	now := s.d.Now()
	if err := s.d.Archives.PutArchive(ctx, uid, req.GetArchiveId(), ArchiveDoc{
		Sender: req.GetSenderDeviceId(), Target: req.GetTargetDeviceId(), Welcome: req.GetWelcome(), Header: req.GetHeader(),
		Files: int64(req.GetFiles()), CreatedAt: now, ExpireAt: now.Add(ArchiveRetention),
	}); err != nil {
		return nil, s.failure(ctx, kindArchiveOffer, uid, "", err)
	}
	// The oldest make room. Best effort: they expire anyway.
	if rows, err := s.d.Archives.ListArchives(ctx, uid); err == nil {
		for _, old := range rows[min(len(rows), maxArchives):] {
			if err := s.dropArchive(ctx, uid, old); err != nil {
				s.d.Log.WarnContext(ctx, "messaging_archive_left", "error", redactErr(err, uid).Error())
				break
			}
		}
	}
	return &messagingv1.OfferArchiveResponse{}, nil
}

// archivesFor is the caller's live offers to one of their active devices, from another one that is active too.
func (s *service) archivesFor(ctx context.Context, op, uid, device string) ([]ArchiveRow, error) {
	if !keys.ValidDeviceID(device) {
		return nil, deviceIDInvalid()
	}
	active, err := s.d.Devices.ActiveDeviceIDs(ctx, uid)
	if err != nil {
		return nil, s.failure(ctx, op, uid, "", err, device)
	}
	if !slices.Contains(active, device) {
		return nil, deviceIDInvalid()
	}
	rows, err := s.d.Archives.ListArchives(ctx, uid)
	if err != nil {
		return nil, s.failure(ctx, op, uid, "", err, device)
	}
	now := s.d.Now()
	return slices.DeleteFunc(rows, func(r ArchiveRow) bool {
		return r.Target != device || !slices.Contains(active, r.Sender) || !now.Before(r.ExpireAt)
	}), nil
}

// ListArchives implements the RPC.
func (s *service) ListArchives(ctx context.Context, uid string, req *messagingv1.ListArchivesRequest) (*messagingv1.ListArchivesResponse, error) {
	if err := s.archiveGate(ctx, uid, kindArchiveList, noArchiveID); err != nil {
		return nil, err
	}
	rows, err := s.archivesFor(ctx, kindArchiveList, uid, req.GetDeviceId())
	if err != nil {
		return nil, err
	}
	out := &messagingv1.ListArchivesResponse{}
	for _, r := range rows {
		out.Archives = append(out.Archives, &messagingv1.Archive{
			ArchiveId: r.ID, SenderDeviceId: r.Sender, Welcome: r.Welcome, Header: r.Header,
			Files:     uint32(min(max(r.Files, 0), MaxArchiveFiles)), //nolint:gosec // G115: 0-64
			CreatedAt: timestamppb.New(r.CreatedAt), ExpiresAt: timestamppb.New(r.ExpireAt),
		})
	}
	return out, nil
}

// noArchiveID passes archiveGate for a call that names no archive.
const noArchiveID = "00000000000000000000000000000000"

// GetArchiveDownload implements the RPC.
func (s *service) GetArchiveDownload(ctx context.Context, uid string, req *messagingv1.GetArchiveDownloadRequest) (*messagingv1.GetArchiveDownloadResponse, error) {
	if err := s.archiveGate(ctx, uid, kindArchiveDownload, req.GetArchiveId()); err != nil {
		return nil, err
	}
	rows, err := s.archivesFor(ctx, kindArchiveDownload, uid, req.GetDeviceId())
	if err != nil {
		return nil, err
	}
	i := slices.IndexFunc(rows, func(r ArchiveRow) bool { return r.ID == req.GetArchiveId() })
	if i < 0 || int64(req.GetFile()) >= rows[i].Files {
		return nil, notFound()
	}
	url, err := s.d.ChatMedia.SignedMediaURL(ctx, archiveObject(uid, req.GetArchiveId(), req.GetFile()), ChatMediaURLTTL)
	if err != nil {
		return nil, s.failure(ctx, kindArchiveDownload, uid, "", err)
	}
	return &messagingv1.GetArchiveDownloadResponse{Url: url}, nil
}

// DeleteArchive implements the RPC. Any device of the caller may: it only takes something away.
func (s *service) DeleteArchive(ctx context.Context, uid string, req *messagingv1.DeleteArchiveRequest) (*messagingv1.DeleteArchiveResponse, error) {
	if err := s.archiveGate(ctx, uid, kindArchiveDelete, req.GetArchiveId()); err != nil {
		return nil, err
	}
	rows, err := s.d.Archives.ListArchives(ctx, uid)
	if err != nil {
		return nil, s.failure(ctx, kindArchiveDelete, uid, "", err)
	}
	for _, r := range rows {
		if r.ID != req.GetArchiveId() {
			continue
		}
		if err := s.dropArchive(ctx, uid, r); err != nil {
			return nil, s.failure(ctx, kindArchiveDelete, uid, "", err)
		}
	}
	return &messagingv1.DeleteArchiveResponse{}, nil
}

// dropArchive deletes an offer first (the key is in it), then its files as far as that works: the bucket's lifecycle rule
// takes what is left.
func (s *service) dropArchive(ctx context.Context, uid string, r ArchiveRow) error {
	if err := s.d.Archives.DeleteArchive(ctx, uid, r.ID); err != nil {
		return err
	}
	for f := range uint32(min(max(r.Files, 0), MaxArchiveFiles)) { //nolint:gosec // G115: 0-64
		if err := s.d.ChatMedia.Delete(ctx, archiveObject(uid, r.ID, f)); err != nil {
			s.d.Log.WarnContext(ctx, "messaging_archive_file_left", "error", redactErr(err, uid).Error())
			break
		}
	}
	return nil
}

func (r *FirestoreRepo) archivesOf(uid string) *firestore.CollectionRef {
	return r.client.Collection(usersCollection).Doc(uid).Collection(archivesCollection)
}

// ListArchives implements ArchiveRepo.
func (r *FirestoreRepo) ListArchives(ctx context.Context, uid string) ([]ArchiveRow, error) {
	docs, err := r.archivesOf(uid).OrderBy("createdAt", firestore.Desc).Limit(2 * maxArchives).Documents(ctx).GetAll()
	if err != nil {
		return nil, redactErr(fmt.Errorf("messaging: list archives: %w", err), uid)
	}
	out := make([]ArchiveRow, 0, len(docs))
	for _, d := range docs {
		row := ArchiveRow{ID: d.Ref.ID}
		if err := d.DataTo(&row.ArchiveDoc); err != nil {
			return nil, fmt.Errorf("messaging: decode archive: %w", err)
		}
		out = append(out, row)
	}
	return out, nil
}

// PutArchive implements ArchiveRepo.
func (r *FirestoreRepo) PutArchive(ctx context.Context, uid, id string, d ArchiveDoc) error {
	if _, err := r.archivesOf(uid).Doc(id).Set(ctx, d); err != nil {
		return redactErr(fmt.Errorf("messaging: put archive: %w", err), uid)
	}
	return nil
}

// DeleteArchive implements ArchiveRepo.
func (r *FirestoreRepo) DeleteArchive(ctx context.Context, uid, id string) error {
	b := store.NewFirestoreBatch(r.client)
	b.Delete(r.archivesOf(uid).Doc(id))
	if err := b.Commit(ctx); err != nil {
		return redactErr(fmt.Errorf("messaging: delete archive: %w", err), uid)
	}
	return nil
}

var _ ArchiveRepo = (*FirestoreRepo)(nil)
