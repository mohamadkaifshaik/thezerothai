package main

import (
	"context"
	"fmt"
	"net/http"
	"sync"
	"time"
)

// syncJob is one Excel sync running in the background, so a long run survives a closed tab or a browser timeout.
// The dashboard polls GET /api/excel/sync/status for its events.
type syncJob struct {
	mu       sync.Mutex
	id       string
	env      EnvName
	dryRun   bool
	started  time.Time
	finished *time.Time
	events   []SyncEvent
	cancel   context.CancelFunc
}

func (j *syncJob) add(e SyncEvent) {
	j.mu.Lock()
	j.events = append(j.events, e)
	j.mu.Unlock()
}

// snapshot returns the job's state for the dashboard. since skips events the caller already has.
func (j *syncJob) snapshot(since int) map[string]any {
	j.mu.Lock()
	defer j.mu.Unlock()
	if since < 0 || since > len(j.events) {
		since = 0
	}
	evs := make([]SyncEvent, len(j.events)-since)
	copy(evs, j.events[since:])
	return map[string]any{
		"id":       j.id,
		"env":      j.env,
		"dryRun":   j.dryRun,
		"running":  j.finished == nil,
		"started":  j.started,
		"finished": j.finished,
		"events":   evs,
		"next":     len(j.events),
	}
}

func (j *syncJob) running() bool {
	j.mu.Lock()
	defer j.mu.Unlock()
	return j.finished == nil
}

// startSyncJob runs SyncWorkbook in the background. Only one sync runs at a time.
func (s *Server) startSyncJob(wb *Workbook, raw []byte, opts SyncOptions) (*syncJob, error) {
	s.mu.Lock()
	if s.job != nil && s.job.running() {
		s.mu.Unlock()
		return nil, fmt.Errorf("a sync is already running; wait for it or cancel it first")
	}
	ctx, cancel := context.WithCancel(context.Background())
	job := &syncJob{
		id:      fmt.Sprintf("sync_%d", time.Now().UnixNano()),
		env:     s.vault.ActiveEnv(),
		dryRun:  opts.DryRun,
		started: time.Now().UTC(),
		cancel:  cancel,
	}
	s.job = job
	s.mu.Unlock()

	go func() {
		defer cancel()
		s.runner.SyncWorkbook(ctx, wb, opts, job.add)
		if ctx.Err() != nil {
			job.add(SyncEvent{Timestamp: time.Now().Format("15:04:05"), Status: "error", Message: "sync cancelled; rows already done stay done"})
		}
		if !opts.DryRun && len(raw) > 0 {
			if updated, err := WriteBackWorkbook(raw, wb); err == nil {
				s.mu.Lock()
				// Only write back into the workbook this job ran; a newer upload replaces it.
				if s.lastWorkbook == wb {
					s.lastExcelRaw = updated
				}
				s.mu.Unlock()
			} else {
				job.add(SyncEvent{Timestamp: time.Now().Format("15:04:05"), Status: "error", Message: "could not write statuses back to the workbook: " + err.Error()})
			}
		}
		now := time.Now().UTC()
		job.mu.Lock()
		job.finished = &now
		job.mu.Unlock()
	}()
	return job, nil
}

func (s *Server) currentJob() *syncJob {
	s.mu.RLock()
	defer s.mu.RUnlock()
	return s.job
}

func (s *Server) handleSyncStatus(w http.ResponseWriter, r *http.Request) {
	job := s.currentJob()
	if job == nil {
		writeJSON(w, http.StatusOK, map[string]any{"running": false})
		return
	}
	since := 0
	if v := r.URL.Query().Get("since"); v != "" {
		_, _ = fmt.Sscanf(v, "%d", &since)
	}
	out := job.snapshot(since)
	out["stats"] = s.vault.Stats(s.vault.ActiveEnv())
	writeJSON(w, http.StatusOK, out)
}

func (s *Server) handleSyncCancel(w http.ResponseWriter, r *http.Request) {
	job := s.currentJob()
	if job == nil || !job.running() {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": "no sync is running"})
		return
	}
	job.cancel()
	writeJSON(w, http.StatusOK, map[string]any{"ok": true})
}

// QueueEnv is the environment the drip queue worker may run now. Production items wait until prod writes are unlocked
// in this session, so a restart never publishes queued prod content before the founder confirms the project ID again.
func (s *Server) QueueEnv() EnvName {
	prof := s.vault.ActiveProfile()
	if prof.Name != EnvProd {
		return prof.Name
	}
	s.mu.RLock()
	unlocked := s.prodConfirmed != "" && s.prodConfirmed == prof.ProjectID
	s.mu.RUnlock()
	if !unlocked {
		return ""
	}
	return EnvProd
}
