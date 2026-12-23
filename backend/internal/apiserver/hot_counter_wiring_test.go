package apiserver

import (
	"context"
	"errors"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/hotcount"
)

func TestHotCounterStep(t *testing.T) {
	calls := 0
	step := func(readOnly bool, err error, panics bool) hotCounterStep {
		return hotCounterStep{readOnly: readOnly, log: quietLog(), fold: func(context.Context) (hotcount.Result, error) {
			calls++
			if panics {
				panic("boom")
			}
			return hotcount.Result{Folded: 1}, err
		}}
	}
	for _, c := range []struct {
		name    string
		s       hotCounterStep
		calls   int
		wantErr bool
	}{
		{"folds", step(false, nil, false), 1, false},
		{"read-only writes nothing", step(true, nil, false), 0, false},
		{"an error is returned", step(false, errors.New("down"), false), 1, true},
		{"a panic is an error", step(false, nil, true), 1, true},
	} {
		calls = 0
		if err := c.s.run(context.Background()); (err != nil) != c.wantErr || calls != c.calls {
			t.Errorf("%s: %v after %d folds", c.name, err, calls)
		}
	}

	// On the tick the route's status stays the inner handler's, and a failed fold does not change it.
	inner := http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) { w.WriteHeader(http.StatusAccepted) })
	w := httptest.NewRecorder()
	withHotCounterFold(inner, step(false, errors.New("down"), false), "p", time.Now).ServeHTTP(w, httptest.NewRequest(http.MethodPost, "/", nil))
	if w.Code != http.StatusAccepted {
		t.Errorf("status = %d, want the inner handler's", w.Code)
	}
}

func TestHotFamiliesAreDistinct(t *testing.T) {
	seen := map[string]bool{}
	for _, f := range hotFamilies {
		if f.Name == "" || f.Collection == "" || f.Field == "" || seen[f.Name] {
			t.Errorf("family %+v is incomplete or repeats a name", f)
		}
		seen[f.Name] = true
	}
}
