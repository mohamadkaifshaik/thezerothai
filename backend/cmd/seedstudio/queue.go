package main

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"sync"
	"time"
)

type queueFile struct {
	Paused bool        `json:"paused"`
	Items  []QueueItem `json:"items"`
}

// DripQueue persists scheduled non-SchedulePost items (community posts, polls, GIFs,
// replies, quotes, articles, interactions) in .seedstudio/queue.json and executes them when due.
type DripQueue struct {
	mu     sync.Mutex
	path   string
	data   queueFile
	execFn func(ctx context.Context, item *QueueItem) (string, error)
}

func OpenDripQueue(dir string) (*DripQueue, error) {
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return nil, err
	}
	q := &DripQueue{
		path: filepath.Join(dir, "queue.json"),
		data: queueFile{Paused: false, Items: []QueueItem{}},
	}
	raw, err := os.ReadFile(q.path)
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			if saveErr := q.saveLocked(); saveErr != nil {
				return nil, saveErr
			}
			return q, nil
		}
		return nil, fmt.Errorf("read queue: %w", err)
	}
	if err := json.Unmarshal(raw, &q.data); err != nil {
		return nil, fmt.Errorf("parse queue: %w", err)
	}
	// An item still "running" was cut off by a crash or shutdown mid-call, so it may or may not have reached the API.
	// Mark it failed rather than leave it stuck: the founder checks the account and presses Retry (the idempotency
	// key makes a retry of a call that did land a no-op).
	interrupted := false
	for i := range q.data.Items {
		if q.data.Items[i].Status == "running" {
			q.data.Items[i].Status = "failed"
			q.data.Items[i].LastError = "interrupted while running (Seed Studio stopped); check the account, then Retry"
			interrupted = true
		}
	}
	if interrupted {
		if err := q.saveLocked(); err != nil {
			return nil, err
		}
	}
	return q, nil
}

func (q *DripQueue) SetExecutor(fn func(ctx context.Context, item *QueueItem) (string, error)) {
	q.mu.Lock()
	defer q.mu.Unlock()
	q.execFn = fn
}

func (q *DripQueue) saveLocked() error {
	raw, err := json.MarshalIndent(q.data, "", "  ")
	if err != nil {
		return err
	}
	tmp := q.path + ".tmp"
	if err := os.WriteFile(tmp, raw, 0o600); err != nil {
		return err
	}
	return os.Rename(tmp, q.path)
}

func (q *DripQueue) Enqueue(item QueueItem) (QueueItem, error) {
	q.mu.Lock()
	defer q.mu.Unlock()
	if item.ID == "" {
		item.ID = fmt.Sprintf("q_%d", time.Now().UnixNano())
	}
	// Deduplicate by (env, kind, sourceRowID) if already pending/running/done.
	if item.SourceRowID != "" {
		for _, existing := range q.data.Items {
			if existing.Env == item.Env && existing.Kind == item.Kind && existing.SourceRowID == item.SourceRowID &&
				(existing.Status == "pending" || existing.Status == "running" || existing.Status == "done") {
				return existing, nil
			}
		}
	}
	item.Status = "pending"
	item.CreatedAt = time.Now().UTC()
	q.data.Items = append(q.data.Items, item)
	if err := q.saveLocked(); err != nil {
		return QueueItem{}, err
	}
	return item, nil
}

func (q *DripQueue) Snapshot(env EnvName) (bool, []QueueItem) {
	q.mu.Lock()
	defer q.mu.Unlock()
	out := make([]QueueItem, 0)
	for _, it := range q.data.Items {
		if env == "" || it.Env == env {
			out = append(out, it)
		}
	}
	sort.Slice(out, func(i, j int) bool { return out[i].DueAt.Before(out[j].DueAt) })
	return q.data.Paused, out
}

// Item returns a copy of one queue item.
func (q *DripQueue) Item(id string) (QueueItem, bool) {
	q.mu.Lock()
	defer q.mu.Unlock()
	for _, it := range q.data.Items {
		if it.ID == id {
			return it, true
		}
	}
	return QueueItem{}, false
}

func (q *DripQueue) SetPaused(paused bool) error {
	q.mu.Lock()
	defer q.mu.Unlock()
	q.data.Paused = paused
	return q.saveLocked()
}

// errNotPending is returned for an item whose status does not allow the requested change.
var errNotPending = errors.New("not pending")

// Cancel stops a pending item. A running or done item is left alone: marking a done item cancelled would let
// Enqueue's dedupe accept the same row again and post it twice.
func (q *DripQueue) Cancel(id string) error {
	q.mu.Lock()
	defer q.mu.Unlock()
	for i := range q.data.Items {
		if q.data.Items[i].ID == id {
			if st := q.data.Items[i].Status; st != "pending" {
				return fmt.Errorf("queue item %q is %s; only a pending item can be cancelled", id, st)
			}
			q.data.Items[i].Status = "cancelled"
			return q.saveLocked()
		}
	}
	return fmt.Errorf("queue item %q not found", id)
}

// CancelPendingForEnv cancels every pending item of one environment and returns how many it cancelled.
func (q *DripQueue) CancelPendingForEnv(env EnvName) int {
	q.mu.Lock()
	defer q.mu.Unlock()
	n := 0
	for i := range q.data.Items {
		if q.data.Items[i].Env == env && q.data.Items[i].Status == "pending" {
			q.data.Items[i].Status = "cancelled"
			n++
		}
	}
	if n > 0 {
		_ = q.saveLocked()
	}
	return n
}

// Retry puts a failed or cancelled item back in the queue, due now. A running item is not reset, so it cannot be
// started a second time while its first call is still in flight.
func (q *DripQueue) Retry(id string) error {
	q.mu.Lock()
	defer q.mu.Unlock()
	for i := range q.data.Items {
		if q.data.Items[i].ID == id {
			if st := q.data.Items[i].Status; st != "failed" && st != "cancelled" {
				return fmt.Errorf("queue item %q is %s; only a failed or cancelled item can be retried", id, st)
			}
			q.data.Items[i].Status = "pending"
			q.data.Items[i].LastError = ""
			q.data.Items[i].DueAt = time.Now().UTC()
			return q.saveLocked()
		}
	}
	return fmt.Errorf("queue item %q not found", id)
}

// RunNow executes a specific queue item immediately regardless of DueAt.
func (q *DripQueue) RunNow(ctx context.Context, id string) (QueueItem, error) {
	q.mu.Lock()
	idx := -1
	for i := range q.data.Items {
		if q.data.Items[i].ID == id {
			idx = i
			break
		}
	}
	if idx < 0 {
		q.mu.Unlock()
		return QueueItem{}, fmt.Errorf("queue item %q not found", id)
	}
	fn := q.execFn
	if fn == nil {
		q.mu.Unlock()
		return QueueItem{}, fmt.Errorf("queue executor not configured")
	}
	// Only a pending item may start. The worker picks its due IDs and runs them later, so without this check a
	// "Run Now" click, a second worker pass or a Cancel in between would run (or re-run) the same item.
	if st := q.data.Items[idx].Status; st != "pending" {
		item := q.data.Items[idx]
		q.mu.Unlock()
		return item, fmt.Errorf("queue item %q is %s: %w", id, st, errNotPending)
	}
	item := q.data.Items[idx]
	q.data.Items[idx].Status = "running"
	q.data.Items[idx].Attempts++
	_ = q.saveLocked()
	q.mu.Unlock()

	resID, err := fn(ctx, &item)
	now := time.Now().UTC()

	q.mu.Lock()
	defer q.mu.Unlock()
	for i := range q.data.Items {
		if q.data.Items[i].ID == id {
			if err != nil {
				q.data.Items[i].Status = "failed"
				q.data.Items[i].LastError = err.Error()
			} else {
				q.data.Items[i].Status = "done"
				q.data.Items[i].ResultID = resID
				q.data.Items[i].LastError = ""
				q.data.Items[i].ExecutedAt = &now
			}
			_ = q.saveLocked()
			return q.data.Items[i], err
		}
	}
	return item, err
}

// ProcessDue runs all pending items whose DueAt <= now for the active environment.
func (q *DripQueue) ProcessDue(ctx context.Context, activeEnv EnvName, isAccountPaused func(EnvName, string) bool) int {
	q.mu.Lock()
	if q.data.Paused || q.execFn == nil {
		q.mu.Unlock()
		return 0
	}
	now := time.Now().UTC()
	var dueIDs []string
	for _, it := range q.data.Items {
		if it.Env == activeEnv && it.Status == "pending" && !it.DueAt.After(now) {
			if isAccountPaused != nil && isAccountPaused(it.Env, it.AccountKey) {
				continue
			}
			dueIDs = append(dueIDs, it.ID)
		}
	}
	q.mu.Unlock()

	ran := 0
	for _, id := range dueIDs {
		if ctx.Err() != nil {
			break
		}
		if _, err := q.RunNow(ctx, id); !errors.Is(err, errNotPending) {
			ran++
		}
	}
	return ran
}

// StartWorker runs a background ticker that processes due drip queue items every 30s.
func (q *DripQueue) StartWorker(ctx context.Context, getActiveEnv func() EnvName, isAccountPaused func(EnvName, string) bool) {
	go func() {
		ticker := time.NewTicker(30 * time.Second)
		defer ticker.Stop()
		for {
			select {
			case <-ctx.Done():
				return
			case <-ticker.C:
				q.ProcessDue(ctx, getActiveEnv(), isAccountPaused)
			}
		}
	}()
}
