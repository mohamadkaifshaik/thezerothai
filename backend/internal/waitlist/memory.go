package waitlist

import (
	"context"
	"sync"
	"time"
)

// MemoryStore is an in-process Store and Admin for tests and ENV=local without the emulator.
type MemoryStore struct {
	mu      sync.Mutex
	entries map[string]Entry
	// Err, when set, is returned by every call (to exercise error paths).
	Err error
}

// NewMemoryStore returns an empty MemoryStore.
func NewMemoryStore() *MemoryStore { return &MemoryStore{entries: map[string]Entry{}} }

func (m *MemoryStore) Join(_ context.Context, s Signup, now time.Time) (Outcome, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.Err != nil {
		return Outcome{}, m.Err
	}
	var existing *Entry
	if e, ok := m.entries[DocID(s.Email)]; ok {
		existing = &e
	}
	next, out := applyJoin(existing, s, now)
	m.entries[DocID(s.Email)] = next
	return out, nil
}

func (m *MemoryStore) snapshot() []Entry {
	out := make([]Entry, 0, len(m.entries))
	for _, e := range m.entries {
		out = append(out, e)
	}
	return out
}

func (m *MemoryStore) Pending(_ context.Context, store Platform) ([]Entry, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.Err != nil {
		return nil, m.Err
	}
	return pending(m.snapshot(), store), nil
}

func (m *MemoryStore) MarkNotified(_ context.Context, store Platform, emails []string, now time.Time) (int, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.Err != nil {
		return 0, m.Err
	}
	changed := 0
	for _, email := range emails {
		norm, err := NormalizeEmail(email)
		if err != nil {
			continue
		}
		e, ok := m.entries[DocID(norm)]
		if !ok {
			continue
		}
		if next, ok := applyNotified(e, store, now); ok {
			m.entries[DocID(norm)] = next
			changed++
		}
	}
	return changed, nil
}

func (m *MemoryStore) Summary(context.Context) (Summary, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.Err != nil {
		return Summary{}, m.Err
	}
	return summarize(m.snapshot()), nil
}

func (m *MemoryStore) Counts(context.Context) (map[Platform]int, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.Err != nil {
		return nil, m.Err
	}
	return counts(m.snapshot()), nil
}

func (m *MemoryStore) Remove(_ context.Context, email string) (bool, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.Err != nil {
		return false, m.Err
	}
	norm, err := NormalizeEmail(email)
	if err != nil {
		return false, err
	}
	if _, ok := m.entries[DocID(norm)]; !ok {
		return false, nil
	}
	delete(m.entries, DocID(norm))
	return true, nil
}

// Get returns the stored entry for an email (tests).
func (m *MemoryStore) Get(email string) (Entry, bool) {
	m.mu.Lock()
	defer m.mu.Unlock()
	norm, _ := NormalizeEmail(email)
	e, ok := m.entries[DocID(norm)]
	return e, ok
}
