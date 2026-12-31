package apiserver

import (
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"net/http"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/beacons"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/internal/rankings"
	validids "github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/mw"
)

// rankWriteTimeout is how long an action may wait for its scoring. Scoring is best-effort: an award lost here is lost, and what
// a deleted post still carries is taken back by the post_delete job (rankingDeleteJob).
const rankWriteTimeout = 3 * time.Second

// rankingWriterSlot lets modules built before rankingsSvc (engagement, beacons) forward events once wired.
type rankingWriterSlot struct {
	w rankings.ScoreWriter
}

func (s *rankingWriterSlot) onCheckIn(ctx context.Context, organiserUID, attendeeUID, beaconID string, at time.Time) error {
	if s == nil || s.w == nil {
		return errors.New("rankings unavailable")
	}
	return s.w.RecordEngagement(ctx, rankings.EngagementInput{
		CreatorUID: organiserUID,
		ActorUID:   attendeeUID,
		ContentID:  beaconID,
		Kind:       rankings.EventPlanCheckIn,
		At:         at,
	})
}

func (s *rankingWriterSlot) onEngagement(ctx context.Context, creatorUID, actorUID, postID string, hasVideo, hasArticle bool, action string, at time.Time) {
	if s == nil || s.w == nil {
		return
	}
	ctx, cancel := context.WithTimeout(ctx, rankWriteTimeout)
	defer cancel()
	switch action {
	case "unlike", "unrepost", "unbookmark":
		_ = s.w.RevokeEngagement(ctx, rankings.RevokeInput{ActorUID: actorUID, ContentID: postID, Action: action[2:]})
		return
	}
	var kind rankings.EventKind
	switch action {
	case "like":
		kind = rankings.EventPostLike
	case "repost":
		if hasArticle {
			kind = rankings.EventArticleRepost
		} else {
			kind = rankings.EventPostRepost
		}
	case "bookmark":
		if hasArticle {
			kind = rankings.EventArticleBookmark
		} else {
			kind = rankings.EventPostSave
		}
	case "share":
		if hasVideo {
			kind = rankings.EventVideoShare
		} else {
			kind = rankings.EventPostShare
		}
	case "comment":
		if hasVideo {
			kind = rankings.EventVideoComment
		} else {
			kind = rankings.EventPostComment
		}
	default:
		return
	}
	_ = s.w.RecordEngagement(ctx, rankings.EngagementInput{
		CreatorUID: creatorUID,
		ActorUID:   actorUID,
		ContentID:  postID,
		Kind:       kind,
		At:         at,
	})
}

// rankingPostEvents scores replies as comments on their parent and takes back the points a deleted post carried.
// Best-effort: it never fails or slows the post write beyond one cached parent read for a reply.
type rankingPostEvents struct {
	slot *rankingWriterSlot
	meta *rankingsPostMetaAdapter
}

var _ posts.PostEvents = rankingPostEvents{}

func (e rankingPostEvents) Created(ctx context.Context, p *posts.Post) {
	if e.slot == nil || e.slot.w == nil || p == nil || !p.IsReply || p.ReplyToID == "" || p.ReplyToAuthorID == "" || p.ReplyToAuthorID == p.AuthorID {
		return
	}
	hasVideo := false
	if e.meta == nil {
		return
	}
	ctx, cancel := context.WithTimeout(ctx, rankWriteTimeout)
	defer cancel()
	if m, err := e.meta.RankingPostMeta(ctx, p.AuthorID, p.ReplyToID); err == nil && m != nil {
		hasVideo = m.HasVideo
	}
	kind := rankings.EventPostComment
	if hasVideo {
		kind = rankings.EventVideoComment
	}
	_ = e.slot.w.RecordEngagement(ctx, rankings.EngagementInput{
		CreatorUID: p.ReplyToAuthorID,
		ActorUID:   p.AuthorID,
		ContentID:  p.ReplyToID,
		SourceID:   p.ID,
		Kind:       kind,
		At:         p.CreatedAt,
	})
}

func (e rankingPostEvents) Deleted(ctx context.Context, postID, _ string) {
	if e.slot == nil || e.slot.w == nil || postID == "" {
		return
	}
	ctx, cancel := context.WithTimeout(ctx, rankWriteTimeout)
	defer cancel()
	_ = e.slot.w.RevokeContent(ctx, postID)
}

// postEventsTee fans one posts.PostEvents call out to several listeners, in order.
type postEventsTee []posts.PostEvents

func (t postEventsTee) Created(ctx context.Context, p *posts.Post) {
	for _, e := range t {
		e.Created(ctx, p)
	}
}

func (t postEventsTee) Deleted(ctx context.Context, postID, authorID string) {
	for _, e := range t {
		e.Deleted(ctx, postID, authorID)
	}
}

type rankingsPostViewer interface {
	GetForViewer(ctx context.Context, viewerUID, postID string) (*posts.Post, error)
}

type rankingsPostMetaAdapter struct {
	viewer rankingsPostViewer
}

func (a rankingsPostMetaAdapter) RankingPostMeta(ctx context.Context, callerUID, postID string) (*rankings.PostMeta, error) {
	if a.viewer == nil || callerUID == "" {
		return nil, posts.ErrNotFound
	}
	p, err := a.viewer.GetForViewer(ctx, callerUID, postID)
	if err != nil || p == nil {
		return nil, err
	}
	hasVideo := false
	for _, m := range p.Media {
		if m.ContentType == "video/mp4" {
			hasVideo = true
			break
		}
	}
	return &rankings.PostMeta{
		PostID:     p.ID,
		AuthorID:   p.AuthorID,
		HasVideo:   hasVideo,
		HasArticle: p.Article != nil,
	}, nil
}

type rankingsActivePlanAdapter struct {
	repo  *beacons.FirestoreRepo
	flags beacons.FlagChecker
}

func (a rankingsActivePlanAdapter) PublicPlans(ctx context.Context, uids []string, now time.Time) (map[string]*rankings.ActivePlanInfo, error) {
	if a.flags == nil || a.flags.GloballyOff(beacons.FlagName) || len(uids) == 0 {
		return nil, nil
	}
	rows, err := a.repo.NextOpenPublicPlans(ctx, uids, now)
	if err != nil {
		return nil, err
	}
	out := make(map[string]*rankings.ActivePlanInfo, len(rows))
	for uid, b := range rows {
		out[uid] = &rankings.ActivePlanInfo{BeaconID: b.ID, Title: b.Title, Venue: b.Venue, StartAt: b.StartAt}
	}
	return out, nil
}

// The daily rankings rollup rides the hourly trends-refresh tick (dev and prod), after the refresh and the ciphertext
// sweep, on their leftover time: Cloud Scheduler's 3 free jobs per billing account are all taken. It runs at most
// once per day from 02:30 IST (RunRollupIfDue), so the other 23 ticks cost one meta read. A run that does not fit is
// retried on the next tick; rankings_rollup_success stops appearing if it never fits, which the 26 h alert catches.
const (
	rankingsRollupEvent  = "rankings_rollup_step"
	rankingsRollupCutoff = 28 * time.Second
	rankingsRollupMax    = 20 * time.Second
	rankingsRollupMin    = 5 * time.Second
)

type rankingsRollupStep struct {
	svc      *rankings.Service
	readOnly bool
	log      *slog.Logger
}

// Run never fails the route: the outcome is logged.
func (s rankingsRollupStep) Run(ctx context.Context) error {
	if s.svc == nil {
		return nil
	}
	if s.readOnly {
		s.log.InfoContext(ctx, rankingsRollupEvent, "outcome", "skipped_readonly")
		return nil
	}
	res, ran, err := s.svc.RunRollupIfDue(ctx)
	switch {
	case err != nil:
		s.log.ErrorContext(ctx, rankingsRollupEvent, "outcome", "failed", "err", logger.ScrubErr(err))
		return err
	case ran:
		s.log.InfoContext(ctx, rankingsRollupEvent, "outcome", "done", "boards_written", res.BoardsWritten)
	}
	return nil
}

func withRankingsRollup(inner http.Handler, step rankingsRollupStep, projectID string, now func() time.Time) http.Handler {
	return withCronStep(inner, cronStepBudget{
		event: rankingsRollupEvent, cutoff: rankingsRollupCutoff, max: rankingsRollupMax, min: rankingsRollupMin, skipLevel: slog.LevelWarn,
	}, step.Run, step.log, projectID, now)
}

func rankingsRollupHandler(svc *rankings.Service, readOnly bool, log *slog.Logger, projectID string) http.Handler {
	return mw.RecoverHTTP(log, projectID, "cron/rankings-rollup", http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodPost {
			w.WriteHeader(http.StatusMethodNotAllowed)
			return
		}
		ctx, cancel := context.WithTimeout(logger.WithTrace(r.Context(), logger.TraceFromRequest(r, projectID)), 25*time.Second)
		defer cancel()
		if readOnly {
			log.InfoContext(ctx, rankingsRollupEvent, "outcome", "skipped_readonly")
			w.WriteHeader(http.StatusNoContent)
			return
		}
		res, err := svc.RunRollup(ctx)
		if err != nil {
			log.ErrorContext(ctx, "rankings_rollup_failed", "err", logger.ScrubErr(err))
			w.WriteHeader(http.StatusInternalServerError)
			return
		}
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(res)
	}))
}

// The durable delete job retries a failed inline revocation. Check the source again
// before touching the ledger, just like the media and pin consumers.
type rankingDeleteJob struct {
	slot *rankingWriterSlot
	gone postGone
}

func (j rankingDeleteJob) Handle(ctx context.Context, data []byte) (string, error) {
	var msg struct{ Kind, UID, PostID string }
	if json.Unmarshal(data, &msg) != nil || msg.Kind != "post_delete" || !validids.ValidUID(msg.UID) || !validids.ValidPostID(msg.PostID) {
		return "dropped:invalid_message", nil
	}
	gone, err := j.gone.PostGone(ctx, msg.PostID)
	if err != nil || !gone {
		return "noop", err
	}
	if j.slot == nil || j.slot.w == nil {
		return "", errors.New("rankings unavailable")
	}
	return "revoked", j.slot.w.RevokeContent(ctx, msg.PostID)
}
