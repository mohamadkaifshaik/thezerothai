package communities

import (
	"context"
	"errors"
	"slices"
	"strconv"

	"cloud.google.com/go/firestore"
	"connectrpc.com/connect"

	communitiesv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/communities/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// Pinned posts (Phase 6b): up to MaxPins root posts on communities/{cid}.pinnedPostIds, newest pin first. The feed shows them above
// its first page (timeline, GetCommunityTimeline.pinned); a hide of a pinned post unpins it in the hide's own write (ModeratePost); a
// post deleted or removed by the platform stays in the list and is skipped at read time, until the next pin change or an unpin.

const rpcSetCommunityPin = "SetCommunityPin"

// ErrPinCap: the community already has MaxPins pins (LIMIT_REACHED community_pins).
var ErrPinCap = errors.New("communities: pin limit reached")

// PinInput is a SetCommunityPin request after the transport layer.
type PinInput struct {
	Key, CommunityID, PostID string
	Pinned                   bool
}

// PinParams is one SetCommunityPin write.
type PinParams struct {
	UID, ID, PostID, IdemKey, RequestHash string
	Pinned                                bool
	ModlogMax                             int
}

// PinResult is what PinRepo.SetPin answers: the community as stored after the call (re-read on a replay).
type PinResult struct {
	Outcome   Outcome
	Community Community
}

// PinRepo is the storage of SetCommunityPin; FirestoreRepo implements it.
type PinRepo interface {
	SetPin(ctx context.Context, p PinParams) (PinResult, error)
}

var _ PinRepo = (*FirestoreRepo)(nil)

// SetPin implements PinRepo. One transaction. Reads, fresh and in this order: idempotency (a replay re-reads the community and returns),
// the community (ErrNotFound, then ErrNotModerator for anyone but the owner and moderators, then ErrArchived), the actor's memberships,
// and, for a pin that changes something, the post through PostModerator.ListedRoot (ErrPostNotFound unless it is a root post or quote
// listed in this community now). A pin past MaxPins is ErrPinCap. A request already in the wanted state writes the idempotency document
// only. Otherwise one Update of the community (pinnedPostIds, a PIN or UNPIN log entry, modlogSeq, updatedAt), the actor's memberships
// when the community is not yet in their modlogged, and the idempotency document.
func (r *FirestoreRepo) SetPin(ctx context.Context, p PinParams) (PinResult, error) {
	if err := r.ready(); err != nil {
		return PinResult{}, err
	}
	if r.moderator == nil {
		return PinResult{}, errors.New("communities: repo has no post moderator")
	}
	var res PinResult
	attempts, err := r.run(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		res = PinResult{}
		if _, found, err := r.lookup(ctx, tx, p.IdemKey, p.RequestHash); found || err != nil {
			if err != nil {
				return err
			}
			c, err := r.GetInTx(ctx, tx, p.ID)
			if err != nil {
				return err
			}
			res = PinResult{Outcome: Replayed, Community: c}
			return nil
		}
		c, err := r.openForModeration(ctx, tx, p.ID)
		if err != nil {
			return err
		}
		if c.RoleOf(p.UID) == RoleNone {
			return ErrNotModerator
		}
		if c.Status == StatusArchived {
			return ErrArchived
		}
		ms, exists, err := r.membershipsInTx(ctx, tx, p.UID)
		if err != nil {
			return err
		}
		has := slices.Contains(c.PinnedPostIDs, p.PostID)
		b := store.NewFirestoreTxBatch(tx)
		outcome, next := Unchanged, c
		if has != p.Pinned {
			pins := slices.DeleteFunc(slices.Clone(c.PinnedPostIDs), func(id string) bool { return id == p.PostID })
			action := ActionUnpin
			if p.Pinned {
				if len(c.PinnedPostIDs) >= MaxPins {
					return ErrPinCap
				}
				listed, err := r.moderator.ListedRoot(ctx, tx, p.PostID, p.ID)
				if err != nil {
					return err
				}
				if !listed {
					return ErrPostNotFound
				}
				pins, action = append([]string{p.PostID}, pins...), ActionPin
			}
			now := r.now().UTC()
			next.PinnedPostIDs = pins
			log, seq := appendLog(c, LogEntry{At: now, Actor: p.UID, Action: action, PostID: p.PostID}, p.ModlogMax)
			b.Update(r.ref(p.ID), append([]firestore.Update{{Path: "pinnedPostIds", Value: pins}}, logUpdates(&next, now, log, seq)...))
			r.stageModlogged(b, p.UID, p.ID, ms, exists, now)
			outcome = Written
		}
		r.putIdem(b, p.UID, p.IdemKey, rpcSetCommunityPin, p.RequestHash, p.ID)
		if err := b.Err(); err != nil {
			return err
		}
		res = PinResult{Outcome: outcome, Community: next}
		return nil
	})
	noteAttempts(ctx, attempts)
	return res, err
}

// unpinUpdate is the extra field update of a hide of a pinned root post: next loses the id. nil when the post is not pinned.
func unpinUpdate(next *Community, postID string) []firestore.Update {
	if !slices.Contains(next.PinnedPostIDs, postID) {
		return nil
	}
	next.PinnedPostIDs = slices.DeleteFunc(slices.Clone(next.PinnedPostIDs), func(id string) bool { return id == postID })
	return []firestore.Update{{Path: "pinnedPostIds", Value: next.PinnedPostIDs}}
}

func pinHash(cid, postID string, pinned bool) string {
	return idempotency.HashRequest("community_id=" + cid + "|post_id=" + postID + "|pinned=" + strconv.FormatBool(pinned))
}

// SetCommunityPin implements Moderation. The 0-read checks come first (key, ids), then one repository transaction that decides the role,
// the status and the post on fresh reads. A write refreshes the community cache entry from the written data.
func (s *service) SetCommunityPin(ctx context.Context, uid string, in PinInput) (View, error) {
	op := "unpin"
	if in.Pinned {
		op = "pin"
	}
	begin(ctx, op)
	logger.SetRequestField(ctx, fieldModAction, op)
	if err := validateKey(in.Key); err != nil {
		return View{}, mapErr(ctx, op, uid, in.CommunityID, err)
	}
	if err := ValidateCommunityID(in.CommunityID); err != nil {
		return View{}, mapErr(ctx, op, uid, in.CommunityID, err)
	}
	noteCommunity(ctx, in.CommunityID)
	if !ids.ValidPostID(in.PostID) {
		return View{}, mapErr(ctx, op, uid, in.CommunityID, apierr.Validation("post_id", "post_id must be a 19-digit post id"))
	}
	logger.SetRequestField(ctx, fieldPostHash, logger.HashPost(in.PostID))
	repo, ok := s.mod.(PinRepo)
	if !ok {
		return View{}, mapErr(ctx, op, uid, in.CommunityID, errors.New("pin repository is not wired"))
	}
	res, err := repo.SetPin(ctx, PinParams{
		UID: uid, ID: in.CommunityID, PostID: in.PostID, Pinned: in.Pinned, IdemKey: idempotency.Key(uid, rpcSetCommunityPin, in.Key),
		RequestHash: pinHash(in.CommunityID, in.PostID, in.Pinned), ModlogMax: s.d.Limits.ModlogMax,
	})
	if err != nil {
		return View{}, mapErr(ctx, op, uid, in.CommunityID, err)
	}
	noteOutcome(ctx, res.Outcome)
	if res.Outcome == Written {
		s.cache.put(res.Community)
	}
	return View{Community: res.Community, Role: res.Community.RoleOf(uid)}, nil
}

// SetCommunityPin is gated by FEATURE_COMMUNITIES: pin or unpin a root post, owner and moderators only.
func (s *Server) SetCommunityPin(ctx context.Context, req *connect.Request[communitiesv1.SetCommunityPinRequest]) (*connect.Response[communitiesv1.SetCommunityPinResponse], error) {
	ctx, cancel, uid, err := s.entry(ctx, rpcSetCommunityPin)
	if err != nil {
		return nil, err
	}
	defer cancel()
	m := req.Msg
	v, err := s.svc.SetCommunityPin(ctx, uid, PinInput{Key: m.GetIdempotencyKey(), CommunityID: m.GetCommunityId(), PostID: m.GetPostId(), Pinned: m.GetPinned()})
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&communitiesv1.SetCommunityPinResponse{Community: toProtoCommunity(v)}), nil
}
