// media_wiring.go composes the media module: the Connect server, the post_delete job, the account
// Eraser/exporter and the library posts and identity consume. Consumer-side adapters live here (the BlockChecker
// pattern): media does not import identity or posts.
package apiserver

import (
	"context"
	"crypto/sha256"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"time"

	"cloud.google.com/go/firestore"

	mediav1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/media/v1/mediav1connect"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1/messagingv1connect"
	"github.com/dzeroth/dzeroth/backend/internal/articles"
	"github.com/dzeroth/dzeroth/backend/internal/communities"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/media"
	"github.com/dzeroth/dzeroth/backend/internal/messaging"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/degraded"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/outbox"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/snowflake"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// mediaModule is everything Build needs from the media composition.
type mediaModule struct {
	delivery *mediaDelivery
	server   *media.Server
	library  *media.Library
	purger   *media.Purger
	jobs     *media.Jobs
	// orphans is the orphan sweep of the daily-maintenance cron (media_orphan_sweep.go).
	orphans *media.OrphanSweeper
}

// mediaProcedures is the DEGRADED_MODE=nomedia block list: every procedure that creates or publishes media, the encrypted
// files of messages, archives and backups included.
func mediaProcedures() degraded.ProcedureSet {
	return degraded.NewProcedureSet(
		mediav1connect.MediaServiceCreateUploadProcedure,
		mediav1connect.MediaServiceFinalizeUploadProcedure,
		mediav1connect.MediaServiceTranscribeVideoAudioProcedure,
		messagingv1connect.MessagingServiceCreateChatMediaUploadProcedure,
		messagingv1connect.MessagingServiceCreateArchiveUploadProcedure,
		messagingv1connect.MessagingServicePutBackupProcedure,
	)
}

// lateAccountDirectory is identity.Directory bound after identity is built: media is constructed first (identity and
// posts consume its library), and media needs the directory only per request. Set once at startup, before
// ListenAndServe, and never again.
type lateAccountDirectory struct{ d identity.Directory }

// directoryAge adapts identity.Directory to media.Directory.
type directoryAge struct{ d *lateAccountDirectory }

func (a directoryAge) AccountCreatedAt(ctx context.Context, uid string) (time.Time, error) {
	if a.d.d == nil {
		return time.Time{}, errors.New("account directory is not wired")
	}
	profiles, err := a.d.d.GetProfiles(ctx, []string{uid})
	if err != nil {
		return time.Time{}, err
	}
	p, ok := profiles[uid]
	if !ok {
		return time.Time{}, errors.New("account has no active profile")
	}
	return p.CreatedAt, nil
}

// postGone adapts the posts repo to media.PostGone: a fresh read that bypasses every cache.
type postGone struct{ repo *posts.FirestoreRepo }

func (p postGone) PostGone(ctx context.Context, postID string) (bool, error) {
	got, err := p.repo.GetAll(ctx, []string{postID})
	if err != nil {
		return false, err
	}
	_, exists := got[postID]
	return !exists, nil
}

// wireMedia builds the media module. Nothing here does I/O: the GCS, Vision and Pub/Sub clients are lazy. users is the
// fresh users/{uid} read the profile_media_retired step checks before it retires an image (identity's repo: the
// PostGone pattern, a job never acts on a message's word alone).
func wireMedia(cfg config.Config, log *slog.Logger, fs *firestore.Client, featureFlags *flags.Registry,
	dir *lateAccountDirectory, postsRepo *posts.FirestoreRepo, node *snowflake.Node, publisher media.JobPublisher,
	users media.ProfileImages) (*mediaModule, error) {
	buckets, err := media.NewBuckets(cfg.MediaUploadBucket, cfg.MediaBucket)
	if err != nil {
		return nil, fmt.Errorf("media buckets: %w", err)
	}
	var moderator media.Moderator = media.AllowAll{}
	if cfg.Env != "local" {
		moderator, err = media.NewVision(cfg.MediaUploadBucket)
		if err != nil {
			return nil, fmt.Errorf("media moderator: %w", err)
		}
	}
	repo := media.NewFirestoreRepo(fs, media.WriteDeps{Idempotency: idempotency.New(fs)})
	// MEDIA_SCREEN_MODE=remote: GIF and video contact sheets are built on the private media-screen service (ID token for
	// MEDIA_SCREEN_URL, no I/O until the first sheet); local (nil) builds them here. Vision and the decision stay here.
	var sheets media.SheetMaker
	if cfg.MediaScreenMode == config.MediaScreenRemote {
		sheets, err = media.NewRemoteSheets(context.Background(), cfg.MediaScreenURL)
		if err != nil {
			return nil, err
		}
	}
	svc, err := media.New(media.Deps{
		Repo: repo, Signer: buckets, Objects: buckets, Moderator: moderator,
		Directory: directoryAge{dir}, IDs: node, PublicBaseURL: cfg.MediaPublicBaseURL,
		NewAccountWindow: cfg.Quota.NewAccountWindow,
		ScreenThumb:      cfg.VisionScreenThumb, GifMaxEdge: cfg.Composer.GifMaxEdge,
		GifMaxFrames: cfg.Composer.GifMaxFrames, GifMaxFrameAreaSum: int64(cfg.Composer.GifMaxFrameAreaSum),
		GifScreenSlots: cfg.Composer.GifScreenSlots, VideoScreenSlots: cfg.Composer.VideoScreenSlots,
		MediaMaxScreenAttempts: cfg.Composer.MediaMaxScreenAttempts,
		MediaMaxScreenRetries:  &cfg.Composer.MediaMaxScreenRetries,
		VisionUnitsPerDay:      int64(cfg.Composer.MediaVisionUnitsPerDay), VisionUnitsPerDayNewAccount: int64(cfg.Composer.MediaVisionUnitsPerDayNewAccount),
		VisionUnitsPerMonth: int64(cfg.Composer.MediaVisionUnitsPerMonth),
		SharedCaps:          sharedCapsCounter(cfg, fs),
		Sheets:              sheets,
		Log:                 log,
	})
	if err != nil {
		return nil, fmt.Errorf("media service: %w", err)
	}
	orphans, err := media.NewOrphanSweeper(media.OrphanSweepDeps{
		Repo: repo, Objects: buckets, Profiles: users, RetireMode: cfg.ProfileMediaRetire, Mode: cfg.MediaOrphanSweep, Log: log,
		Drafts: media.NewDraftHolds(postsRepo, articles.NewMediaHolds(fs)),
	})
	if err != nil {
		return nil, fmt.Errorf("media orphan sweep: %w", err)
	}
	purger := media.NewPurger(repo, buckets, cfg.MediaPublicBaseURL)
	if cfg.Env == "dev" || cfg.Env == "prod" {
		purger.WithExportSigner(func(ctx context.Context, object string) (string, error) {
			return buckets.Public.SignedMediaURL(ctx, object, cfg.ExportRetention)
		})
	}
	server := media.NewServer(svc, featureFlags)
	if cfg.VideoCaptions {
		server.WithVideoCaptions(&media.GoogleCaptions{})
	}
	return &mediaModule{
		delivery: newMediaDelivery(cfg.MediaPublicBaseURL, buckets.Public.SignedMediaURL, log),
		orphans:  orphans,
		server:   server,
		library:  media.NewLibrary(repo, cfg.MediaPublicBaseURL),
		purger:   purger,
		// PROFILE_MEDIA_RETIRE (default off) gates both the publish and the handler.
		jobs: media.NewJobs(repo, buckets, postGone{postsRepo}, publisher).WithProfileRetire(media.RetireDeps{
			Mode: cfg.ProfileMediaRetire, Users: users, Tagger: buckets,
		}),
	}, nil
}

// profileMediaRetirer adapts media.Jobs to identity.MediaRetirer (the AvatarResolver pattern):
// identity names the image, media owns the switch, the object names and the job.
type profileMediaRetirer struct{ jobs *media.Jobs }

func (r profileMediaRetirer) RetireProfileImage(ctx context.Context, uid string, image identity.ProfileImage, oldURL, oldThumbURL string, changedAt time.Time) error {
	var purpose media.Purpose
	switch image {
	case identity.ProfileImageAvatar:
		purpose = media.PurposeAvatar
	default:
		return fmt.Errorf("profile media retire: unknown profile image %q", image)
	}
	return r.jobs.ProfileImageReplaced(ctx, uid, purpose, oldURL, oldThumbURL, changedAt)
}

// The avatar intent and the new profile commit atomically. The sweep repeats the
// existing ownership, current-avatar and generation checks before touching storage.
func registerAvatarRetirement(ob *outbox.Outbox, users *identity.FirestoreRepo, jobs *media.Jobs, mode config.ProfileMediaRetire) error {
	if err := ob.Handle(media.JobKindProfileMediaRetired, func(ctx context.Context, item outbox.Item) error {
		_, err := jobs.RetireHandler().Handle(ctx, item.Payload)
		return err
	}); err != nil {
		return err
	}
	if mode.Allows(string(media.PurposeAvatar)) {
		users.SetAvatarRetirement(func(b store.Batch, before, after identity.Profile) error {
			payload, err := json.Marshal(media.RetireMessage{Kind: media.JobKindProfileMediaRetired, UID: before.UserID,
				Purpose: string(media.PurposeAvatar), OldURL: before.AvatarURL, OldThumbURL: before.AvatarThumbURL, ChangedAt: after.UpdatedAt})
			if err != nil {
				return err
			}
			key := fmt.Sprintf("%x", sha256.Sum256(payload))
			return ob.Stage(b, outbox.Entry{Kind: media.JobKindProfileMediaRetired, Key: key, UID: before.UserID, Payload: payload})
		})
	}
	return nil
}

var _ media.ProfileImages = (*identity.FirestoreRepo)(nil)

// resolveProfileImage is the body of the avatar adapter: FEATURE_MEDIA off for the caller and every
// unusable id (media.ErrNotReady) both give notReady = true (one answer, no oracle); any other error is a real
// failure and is passed through. resolve is the media.Reader method for the purpose.
func resolveProfileImage(ctx context.Context, reg *flags.Registry, uid, mediaID string,
	resolve func(context.Context, string, string) (media.Ref, error)) (ref media.Ref, notReady bool, err error) {
	if !reg.Enabled(uid, media.FlagName) {
		return media.Ref{}, true, nil
	}
	ref, err = resolve(ctx, uid, mediaID)
	switch {
	case media.IsNotReady(err):
		return media.Ref{}, true, nil
	case err != nil:
		return media.Ref{}, false, err
	}
	return ref, false, nil
}

// avatarResolver adapts media.Reader to identity.AvatarResolver and applies FEATURE_MEDIA: with the flag off an
// avatar id is "not ready" like any other unusable id (one answer).
type avatarResolver struct {
	lib   media.Reader
	flags *flags.Registry
}

func (a avatarResolver) ResolveAvatar(ctx context.Context, uid, mediaID string) (identity.AvatarRef, error) {
	ref, notReady, err := resolveProfileImage(ctx, a.flags, uid, mediaID, a.lib.ResolveAvatar)
	if notReady {
		return identity.AvatarRef{}, identity.ErrAvatarNotReady
	}
	if err != nil {
		return identity.AvatarRef{}, err
	}
	return identity.AvatarRef{URL: ref.URL, ThumbURL: ref.ThumbURL}, nil
}

// postsMediaAttacher adapts media.Attacher to posts.MediaAttacher.
type postsMediaAttacher struct{ lib media.Attacher }

func (a postsMediaAttacher) LoadForPost(ctx context.Context, tx *firestore.Transaction, uid string, ids []string) (posts.MediaClaim, error) {
	return adaptMediaClaim(a.lib.LoadForPost(ctx, tx, uid, ids))
}

func (a postsMediaAttacher) LoadForSchedule(ctx context.Context, tx *firestore.Transaction, uid string, ids []string, id string) (posts.MediaClaim, error) {
	return adaptMediaClaim(a.lib.LoadForSchedule(ctx, tx, uid, ids, id))
}

func adaptMediaClaim(c *media.Claim, err error) (posts.MediaClaim, error) {
	switch {
	case errors.Is(err, media.ErrGifNotSchedulable):
		return nil, posts.ErrGifNotSchedulable
	case media.IsNotReady(err):
		return nil, posts.ErrMediaNotReady
	case err != nil:
		return nil, err
	}
	return postsMediaClaim{c}, nil
}

type postsMediaClaim struct{ c *media.Claim }

func (m postsMediaClaim) Refs() []posts.MediaRef {
	out := make([]posts.MediaRef, len(m.c.Refs))
	for i, r := range m.c.Refs {
		out[i] = posts.MediaRef{ID: r.ID, URL: r.URL, ThumbURL: r.ThumbURL, Width: r.Width, Height: r.Height, Blurhash: r.Blurhash, ContentType: r.ContentType, VideoLabels: r.VideoLabels, IsAIGenerated: r.IsAIGenerated}
	}
	return out
}

func (m postsMediaClaim) HasGIF() bool {
	for _, r := range m.c.Refs {
		if r.ContentType == media.ContentTypeGIF {
			return true
		}
	}
	return false
}

func (m postsMediaClaim) ReserveSchedule(b store.Batch, id string) { m.c.ReserveSchedule(b, id) }

func (m postsMediaClaim) Attach(b store.Batch, postID string) { m.c.Attach(b, postID) }

// communityAvatarLoader adapts media.Library to communities.AvatarLoader: media validates and attaches, communities stores
// the URLs. Every refusal is communities.ErrAvatarNotReady (one answer, no oracle).
type communityAvatarLoader struct{ lib *media.Library }

func (l communityAvatarLoader) LoadCommunityAvatar(ctx context.Context, tx *firestore.Transaction, uid, mediaID string) (communities.Avatar, func(store.Batch, string), error) {
	claim, err := l.lib.LoadCommunityAvatar(ctx, tx, uid, mediaID)
	if err != nil {
		if media.IsNotReady(err) {
			return communities.Avatar{}, nil, communities.ErrAvatarNotReady
		}
		return communities.Avatar{}, nil, err
	}
	img := communities.Avatar{MediaID: claim.Ref.ID, URL: claim.Ref.URL, ThumbURL: claim.Ref.ThumbURL}
	return img, claim.Attach, nil
}

// registerCommunityAvatarRetirement stages, in the UpdateCommunity transaction, the retire job of a replaced or removed
// community avatar (the profile avatar's outbox path; the handler is registerAvatarRetirement's). Off unless
// PROFILE_MEDIA_RETIRE allows the purpose.
func registerCommunityAvatarRetirement(ob *outbox.Outbox, repo *communities.FirestoreRepo, mode config.ProfileMediaRetire) {
	if !mode.Allows(string(media.PurposeCommunityAvatar)) {
		return
	}
	repo.SetAvatarRetirement(func(b store.Batch, uid, cid string, old communities.Avatar, changedAt time.Time) error {
		payload, err := json.Marshal(media.RetireMessage{Kind: media.JobKindProfileMediaRetired, UID: uid,
			Purpose: string(media.PurposeCommunityAvatar), CommunityID: cid, OldURL: old.URL, OldThumbURL: old.ThumbURL,
			ChangedAt: changedAt.UTC()})
		if err != nil {
			return err
		}
		key := fmt.Sprintf("%x", sha256.Sum256(payload))
		return ob.Stage(b, outbox.Entry{Kind: media.JobKindProfileMediaRetired, Key: key, UID: uid, Payload: payload})
	})
}

var _ media.CommunityImages = (*communities.FirestoreRepo)(nil)

// groupPhotoLoader adapts media.Library to messaging.GroupPhotoLoader (communityAvatarLoader for a group chat's photo).
type groupPhotoLoader struct{ lib *media.Library }

func (l groupPhotoLoader) LoadGroupPhoto(ctx context.Context, tx *firestore.Transaction, uid, mediaID string) (messaging.GroupPhoto, func(store.Batch, string), error) {
	claim, err := l.lib.LoadGroupAvatar(ctx, tx, uid, mediaID)
	if err != nil {
		if media.IsNotReady(err) {
			return messaging.GroupPhoto{}, nil, messaging.ErrGroupPhotoNotReady
		}
		return messaging.GroupPhoto{}, nil, err
	}
	return messaging.GroupPhoto{MediaID: claim.Ref.ID, By: uid, URL: claim.Ref.URL, ThumbURL: claim.Ref.ThumbURL}, claim.Attach, nil
}

// registerGroupPhotoRetirement is registerCommunityAvatarRetirement for the photo a group no longer shows. The job's uid
// is the uploader's.
func registerGroupPhotoRetirement(ob *outbox.Outbox, repo *messaging.FirestoreRepo, mode config.ProfileMediaRetire) {
	if !mode.Allows(string(media.PurposeGroupAvatar)) {
		return
	}
	repo.SetGroupPhotoRetirement(func(b store.Batch, gid string, old messaging.GroupPhoto, changedAt time.Time) error {
		payload, err := json.Marshal(media.RetireMessage{Kind: media.JobKindProfileMediaRetired, UID: old.By,
			Purpose: string(media.PurposeGroupAvatar), GroupID: gid, OldURL: old.URL, OldThumbURL: old.ThumbURL,
			ChangedAt: changedAt.UTC()})
		if err != nil {
			return err
		}
		key := fmt.Sprintf("%x", sha256.Sum256(payload))
		return ob.Stage(b, outbox.Entry{Kind: media.JobKindProfileMediaRetired, Key: key, UID: old.By, Payload: payload})
	})
}

var _ media.GroupImages = (*messaging.FirestoreRepo)(nil)
