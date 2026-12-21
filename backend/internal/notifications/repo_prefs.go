package notifications

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

const (
	settingsCollection = "settings"
	// notificationPrefsDoc is the document id under users/{uid}/settings.
	notificationPrefsDoc = "notifications"
)

// prefsDoc is users/{uid}/settings/notifications. PushOff lists the switched-off groups, so an absent document, an
// empty list and a group added later all mean "on".
type prefsDoc struct {
	PushOff   []string  `firestore:"pushOff"`
	UpdatedAt time.Time `firestore:"updatedAt"`
	// Quiet hours and the pause (P1-9): absent on documents written before them, which read as off.
	QuietOn     bool      `firestore:"quietOn,omitempty"`
	QuietStart  int       `firestore:"quietStart,omitempty"`
	QuietEnd    int       `firestore:"quietEnd,omitempty"`
	QuietZone   string    `firestore:"quietZone,omitempty"`
	PausedUntil time.Time `firestore:"pausedUntil,omitempty"`
	DigestMode  string    `firestore:"digestMode,omitempty"`
}

func (d prefsDoc) prefs() Prefs {
	p := PrefsFromOff(d.PushOff)
	if d.QuietOn {
		p.Quiet = QuietHours{Enabled: true, StartMinute: d.QuietStart, EndMinute: d.QuietEnd, Zone: d.QuietZone}
	}
	p.PausedUntil = utcMicros(d.PausedUntil)
	switch DigestMode(d.DigestMode) {
	case DigestDaily, DigestWeekly:
		p.Digest = DigestMode(d.DigestMode)
	default:
		p.Digest = DigestOff
	}
	return p
}

var _ PrefsRepo = (*FirestoreRepo)(nil)

func (r *FirestoreRepo) prefsRef(uid string) (*firestore.DocumentRef, error) {
	if !ids.ValidUID(uid) {
		return nil, fmt.Errorf("notifications: invalid uid for prefs")
	}
	return r.client.Collection(usersCollection).Doc(uid).Collection(settingsCollection).Doc(notificationPrefsDoc), nil
}

// GetPrefs implements PrefsRepo.
func (r *FirestoreRepo) GetPrefs(ctx context.Context, uid string) (Prefs, error) {
	ref, err := r.prefsRef(uid)
	if err != nil {
		return Prefs{}, err
	}
	snap, err := ref.Get(ctx)
	if status.Code(err) == codes.NotFound {
		return DefaultPrefs(), nil
	}
	if err != nil {
		return Prefs{}, fmt.Errorf("notifications: get prefs: %w", err)
	}
	var d prefsDoc
	if err := snap.DataTo(&d); err != nil {
		return Prefs{}, fmt.Errorf("notifications: decode prefs: %w", err)
	}
	return d.prefs(), nil
}

var errPrefsKeyReused = errors.New("notifications: preferences key reused")

func (r *FirestoreRepo) MergePrefs(ctx context.Context, uid, key string, u PrefsUpdate, now time.Time) (Prefs, error) {
	data, err := json.Marshal(u)
	if err != nil {
		return Prefs{}, err
	}
	p, _, err := r.writePrefs(ctx, uid, key, idempotency.HashRequest(string(data)), now, func(cur Prefs) Prefs { return u.merge(cur, now) })
	return p, err
}

// SetPrefs is the full replacement used by internal callers without a client request.
func (r *FirestoreRepo) SetPrefs(ctx context.Context, uid string, p Prefs, now time.Time) (bool, error) {
	_, changed, err := r.writePrefs(ctx, uid, "", "", now, func(Prefs) Prefs { return p })
	return changed, err
}

func (r *FirestoreRepo) writePrefs(ctx context.Context, uid, key, hash string, now time.Time, apply func(Prefs) Prefs) (Prefs, bool, error) {
	ref, err := r.prefsRef(uid)
	if err != nil {
		return Prefs{}, false, err
	}
	const rpc = "UpdateNotificationPrefs"
	idem := idempotency.New(r.client)
	full := idempotency.Key(uid, rpc, key)
	var result Prefs
	var changed bool
	err = r.client.RunTransaction(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		changed = false
		cur := DefaultPrefs()
		snap, err := tx.Get(ref)
		if err == nil {
			var d prefsDoc
			if err := snap.DataTo(&d); err != nil {
				return err
			}
			cur = d.prefs()
		} else if status.Code(err) != codes.NotFound {
			return err
		}
		b := store.NewFirestoreTxBatch(tx)
		if key != "" {
			rec, err := idem.Get(ctx, tx, full)
			if err == nil {
				if rec.RequestHash != hash {
					return errPrefsKeyReused
				}
				result = cur
				return nil
			}
			if !errors.Is(err, idempotency.ErrNotFound) {
				return err
			}
			idem.Put(b, full, idempotency.Record{UID: uid, RPC: rpc, RequestHash: hash, ExpireAt: now.Add(idempotency.TTL)})
		}
		result = apply(cur)
		result.PausedUntil = utcMicros(result.PausedUntil)
		changed = cur != result
		if changed {
			b.Set(ref, encodePrefs(result, now))
		}
		return b.Err()
	})
	return result, changed, err
}

func encodePrefs(p Prefs, now time.Time) prefsDoc {
	off := p.Off()
	if off == nil {
		off = []string{}
	}
	doc := prefsDoc{PushOff: off, UpdatedAt: now.UTC(), PausedUntil: p.PausedUntil, DigestMode: string(p.Digest)}
	if p.Quiet.Enabled {
		doc.QuietOn, doc.QuietStart, doc.QuietEnd, doc.QuietZone = true, p.Quiet.StartMinute, p.Quiet.EndMinute, p.Quiet.Zone
	}
	return doc
}
