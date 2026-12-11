package posts

import (
	"context"
	"errors"
	"reflect"
	"slices"
	"strconv"
	"strings"
	"testing"
	"time"

	storiesv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/stories/v1"
)

func TestExtractLinks(t *testing.T) {
	for _, tt := range []struct {
		text string
		want []string
	}{
		{"no links here, end.of sentence", nil},
		{"Win a phone! https://free-promo.example/claim?utm_source=x.", []string{"https://free-promo.example/claim?utm_source=x"}},
		{"see www.scam.example/login), and HTTPS://Scam.example/login", []string{"http://www.scam.example/login", "HTTPS://Scam.example/login"}},
		{"twice https://a.example https://a.example", []string{"https://a.example"}},
		{"(https://a.example/x)!", []string{"https://a.example/x"}},
	} {
		if got := ExtractLinks(tt.text); !reflect.DeepEqual(got, tt.want) {
			t.Errorf("ExtractLinks(%q) = %q, want %q", tt.text, got, tt.want)
		}
	}
	long := ""
	for i := range MaxScanLinks + 5 {
		long += " https://s" + strconv.Itoa(i) + ".example"
	}
	if n := len(ExtractLinks(long)); n != MaxScanLinks {
		t.Fatalf("got %d links, want the cap %d", n, MaxScanLinks)
	}
}

func TestLinkKeys(t *testing.T) {
	for _, tt := range []struct {
		raw  string
		want []string
	}{
		{"https://www.Promo.Scam.example:8443/claim/?utm_source=ig&utm_medium=x#top",
			[]string{"host:promo.scam.example", "host:scam.example", "url:promo.scam.example/claim"}},
		{"http://scam.example", []string{"host:scam.example"}},
		{"http://scam.example./", []string{"host:scam.example"}},
		{"javascript:alert(1)", nil},
		{"ftp://scam.example/x", nil},
		{"http://192.168.0.1/x", nil},
		{"http://localhost/x", nil},
		{"%%%", nil},
	} {
		if got := LinkKeys(tt.raw); !reflect.DeepEqual(got, tt.want) {
			t.Errorf("LinkKeys(%q) = %q, want %q", tt.raw, got, tt.want)
		}
	}
	// The same page shared with different tracking parameters gives the same keys.
	a, b := LinkKeys("https://scam.example/claim?utm_source=a"), LinkKeys("http://www.scam.example/claim/?fbclid=b")
	if !reflect.DeepEqual(a, b) {
		t.Fatalf("tracking params changed the keys: %q vs %q", a, b)
	}
}

type fakeScams struct {
	flagged map[string]string // key -> story id
	err     error
	calls   int
	keys    []string
}

func (f *fakeScams) MatchScam(_ context.Context, keys []string) (string, error) {
	f.calls++
	f.keys = keys
	if f.err != nil {
		return "", f.err
	}
	for _, k := range keys {
		if id, ok := f.flagged[k]; ok {
			return id, nil
		}
	}
	return "", nil
}

type fakeReputation struct{ calls int }

func (f *fakeReputation) Flagged(context.Context, []string) (bool, error) {
	f.calls++
	return true, nil
}

const scamStory = "4000000000000000001"

func TestCreateLinksScamPost(t *testing.T) {
	e := newCreateEnv()
	scams := &fakeScams{flagged: map[string]string{"host:scam.example": scamStory}}
	rep := &fakeReputation{}
	e.svc.SetScamLinks(scams)
	e.svc.SetLinkReputation(rep)

	p, err := e.create(CreateInput{IdempotencyKey: key1, Text: "Free iPhone 🎁 claim at https://promo.scam.example/win?utm_source=dm"})
	if err != nil {
		t.Fatal(err)
	}
	if p.StoryID != scamStory || e.repo.docs[p.ID].StoryID != scamStory {
		t.Fatalf("post story %q stored %q, want %q", p.StoryID, e.repo.docs[p.ID].StoryID, scamStory)
	}
	if rep.calls != 1 {
		t.Fatalf("reputation hook called %d times", rep.calls)
	}

	clean, err := e.create(CreateInput{IdempotencyKey: key2, Text: "Lovely day at https://park.example/photos"})
	if err != nil || clean.StoryID != "" {
		t.Fatalf("clean post: story %q err %v", clean.StoryID, err)
	}
}

func TestCreateScamCheckFailsOpen(t *testing.T) {
	e := newCreateEnv()
	e.svc.SetScamLinks(&fakeScams{err: errors.New("firestore down")})
	p, err := e.create(CreateInput{IdempotencyKey: key1, Text: "https://scam.example"})
	if err != nil || p.StoryID != "" {
		t.Fatalf("a failed check must not fail or link the post: story %q err %v", p.StoryID, err)
	}
}

func TestCreateScamCheckSkipped(t *testing.T) {
	scams := &fakeScams{flagged: map[string]string{"host:scam.example": scamStory}}
	e := newCreateEnv()
	e.svc.SetScamLinks(scams)
	p, err := e.create(CreateInput{IdempotencyKey: key1, Text: "https://scam.example", FullStoryGloballyOff: true})
	if err != nil || p.StoryID != "" || scams.calls != 0 {
		t.Fatalf("kill switch: story %q calls %d err %v", p.StoryID, scams.calls, err)
	}
	if _, err = e.create(CreateInput{IdempotencyKey: key2, Text: "no links at all"}); err != nil || scams.calls != 0 {
		t.Fatalf("a post without links read the index (%d calls, %v)", scams.calls, err)
	}
}

type fakeSummaries struct {
	got   map[string]StorySummary
	err   error
	calls int
	ids   []string
}

func (f *fakeSummaries) Summaries(_ context.Context, ids []string) (map[string]StorySummary, error) {
	f.calls++
	f.ids = ids
	if f.err != nil {
		return nil, f.err
	}
	out := map[string]StorySummary{}
	for _, id := range ids {
		if s, ok := f.got[id]; ok {
			out[id] = s
		}
	}
	return out, nil
}

func TestHydrateStoriesAndStoryToProto(t *testing.T) {
	const verified, inReview, scam = "s-verified", "s-review", "s-scam"
	sums := &fakeSummaries{got: map[string]StorySummary{
		verified: {StoryID: verified, Title: "Bridge", Status: storiesv1.StoryStatus_STORY_STATUS_VERIFIED, PublishedNodeCount: 2},
		inReview: {StoryID: inReview, Title: "Unreviewed title", Status: storiesv1.StoryStatus_STORY_STATUS_DEVELOPING},
		scam:     {StoryID: scam, Status: storiesv1.StoryStatus_STORY_STATUS_SCAM_WARNING, IsMisleading: true},
	}}
	pv := &Post{ID: "1", Kind: KindPost, StoryID: verified}
	pv2 := &Post{ID: "2", Kind: KindPost, StoryID: verified}
	pr := &Post{ID: "3", Kind: KindPost, StoryID: inReview}
	ps := &Post{ID: "4", Kind: KindPost, StoryID: scam}
	rp := &Post{ID: "5", Kind: KindRepost, StoryID: verified, Embedded: &Embedded{PostID: "4", StoryID: scam}}
	plain := &Post{ID: "6", Kind: KindPost}
	on := pvFlags{}

	vs := HydrateStories(context.Background(), on, sums, ViewerSet{}, pv, pv2, pr, ps, rp, plain, nil)
	if sums.calls != 1 || len(sums.ids) != 3 {
		t.Fatalf("want one batch read of 3 distinct stories, got %d calls ids %q", sums.calls, sums.ids)
	}
	if got := storyToProto(pv, vs); got.GetStatus() != storiesv1.StoryStatus_STORY_STATUS_VERIFIED || got.GetPublishedNodeCount() != 2 {
		t.Fatalf("verified: %v", got)
	}
	// A story with nothing published yet is sent (the menu offers it), without its unreviewed title.
	if got := storyToProto(pr, vs); got.GetStoryId() != inReview || got.GetTitle() != "" || got.GetPublishedNodeCount() != 0 {
		t.Fatalf("in review: %v", got)
	}
	// A repost row reads the original's story from its embed (frozen with the snapshot).
	if got := summaryProto(rp.Embedded.StoryID, vs); got.GetStatus() != storiesv1.StoryStatus_STORY_STATUS_SCAM_WARNING {
		t.Fatalf("embedded story: %v", got)
	}
	if got := storyToProto(ps, vs); got.GetStatus() != storiesv1.StoryStatus_STORY_STATUS_SCAM_WARNING || !got.GetIsMisleading() {
		t.Fatalf("scam warning shows before any published node: %v", got)
	}
	if storyToProto(rp, vs) != nil || storyToProto(plain, vs) != nil {
		t.Fatal("repost rows and posts without a story carry no pill")
	}

	sums.calls = 0
	HydrateStories(context.Background(), on, sums, ViewerSet{}, plain, &Post{ID: "7", Kind: KindRepost, StoryID: verified, Embedded: &Embedded{PostID: "6"}})
	if sums.calls != 0 {
		t.Fatal("a page without stories read the summaries")
	}
	off := HydrateStories(context.Background(), pvFlags{off: map[string]bool{StoryFlagName: true}}, sums, ViewerSet{}, pv)
	if sums.calls != 0 || storyToProto(pv, off) != nil {
		t.Fatal("kill switch must strip the pill without a read")
	}
	if storyToProto(pv, HydrateStories(context.Background(), nil, sums, ViewerSet{}, pv)) != nil {
		t.Fatal("no flag checker: no pill")
	}
	failed := HydrateStories(context.Background(), on, &fakeSummaries{err: errors.New("down")}, ViewerSet{}, pv)
	if storyToProto(pv, failed) != nil {
		t.Fatal("failed read: no pill")
	}
	// The pill survives the bookmarks-only copy like the other hydrated fields.
	if storyToProto(pv, vs.BookmarksOnly()) == nil {
		t.Fatal("BookmarksOnly dropped the story summaries")
	}
}

func TestMisleadingStories(t *testing.T) {
	sums := &fakeSummaries{got: map[string]StorySummary{
		"a": {StoryID: "a", IsMisleading: true},
		"b": {StoryID: "b", Status: storiesv1.StoryStatus_STORY_STATUS_SCAM_WARNING},
		"c": {StoryID: "c", Status: storiesv1.StoryStatus_STORY_STATUS_VERIFIED, PublishedNodeCount: 1},
	}}
	got, err := MisleadingStories(context.Background(), sums,
		&Post{Kind: KindPost, StoryID: "a"}, &Post{Kind: KindPost, StoryID: "b"}, &Post{Kind: KindPost, StoryID: "c"})
	if err != nil || !reflect.DeepEqual(got, map[string]bool{"a": true, "b": true}) {
		t.Fatalf("got %v %v", got, err)
	}
	if got, err = MisleadingStories(context.Background(), sums, &Post{Kind: KindPost}); got != nil || err != nil {
		t.Fatalf("no stories: %v %v", got, err)
	}
}

// A scheduled post is checked on the text it is published with (the draft may have been edited after scheduling), by
// PublishScheduledPostNow and by the sweep alike, and only while FEATURE_FULL_STORY is not globally off.
func TestScheduledPublishRunsScamCheck(t *testing.T) {
	for _, off := range []bool{false, true} {
		e0 := newSchedSvcEnv()
		item := e0.pendingAt(1, e0.clock.Add(time.Hour))
		item.Draft.Text = "Edited after scheduling: claim at https://promo.scam.example/win"
		e, pub := newEditEnv(item)
		e.svc.SetScamLinks(&fakeScams{flagged: map[string]string{"host:scam.example": scamStory}})
		e.svc.SetFullStoryOff(func() bool { return off })
		if _, err := e.svc.PublishScheduledNow(e.ctx(), schedUID, schedKeyFor(1), item.ID, true); err != nil {
			t.Fatal(err)
		}
		want := scamStory
		if off {
			want = ""
		}
		if len(pub.calls) != 1 || pub.calls[0].Draft.StoryID != want {
			t.Fatalf("flag off %v: published with story %q, want %q", off, pub.calls[0].Draft.StoryID, want)
		}
	}
	// Without the flag seam the check is off (fail closed to "no link", never to a wrong link).
	e := newCreateEnv()
	e.svc.SetScamLinks(&fakeScams{flagged: map[string]string{"host:scam.example": scamStory}})
	if got := e.svc.scheduledScamStory(context.Background(), "https://scam.example"); got != "" {
		t.Fatalf("no flag seam: %q", got)
	}
}

// A scam link after ten harmless ones is still scanned, and its url: keys come before every host key.
func TestScamLinkAfterManyLinks(t *testing.T) {
	e := newCreateEnv()
	scams := &fakeScams{flagged: map[string]string{"url:scam.example/claim": scamStory}}
	e.svc.SetScamLinks(scams)
	text := ""
	for i := range 10 {
		text += "https://a.b.c.e" + strconv.Itoa(i) + ".io " // 4 host keys each
	}
	text += "https://scam.example/claim"
	p, err := e.create(CreateInput{IdempotencyKey: key1, Text: text})
	if err != nil {
		t.Fatal(err)
	}
	if p.StoryID != scamStory {
		t.Fatalf("11th link: story %q", p.StoryID)
	}
	keys := scams.keys
	if len(keys) <= 30 {
		t.Fatalf("only %d keys: the test needs more than one 30-key chunk", len(keys))
	}
	lastURL, firstHost := -1, len(keys)
	for i, k := range keys {
		if strings.HasPrefix(k, "url:") {
			lastURL = i
		} else if i < firstHost {
			firstHost = i
		}
	}
	if lastURL > firstHost {
		t.Fatalf("url: keys must come first: %q", keys)
	}
	if !slices.Contains(e.repo.docs[p.ID].LinkKeys, "url:scam.example/claim") {
		t.Fatalf("stored link keys %q", e.repo.docs[p.ID].LinkKeys)
	}
}

type fakeShortLinks struct{ to map[string]string }

func (f fakeShortLinks) ResolveShortLinks(_ context.Context, links []string) []string {
	var out []string
	for _, l := range links {
		if t, ok := f.to[l]; ok {
			out = append(out, t)
		}
	}
	return out
}

// A shortened link is matched as the page it leads to.
func TestShortenedScamLinkIsMatched(t *testing.T) {
	e := newCreateEnv()
	e.svc.SetScamLinks(&fakeScams{flagged: map[string]string{"host:scam.example": scamStory}})
	e.svc.SetShortLinks(fakeShortLinks{to: map[string]string{"https://bit.ly/x1": "https://promo.scam.example/win"}})
	p, err := e.create(CreateInput{IdempotencyKey: key1, Text: "Free phone https://bit.ly/x1"})
	if err != nil || p.StoryID != scamStory {
		t.Fatalf("shortened scam link: story %q err %v", p.StoryID, err)
	}
	clean, err := e.create(CreateInput{IdempotencyKey: key2, Text: "https://bit.ly/unknown"})
	if err != nil || clean.StoryID != "" {
		t.Fatalf("unresolved short link: story %q err %v", clean.StoryID, err)
	}
}

// A query that names the page is part of its key: flagging one video never flags every video, while tracking
// parameters are still dropped and a page flagged without a query matches it with any query.
func TestLinkKeysKeepMeaningfulQuery(t *testing.T) {
	scamVideo := LinkKeys("https://www.youtube.com/watch?v=SCAM&utm_source=x&si=abc")
	other := LinkKeys("https://youtube.com/watch?v=dQw4w9WgXcQ")
	if !slices.Contains(scamVideo, "url:youtube.com/watch?v=SCAM") {
		t.Fatalf("scam video keys %q", scamVideo)
	}
	if slices.Contains(other, "url:youtube.com/watch?v=SCAM") {
		t.Fatalf("another video matched the flagged one: %q", other)
	}
	a, b := LinkKeys("https://forum.example/t?b=2&a=1&fbclid=z"), LinkKeys("https://forum.example/t?a=1&b=2")
	if !reflect.DeepEqual(a, b) {
		t.Fatalf("param order or tracking changed the keys: %q vs %q", a, b)
	}
	if !slices.Contains(LinkKeys("https://scam.example/claim?x=1"), "url:scam.example/claim") {
		t.Fatal("a page flagged without a query must match it with an added query")
	}
}

func TestLinkKeysUsePunycodeHosts(t *testing.T) {
	a, b := LinkKeys("https://pаypal.com/x"), LinkKeys("https://xn--pypal-4ve.com/x")
	if !reflect.DeepEqual(a, b) || !strings.HasPrefix(a[0], "host:xn--") {
		t.Fatalf("unicode %q vs punycode %q", a, b)
	}
}
