package ticks

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"

	"connectrpc.com/connect"
	"google.golang.org/protobuf/proto"
	"google.golang.org/protobuf/types/known/structpb"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	graphv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/graph/v1"
	identityv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1"
	notificationsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/notifications/v1"
	postsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1"
	timelinev1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/timeline/v1"
)

// fakeLookup records every TicksFor call and answers from a fixed table.
type fakeLookup struct {
	mu    sync.Mutex
	calls [][]string
	ticks map[string]Tick
	err   error
}

func (f *fakeLookup) TicksFor(_ context.Context, uids []string) (map[string]Tick, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.calls = append(f.calls, slices.Clone(uids))
	if f.err != nil {
		return nil, f.err
	}
	out := make(map[string]Tick, len(uids))
	for _, u := range uids {
		if t, ok := f.ticks[u]; ok {
			out[u] = t
		}
	}
	return out, nil
}

func (f *fakeLookup) callCount() int {
	f.mu.Lock()
	defer f.mu.Unlock()
	return len(f.calls)
}

// soleCallIDs is the sorted uid set of the only call, failing the test when there was not exactly one.
func (f *fakeLookup) soleCallIDs(t *testing.T) []string {
	t.Helper()
	f.mu.Lock()
	defer f.mu.Unlock()
	if len(f.calls) != 1 {
		t.Fatalf("lookup calls = %d, want 1", len(f.calls))
	}
	ids := slices.Clone(f.calls[0])
	slices.Sort(ids)
	return ids
}

func on(context.Context) bool  { return true }
func off(context.Context) bool { return false }

// standardTicks: u-brand is a brand, u-person a paid subscriber, u-none neither.
func standardTicks() *fakeLookup {
	return &fakeLookup{ticks: map[string]Tick{"u-brand": TickBrand, "u-person": TickPerson}}
}

// capableReq is a request from an app build that understands ticks: it sends the capability header.
func capableReq() *connect.Request[timelinev1.GetHomeTimelineRequest] {
	req := connect.NewRequest(&timelinev1.GetHomeTimelineRequest{})
	req.Header().Set(CapabilityHeader, "2")
	return req
}

// run sends resp through the interceptor as the handler's answer to a capable request.
func run[T any](t *testing.T, lookup Lookup, enabled func(context.Context) bool, log *slog.Logger, resp *T) (connect.AnyResponse, error) {
	t.Helper()
	return runReq(t, lookup, enabled, log, resp, capableReq())
}

// runReq is run with the request given.
func runReq[T any](t *testing.T, lookup Lookup, enabled func(context.Context) bool, log *slog.Logger, resp *T, req connect.AnyRequest) (connect.AnyResponse, error) {
	t.Helper()
	ic := NewInterceptor(lookup, enabled, log)
	next := func(context.Context, connect.AnyRequest) (connect.AnyResponse, error) {
		return connect.NewResponse(resp), nil
	}
	return ic(next)(context.Background(), req)
}

func author(uid string, brand, person bool) *commonv1.AuthorSnapshot {
	return &commonv1.AuthorSnapshot{UserId: uid, Handle: "h", Verified: brand, SubscriptionVerified: person}
}

// wantAuthor checks the two tick fields of a.
func wantAuthor(t *testing.T, where string, a *commonv1.AuthorSnapshot, brand, person bool) {
	t.Helper()
	if a.GetVerified() != brand || a.GetSubscriptionVerified() != person {
		t.Errorf("%s (%s): verified=%v subscription_verified=%v, want %v %v",
			where, a.GetUserId(), a.GetVerified(), a.GetSubscriptionVerified(), brand, person)
	}
}

func homeTimeline() *timelinev1.GetHomeTimelineResponse {
	return &timelinev1.GetHomeTimelineResponse{Posts: []*postsv1.PostView{
		{Post: &postsv1.Post{PostId: "1", Author: author("u-brand", false, true)}},
		{Post: &postsv1.Post{PostId: "2", Author: author("u-person", false, false)}},
		{Post: &postsv1.Post{PostId: "3", Author: author("u-none", true, true)}},
		{Post: &postsv1.Post{PostId: "4", Author: author("u-brand", false, false)}},
	}}
}

func TestTimelineEveryPostAuthorGetsItsTick(t *testing.T) {
	lk := standardTicks()
	resp := homeTimeline()
	if _, err := run(t, lk, on, nil, resp); err != nil {
		t.Fatal(err)
	}
	if got, want := lk.soleCallIDs(t), []string{"u-brand", "u-none", "u-person"}; !slices.Equal(got, want) {
		t.Errorf("lookup ids = %v, want %v (distinct)", got, want)
	}
	p := resp.GetPosts()
	wantAuthor(t, "post 1", p[0].GetPost().GetAuthor(), true, false)
	wantAuthor(t, "post 2", p[1].GetPost().GetAuthor(), false, true)
	wantAuthor(t, "post 3", p[2].GetPost().GetAuthor(), false, false)
	wantAuthor(t, "post 4", p[3].GetPost().GetAuthor(), true, false)
}

func TestNestedAuthorsAreFound(t *testing.T) {
	t.Run("embedded post inside a quote", func(t *testing.T) {
		lk := standardTicks()
		resp := &postsv1.GetPostResponse{Post: &postsv1.PostView{Post: &postsv1.Post{
			PostId:   "1",
			Kind:     postsv1.PostKind_POST_KIND_QUOTE,
			Author:   author("u-none", false, false),
			Embedded: &postsv1.EmbeddedPost{PostId: "0", Author: author("u-person", false, false)},
		}}}
		if _, err := run(t, lk, on, nil, resp); err != nil {
			t.Fatal(err)
		}
		if got, want := lk.soleCallIDs(t), []string{"u-none", "u-person"}; !slices.Equal(got, want) {
			t.Errorf("lookup ids = %v, want %v", got, want)
		}
		wantAuthor(t, "quoter", resp.GetPost().GetPost().GetAuthor(), false, false)
		wantAuthor(t, "embedded", resp.GetPost().GetPost().GetEmbedded().GetAuthor(), false, true)
	})
	t.Run("repeated notification actors", func(t *testing.T) {
		lk := standardTicks()
		resp := &notificationsv1.ListNotificationsResponse{Notifications: []*notificationsv1.Notification{
			{Actors: []*commonv1.AuthorSnapshot{author("u-brand", false, false), author("u-person", false, false)}},
			{Actors: []*commonv1.AuthorSnapshot{author("u-person", true, false)}},
		}}
		if _, err := run(t, lk, on, nil, resp); err != nil {
			t.Fatal(err)
		}
		if got, want := lk.soleCallIDs(t), []string{"u-brand", "u-person"}; !slices.Equal(got, want) {
			t.Errorf("lookup ids = %v, want %v", got, want)
		}
		n := resp.GetNotifications()
		wantAuthor(t, "n0 a0", n[0].GetActors()[0], true, false)
		wantAuthor(t, "n0 a1", n[0].GetActors()[1], false, true)
		wantAuthor(t, "n1 a0", n[1].GetActors()[0], false, true)
	})
	t.Run("user list item", func(t *testing.T) {
		lk := standardTicks()
		resp := &graphv1.ListFollowersResponse{Users: []*graphv1.UserListItem{
			{User: author("u-brand", false, false)},
			{User: author("u-none", false, true)},
		}}
		if _, err := run(t, lk, on, nil, resp); err != nil {
			t.Fatal(err)
		}
		if got, want := lk.soleCallIDs(t), []string{"u-brand", "u-none"}; !slices.Equal(got, want) {
			t.Errorf("lookup ids = %v, want %v", got, want)
		}
		wantAuthor(t, "user 0", resp.GetUsers()[0].GetUser(), true, false)
		wantAuthor(t, "user 1", resp.GetUsers()[1].GetUser(), false, false)
	})
}

func TestIdentityProfileGetsVerifiedAndSubscriptionVerified(t *testing.T) {
	for _, tc := range []struct {
		uid           string
		brand, person bool
	}{{"u-brand", true, false}, {"u-person", false, true}, {"u-none", false, false}} {
		lk := standardTicks()
		resp := &identityv1.GetProfileResponse{Profile: &identityv1.Profile{UserId: tc.uid, Verified: !tc.brand, SubscriptionVerified: !tc.person}}
		if _, err := run(t, lk, on, nil, resp); err != nil {
			t.Fatal(err)
		}
		if got := lk.soleCallIDs(t); !slices.Equal(got, []string{tc.uid}) {
			t.Errorf("%s: lookup ids = %v", tc.uid, got)
		}
		p := resp.GetProfile()
		if p.GetVerified() != tc.brand || p.GetSubscriptionVerified() != tc.person {
			t.Errorf("%s: verified=%v subscription_verified=%v, want %v %v", tc.uid, p.GetVerified(), p.GetSubscriptionVerified(), tc.brand, tc.person)
		}
	}
}

func TestFlagOffClearsBothFieldsAndDoesNoLookup(t *testing.T) {
	lk := standardTicks()
	resp := homeTimeline()
	resp.Posts[0].Post.Author.Verified = true // a stale frozen copy
	resp.Posts[0].Post.Embedded = &postsv1.EmbeddedPost{Author: author("u-brand", true, true)}
	if _, err := run(t, lk, off, nil, resp); err != nil {
		t.Fatal(err)
	}
	if n := lk.callCount(); n != 0 {
		t.Errorf("lookup calls = %d, want 0", n)
	}
	for _, pv := range resp.GetPosts() {
		wantAuthor(t, "post", pv.GetPost().GetAuthor(), false, false)
		if e := pv.GetPost().GetEmbedded(); e != nil {
			wantAuthor(t, "embedded", e.GetAuthor(), false, false)
		}
	}

	prof := &identityv1.GetMeResponse{Profile: &identityv1.Profile{UserId: "u-brand", Verified: true, SubscriptionVerified: true}}
	if _, err := run(t, lk, off, nil, prof); err != nil {
		t.Fatal(err)
	}
	if prof.GetProfile().GetVerified() || prof.GetProfile().GetSubscriptionVerified() {
		t.Errorf("profile ticks not cleared with the flag off: %v", prof.GetProfile())
	}
	if n := lk.callCount(); n != 0 {
		t.Errorf("lookup calls = %d, want 0", n)
	}
}

// An app build that does not send the capability header draws ticks in the wrong colours, so its requests are served
// exactly as with the flag off: both fields false everywhere (stale stored values included), no lookup, no log, and
// the flag is not even read.
func TestRequestWithoutTheCapabilityHeaderGetsNoTicksAndNoLookup(t *testing.T) {
	lk := standardTicks()
	var buf bytes.Buffer
	log := slog.New(slog.NewTextHandler(&buf, nil))
	flagReads := 0
	enabled := func(context.Context) bool { flagReads++; return true }

	resp := homeTimeline()
	resp.Posts[0].Post.Author.Verified = true // a stale frozen copy
	resp.Posts[0].Post.Embedded = &postsv1.EmbeddedPost{Author: author("u-brand", true, true)}
	if _, err := runReq(t, lk, enabled, log, resp, connect.NewRequest(&timelinev1.GetHomeTimelineRequest{})); err != nil {
		t.Fatal(err)
	}
	for _, pv := range resp.GetPosts() {
		wantAuthor(t, "post", pv.GetPost().GetAuthor(), false, false)
		if e := pv.GetPost().GetEmbedded(); e != nil {
			wantAuthor(t, "embedded", e.GetAuthor(), false, false)
		}
	}

	prof := &identityv1.GetMeResponse{Profile: &identityv1.Profile{UserId: "u-brand", Verified: true, SubscriptionVerified: true}}
	if _, err := runReq(t, lk, enabled, log, prof, connect.NewRequest(&identityv1.GetMeRequest{})); err != nil {
		t.Fatal(err)
	}
	if prof.GetProfile().GetVerified() || prof.GetProfile().GetSubscriptionVerified() {
		t.Errorf("profile ticks not cleared without the capability header: %v", prof.GetProfile())
	}

	if n := lk.callCount(); n != 0 {
		t.Errorf("lookup calls = %d, want 0", n)
	}
	if flagReads != 0 {
		t.Errorf("flag read %d times, want 0 (the header is checked first)", flagReads)
	}
	if out := buf.String(); out != "" {
		t.Errorf("log = %q, want nothing", out)
	}
}

// Only exactly "2" is capable; any other value, the "1" of builds with the old colours included, is treated like no header
// at all.
func TestCapabilityValueOtherThanTwoIsNotCapable(t *testing.T) {
	for _, v := range []string{"1", "3", "", " 2", "2 ", "true", "02"} {
		h := http.Header{}
		h.Set(CapabilityHeader, v)
		if Capable(h) {
			t.Errorf("Capable(%q) = true, want false", v)
		}

		lk := standardTicks()
		resp := homeTimeline()
		req := connect.NewRequest(&timelinev1.GetHomeTimelineRequest{})
		req.Header()[CapabilityHeader] = []string{v} // raw, so Set cannot trim or drop it
		if _, err := runReq(t, lk, on, nil, resp, req); err != nil {
			t.Fatal(err)
		}
		if n := lk.callCount(); n != 0 {
			t.Errorf("value %q: lookup calls = %d, want 0", v, n)
		}
		for _, pv := range resp.GetPosts() {
			wantAuthor(t, fmt.Sprintf("value %q", v), pv.GetPost().GetAuthor(), false, false)
		}
	}
	if Capable(nil) || Capable(http.Header{}) {
		t.Error("an absent header is capable, want not")
	}
	// The app sends the header name in lowercase; Go canonicalises it.
	h := http.Header{}
	h.Set("x-dz-ticks", "2")
	if !Capable(h) {
		t.Error(`Capable(x-dz-ticks: 2) = false, want true`)
	}
}

func TestLookupErrorServesTheResponseWithNoTicks(t *testing.T) {
	lk := standardTicks()
	// A lookup error may quote a document path; the log must still carry no user id.
	lk.err = errors.New("firestore unavailable: users/u-person")
	var buf bytes.Buffer
	log := slog.New(slog.NewTextHandler(&buf, nil))
	resp := homeTimeline()
	got, err := run(t, lk, on, log, resp)
	if err != nil {
		t.Fatalf("err = %v, want the response served", err)
	}
	if got == nil || got.Any() != proto.Message(resp) {
		t.Fatalf("response = %v, want the handler's", got)
	}
	for _, pv := range resp.GetPosts() {
		wantAuthor(t, "post", pv.GetPost().GetAuthor(), false, false)
	}
	out := buf.String()
	if c := strings.Count(out, "\n"); c != 1 {
		t.Errorf("log lines = %d, want 1:\n%s", c, out)
	}
	if !strings.Contains(out, "level=WARN") || !strings.Contains(out, "firestore unavailable") {
		t.Errorf("log = %q, want one warn with the error", out)
	}
	if strings.Contains(out, "u-") {
		t.Errorf("log = %q carries user ids", out)
	}
}

// A lookup that fails because the caller went away is not a warning: the response is still cleared and served, and
// nothing is logged.
func TestCancelledRequestLookupErrorIsNotLogged(t *testing.T) {
	lk := standardTicks()
	lk.err = context.Canceled
	var buf bytes.Buffer
	log := slog.New(slog.NewTextHandler(&buf, nil))
	resp := homeTimeline()
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	next := func(context.Context, connect.AnyRequest) (connect.AnyResponse, error) {
		return connect.NewResponse(resp), nil
	}
	got, err := NewInterceptor(lk, on, log)(next)(ctx, capableReq())
	if err != nil {
		t.Fatalf("err = %v, want the response served", err)
	}
	if got == nil || got.Any() != proto.Message(resp) {
		t.Fatalf("response = %v, want the handler's", got)
	}
	for _, pv := range resp.GetPosts() {
		wantAuthor(t, "post", pv.GetPost().GetAuthor(), false, false)
	}
	if lk.callCount() != 1 {
		t.Errorf("lookup calls = %d, want 1", lk.callCount())
	}
	if out := buf.String(); out != "" {
		t.Errorf("log = %q, want nothing for a cancelled request", out)
	}
}

// blockingLookup answers only when its ctx is done (or the test ends), like a Firestore read that hangs.
type blockingLookup struct{ release chan struct{} }

func (b blockingLookup) TicksFor(ctx context.Context, uids []string) (map[string]Tick, error) {
	select {
	case <-ctx.Done():
		return nil, fmt.Errorf("users/%s: %w", uids[0], ctx.Err())
	case <-b.release:
		return nil, errors.New("released by the test")
	}
}

// A slow lookup is cut off by the interceptor's own time limit: the response is served on time without ticks, and
// because the request itself was not cancelled, the timeout is one warning.
func TestSlowLookupIsBoundedAndServedWithoutTicks(t *testing.T) {
	lk := blockingLookup{release: make(chan struct{})}
	t.Cleanup(func() { close(lk.release) })
	var buf bytes.Buffer
	log := slog.New(slog.NewTextHandler(&buf, nil))
	resp := homeTimeline()
	resp.Posts[1].Post.Author.SubscriptionVerified = true
	next := func(context.Context, connect.AnyRequest) (connect.AnyResponse, error) {
		return connect.NewResponse(resp), nil
	}
	ic := newInterceptor(lk, on, log, 20*time.Millisecond)
	type result struct {
		resp connect.AnyResponse
		err  error
	}
	done := make(chan result, 1)
	start := time.Now()
	go func() {
		got, err := ic(next)(context.Background(), capableReq())
		done <- result{got, err}
	}()
	var r result
	select {
	case r = <-done:
	case <-time.After(time.Second):
		t.Fatal("interceptor still waiting on the lookup after 1 s")
	}
	if elapsed := time.Since(start); elapsed > 500*time.Millisecond {
		t.Errorf("served after %v, want well under 1 s", elapsed)
	}
	if r.err != nil {
		t.Fatalf("err = %v, want the response served", r.err)
	}
	if r.resp == nil || r.resp.Any() != proto.Message(resp) {
		t.Fatalf("response = %v, want the handler's", r.resp)
	}
	for _, pv := range resp.GetPosts() {
		wantAuthor(t, "post", pv.GetPost().GetAuthor(), false, false)
	}
	out := buf.String()
	if c := strings.Count(out, "\n"); c != 1 || !strings.Contains(out, "level=WARN") {
		t.Errorf("log = %q, want exactly one warning", out)
	}
	if strings.Contains(out, "u-") {
		t.Errorf("log = %q carries user ids", out)
	}
}

func TestEmptyUserIDGetsNoTickAndNoLookup(t *testing.T) {
	lk := &fakeLookup{ticks: map[string]Tick{"": TickBrand}}
	resp := &graphv1.ListFollowersResponse{Users: []*graphv1.UserListItem{{User: author("", true, true)}}}
	if _, err := run(t, lk, on, nil, resp); err != nil {
		t.Fatal(err)
	}
	if n := lk.callCount(); n != 0 {
		t.Errorf("lookup calls = %d, want 0", n)
	}
	wantAuthor(t, "empty", resp.GetUsers()[0].GetUser(), false, false)

	// Mixed with a real id, only the real one is sent.
	lk = standardTicks()
	resp = &graphv1.ListFollowersResponse{Users: []*graphv1.UserListItem{{User: author("", true, true)}, {User: author("u-person", false, false)}}}
	if _, err := run(t, lk, on, nil, resp); err != nil {
		t.Fatal(err)
	}
	if got := lk.soleCallIDs(t); !slices.Equal(got, []string{"u-person"}) {
		t.Errorf("lookup ids = %v, want [u-person]", got)
	}
	wantAuthor(t, "empty", resp.GetUsers()[0].GetUser(), false, false)
	wantAuthor(t, "person", resp.GetUsers()[1].GetUser(), false, true)
}

func TestResponseTypeWithNoAuthorIsNotWalked(t *testing.T) {
	lk := standardTicks()
	resp := &notificationsv1.GetNotificationPrefsResponse{Prefs: &notificationsv1.NotificationPrefs{}}
	before := proto.Clone(resp)
	for _, enabled := range []func(context.Context) bool{on, off} {
		if _, err := run(t, lk, enabled, nil, resp); err != nil {
			t.Fatal(err)
		}
	}
	if n := lk.callCount(); n != 0 {
		t.Errorf("lookup calls = %d, want 0", n)
	}
	if !proto.Equal(resp, before) {
		t.Errorf("response changed: %v", resp)
	}

	var w walker
	md := resp.ProtoReflect().Descriptor()
	if w.reachable(md) {
		t.Fatalf("%s reported as reaching an author", md.FullName())
	}
	if v, ok := w.reach.Load(md.FullName()); !ok || v.(bool) {
		t.Errorf("reachability of %s not cached as false (cached=%v, %v)", md.FullName(), ok, v)
	}
	// The pass-through of an unreachable type costs no allocation once its reachability is cached.
	cresp := connect.NewResponse(resp)
	ic := NewInterceptor(lk, on, nil)(func(context.Context, connect.AnyRequest) (connect.AnyResponse, error) { return cresp, nil })
	req := connect.NewRequest(&notificationsv1.GetNotificationPrefsRequest{})
	ctx := context.Background()
	if _, err := ic(ctx, req); err != nil {
		t.Fatal(err)
	}
	if a := testing.AllocsPerRun(100, func() { _, _ = ic(ctx, req) }); a != 0 {
		t.Errorf("allocations per unreachable response = %v, want 0", a)
	}

	home := (&timelinev1.GetHomeTimelineResponse{}).ProtoReflect().Descriptor()
	if !w.reachable(home) {
		t.Errorf("%s reported as not reaching an author", home.FullName())
	}
	if v, ok := w.reach.Load(home.FullName()); !ok || !v.(bool) {
		t.Errorf("reachability of %s not cached as true", home.FullName())
	}
}

func TestSelfReferentialTypesTerminate(t *testing.T) {
	var w walker
	// google.protobuf.Value -> Struct -> map<string, Value>, Value -> ListValue -> repeated Value.
	if w.reachable((&structpb.Value{}).ProtoReflect().Descriptor()) {
		t.Error("structpb.Value reported as reaching an author")
	}
	// A recursive type that does reach one: posts carry polls, embeds and threads; whatever cycles exist, the answer
	// must be true and must terminate.
	if !w.reachable((&postsv1.GetThreadResponse{}).ProtoReflect().Descriptor()) {
		t.Error("GetThreadResponse reported as not reaching an author")
	}
}

func TestErrorResponsePassesThroughUntouched(t *testing.T) {
	lk := standardTicks()
	resp := homeTimeline()
	before := proto.Clone(resp)
	handlerErr := connect.NewError(connect.CodeNotFound, errors.New("gone"))
	ic := NewInterceptor(lk, on, nil)
	next := func(context.Context, connect.AnyRequest) (connect.AnyResponse, error) {
		return connect.NewResponse(resp), handlerErr
	}
	_, err := ic(next)(context.Background(), capableReq())
	if err != handlerErr {
		t.Errorf("err = %v, want the handler's", err)
	}
	if n := lk.callCount(); n != 0 {
		t.Errorf("lookup calls = %d, want 0", n)
	}
	if !proto.Equal(resp, before) {
		t.Error("response changed on an error")
	}
}

func TestConcurrentResponsesAreSafe(t *testing.T) {
	lk := standardTicks()
	ic := NewInterceptor(lk, on, nil)
	var wg sync.WaitGroup
	for i := 0; i < 16; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			resp := homeTimeline()
			next := func(context.Context, connect.AnyRequest) (connect.AnyResponse, error) {
				return connect.NewResponse(resp), nil
			}
			if _, err := ic(next)(context.Background(), capableReq()); err != nil {
				t.Error(err)
				return
			}
			wantAuthor(t, "post 1", resp.GetPosts()[0].GetPost().GetAuthor(), true, false)
		}()
	}
	wg.Wait()
}
