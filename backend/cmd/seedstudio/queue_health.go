package main

import (
	"fmt"
	"math"
	"strings"
	"time"
)

// uploadedMediaMeta remembers when a Quick Composer media upload completed and whether it was a GIF,
// so subsequent /api/compose/post and /api/compose/article calls get exact orphan-expiry and GIF routing info.
type uploadedMediaMeta struct {
	UploadedAt time.Time
	IsGIF      bool
}

func (s *Server) recordMediaUpload(mediaID string, meta uploadedMediaMeta) {
	if mediaID == "" {
		return
	}
	s.mu.Lock()
	if s.mediaUploads == nil {
		s.mediaUploads = map[string]uploadedMediaMeta{}
	}
	s.mediaUploads[mediaID] = meta
	s.mu.Unlock()
}

func (s *Server) lookupMediaUploads(ids []string) (hasGIF bool, earliest *time.Time) {
	if len(ids) == 0 {
		return false, nil
	}
	s.mu.RLock()
	defer s.mu.RUnlock()
	for _, id := range ids {
		meta, ok := s.mediaUploads[id]
		if !ok {
			continue
		}
		if meta.IsGIF {
			hasGIF = true
		}
		if !meta.UploadedAt.IsZero() && (earliest == nil || meta.UploadedAt.Before(*earliest)) {
			t := meta.UploadedAt
			earliest = &t
		}
	}
	return hasGIF, earliest
}

// overdueReasons explains why a pending drip-queue item whose DueAt <= now has not executed yet.
func (s *Server) overdueReasons(it QueueItem, activeEnv EnvName, prodUnlocked, queuePaused bool, now time.Time) []string {
	if it.Status != "pending" || it.DueAt.After(now) {
		return nil
	}
	var reasons []string
	if !s.startedAt.IsZero() && it.DueAt.Before(s.startedAt) {
		reasons = append(reasons, "app was closed")
	}
	if it.Env == EnvProd && !prodUnlocked {
		reasons = append(reasons, "prod locked")
	}
	if it.Env != activeEnv {
		reasons = append(reasons, "another environment active")
	}
	if queuePaused {
		reasons = append(reasons, "queue paused")
	}
	if acc, ok := s.vault.GetAccount(it.Env, it.AccountKey); ok && acc.Paused {
		reasons = append(reasons, "account paused")
	}
	if len(reasons) == 0 {
		reasons = append(reasons, "waiting for next worker tick")
	}
	return reasons
}

// itemPreUploadedMediaTime returns the upload timestamp for a queued item with pre-uploaded media IDs,
// or nil if the item has no pre-uploaded media (e.g. text-only or Excel media_files uploaded at run time).
func itemPreUploadedMediaTime(it QueueItem) *time.Time {
	hasPreUploaded := (it.PostPayload != nil && len(it.PostPayload.MediaIDs) > 0) ||
		(it.ArticleData != nil && it.ArticleData.CoverMediaID != "")
	if !hasPreUploaded {
		return nil
	}
	if it.MediaUploadedAt != nil && !it.MediaUploadedAt.IsZero() {
		t := it.MediaUploadedAt.UTC()
		return &t
	}
	if it.PostPayload != nil && it.PostPayload.MediaUploadedAt != nil && !it.PostPayload.MediaUploadedAt.IsZero() {
		t := it.PostPayload.MediaUploadedAt.UTC()
		return &t
	}
	if it.ArticleData != nil && it.ArticleData.CoverUploadedAt != nil && !it.ArticleData.CoverUploadedAt.IsZero() {
		t := it.ArticleData.CoverUploadedAt.UTC()
		return &t
	}
	if !it.CreatedAt.IsZero() {
		t := it.CreatedAt.UTC()
		return &t
	}
	return nil
}

// evaluateMediaExpiry checks whether a pending item's pre-uploaded media is close to (<= 24h left or scheduled
// past expiry) or already past the 7-day MediaService orphan sweep window (internal/media.OrphanAfter).
func evaluateMediaExpiry(it QueueItem, now time.Time) (warn *ExpiringMediaWarning, expiresAt *time.Time) {
	if it.Status != "pending" {
		return nil, nil
	}
	uploadedAt := itemPreUploadedMediaTime(it)
	if uploadedAt == nil {
		return nil, nil
	}
	exp := uploadedAt.Add(MediaOrphanAfter)
	expiresAt = &exp
	remaining := exp.Sub(now)
	expired := remaining <= 0
	closeToExpiry := remaining <= MediaExpiryWarnBefore
	duePastExpiry := !it.DueAt.Before(exp)
	if !expired && !closeToExpiry && !duePastExpiry {
		return nil, expiresAt
	}
	hours := math.Round((remaining.Hours())*10) / 10
	var msg string
	switch {
	case expired:
		msg = fmt.Sprintf("pre-uploaded media expired %s ago (>7d orphan sweep); re-upload before running",
			(-remaining).Truncate(time.Minute))
	case duePastExpiry && !closeToExpiry:
		msg = fmt.Sprintf("pre-uploaded media expires at %s before due time (%s)",
			exp.Format("2006-01-02 15:04 UTC"), it.DueAt.UTC().Format("2006-01-02 15:04 UTC"))
	default:
		msg = fmt.Sprintf("pre-uploaded media expires in %s (at %s)",
			remaining.Truncate(time.Minute), exp.Format("2006-01-02 15:04 UTC"))
	}
	return &ExpiringMediaWarning{
		ID:              it.ID,
		Env:             it.Env,
		Kind:            it.Kind,
		AccountKey:      it.AccountKey,
		Summary:         it.Summary,
		DueAt:           it.DueAt,
		MediaUploadedAt: *uploadedAt,
		MediaExpiresAt:  exp,
		Expired:         expired,
		HoursRemaining:  hours,
		Message:         msg,
	}, expiresAt
}

// collectQueueAlerts scans drip-queue items across all environments to report overdue items (with why)
// and pre-uploaded media orphan expiry warnings on dashboard open.
func (s *Server) collectQueueAlerts(allItems []QueueItem, activeEnv EnvName, prodUnlocked, queuePaused bool, now time.Time) ([]OverdueQueueItem, []ExpiringMediaWarning) {
	overdue := make([]OverdueQueueItem, 0)
	expiring := make([]ExpiringMediaWarning, 0)
	for _, it := range allItems {
		if reasons := s.overdueReasons(it, activeEnv, prodUnlocked, queuePaused, now); len(reasons) > 0 {
			overdue = append(overdue, OverdueQueueItem{
				ID:            it.ID,
				Env:           it.Env,
				Kind:          it.Kind,
				AccountKey:    it.AccountKey,
				Summary:       it.Summary,
				DueAt:         it.DueAt,
				Reasons:       reasons,
				OverdueReason: strings.Join(reasons, ", "),
			})
		}
		if warn, _ := evaluateMediaExpiry(it, now); warn != nil {
			expiring = append(expiring, *warn)
		}
	}
	return overdue, expiring
}

// decorateQueueItems builds QueueItemView rows for GET /api/queue with live overdue & media expiry badges.
func (s *Server) decorateQueueItems(items []QueueItem, activeEnv EnvName, prodUnlocked, queuePaused bool, now time.Time) []QueueItemView {
	out := make([]QueueItemView, 0, len(items))
	for _, it := range items {
		v := QueueItemView{QueueItem: it}
		if reasons := s.overdueReasons(it, activeEnv, prodUnlocked, queuePaused, now); len(reasons) > 0 {
			v.Overdue = true
			v.OverdueReasons = reasons
			v.OverdueReason = strings.Join(reasons, ", ")
		}
		if warn, expAt := evaluateMediaExpiry(it, now); expAt != nil {
			v.MediaExpiresAt = expAt
			if warn != nil {
				v.MediaExpiring = true
				v.MediaExpired = warn.Expired
				v.MediaExpiryNote = warn.Message
			}
		}
		out = append(out, v)
	}
	return out
}
