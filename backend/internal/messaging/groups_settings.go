package messaging

// UpdateGroupSettings (Phase 3.3, group info v2): the description, the "only admins edit info" switch, the plan, the
// photo and the caller's own mute.

import (
	"context"
	"time"

	messagingv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/messaging/v1"
	"github.com/dzeroth/dzeroth/backend/internal/posts/text"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
)

const (
	kindGroupSettings = "update_group_settings"
	// maxGroupDescriptionRunes bounds a description (10 lines, as a post).
	maxGroupDescriptionRunes = 512
)

// groupDescription validates a description: "" clears it; otherwise the post grammar with a 512 code point cap.
func groupDescription(raw string) (string, error) {
	p, err := text.ParseWithLimit(raw, maxGroupDescriptionRunes, true)
	if err != nil {
		return "", apierr.Validation("description", "description must be at most 512 characters and 10 lines")
	}
	return p.Text, nil
}

// UpdateGroupSettings implements the RPC: every field is checked before anything is written, so a refused field
// leaves the others unchanged too. The description, the admin switch, the plan and the photo write a system line and nudge members; a
// mute changes the caller's own entry only.
func (s *service) UpdateGroupSettings(ctx context.Context, uid string, req *messagingv1.UpdateGroupSettingsRequest) (*messagingv1.UpdateGroupSettingsResponse, error) {
	gid := req.GetGroupId()
	if err := s.groupWriteGate(ctx, uid, perCaller, kindGroupSettings, "changing group settings", req.GetIdempotencyKey(), &gid); err != nil {
		return nil, err
	}
	var desc string
	if req.Description != nil {
		d, err := groupDescription(req.GetDescription())
		if err != nil {
			return nil, err
		}
		desc = d
	}
	if err := s.checkGroupPlan(ctx, uid, req.GetBeaconId()); err != nil {
		return nil, err
	}
	if req.AvatarMediaId != nil && req.GetAvatarMediaId() != "" && !ids.ValidPostID(req.GetAvatarMediaId()) {
		return nil, apierr.Validation("avatar_media_id", "avatar_media_id is not a media id")
	}
	now := s.d.Now()
	shared := false
	g, err := s.d.Groups.UpdateGroup(ctx, gid, func(g *GroupDoc, found bool) ([]GroupMsgRow, bool, error) {
		shared = false
		if !found || !g.isMember(uid) {
			return nil, false, ErrNotFound
		}
		if (req.InfoAdminsOnly != nil && !g.isAdmin(uid)) || ((req.Description != nil || req.BeaconId != nil || req.AvatarMediaId != nil) && !g.canEditInfo(uid)) {
			return nil, false, errNotGroupAdmin
		}
		key := req.GetIdempotencyKey()
		var lines []GroupMsgRow
		changed := false
		if req.InfoAdminsOnly != nil && g.InfoAdminsOnly != req.GetInfoAdminsOnly() {
			g.InfoAdminsOnly = req.GetInfoAdminsOnly()
			kind := groupEvInfoUnlocked
			if g.InfoAdminsOnly {
				kind = groupEvInfoLocked
			}
			lines = append(lines, groupLine(uid, gid, key, kind, len(lines), nil, "", now))
		}
		if req.Description != nil && g.Description != desc {
			g.Description = desc
			lines = append(lines, groupLine(uid, gid, key, groupEvDescription, len(lines), nil, "", now))
		}
		if req.BeaconId != nil && g.BeaconID != req.GetBeaconId() {
			g.BeaconID = req.GetBeaconId()
			lines = append(lines, groupLine(uid, gid, key, groupEvPlan, len(lines), nil, "", now))
		}
		if req.AvatarMediaId != nil && g.AvatarMediaID != req.GetAvatarMediaId() {
			g.setPhoto(uid, req.GetAvatarMediaId())
			lines = append(lines, groupLine(uid, gid, key, groupEvPhoto, len(lines), nil, "", now))
		}
		if req.Muted != nil {
			var until time.Time
			if req.GetMuted() {
				until = mutedAlways
			}
			changed = g.setMute(uid, until)
		}
		if len(lines) > 0 {
			g.touch(lines, now)
			shared = true
		}
		return lines, changed || shared, nil
	})
	if err != nil {
		return nil, s.groupErr(ctx, uid, gid, err)
	}
	out, err := s.groupProto(ctx, uid, gid, g, true)
	if err != nil {
		return nil, err
	}
	if shared {
		s.groupSynced(ctx, uid, gid, g, now)
	}
	return &messagingv1.UpdateGroupSettingsResponse{Group: out}, nil
}
