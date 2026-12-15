package identity

import (
	"archive/zip"
	"bytes"
	"context"
	"io"
	"maps"
	"net/http"
	"slices"
	"strconv"
	"strings"
	"testing"
	"time"
)

// pagedSection is a PagedExportSection whose value is its pages written one after another.
type pagedSection struct {
	name  string
	pages []string
}

func (s pagedSection) Name() string { return s.name }

func (s pagedSection) WriteSection(_ context.Context, _ string, w io.Writer) error {
	_, err := io.WriteString(w, strings.Join(s.pages, ""))
	return err
}

func (s pagedSection) WriteSectionPage(_ context.Context, _ string, cp []byte, w io.Writer) ([]byte, bool, error) {
	i := 0
	if len(cp) > 0 {
		i, _ = strconv.Atoi(string(cp))
	}
	if _, err := io.WriteString(w, s.pages[i]); err != nil {
		return nil, false, err
	}
	if i+1 == len(s.pages) {
		return nil, true, nil
	}
	return []byte(strconv.Itoa(i + 1)), false, nil
}

// chainHarness is a harness with a plain section and a paged one, and the given page cap (0 = no chaining).
func chainHarness(t *testing.T, pageCap int) *harness {
	t.Helper()
	h := newHarness(t, func(d *LifecycleDeps) { d.ExportPagesPerDelivery = pageCap })
	h.seedActive("u1", "Alice")
	_ = h.l.RegisterExportSection(fakeSection{name: "graph", json: `{"following":[]}` + "\n"})
	_ = h.l.RegisterExportSection(pagedSection{name: "posts", pages: []string{`{"posts":[`, `{"id":"3"}`, `,{"id":"2"}`, `,{"id":"1"}`, "]}\n"}})
	return h
}

func pendingExportIn(h *harness, format ExportFormat) ExportDoc {
	doc := newPendingExport(h, "u1")
	if format == ExportFormatZIP {
		doc.Format, doc.ObjectPath = ExportFormatZIP, doc.ID+".zip"
		h.repo.exports[doc.ID] = &doc
	}
	return doc
}

// TestExportChain_SameBytesAsOneDelivery: a chained export (any page cap) writes exactly the object a single delivery
// writes, in JSON and in ZIP, and leaves no part object behind.
func TestExportChain_SameBytesAsOneDelivery(t *testing.T) {
	for _, format := range []ExportFormat{ExportFormatJSON, ExportFormatZIP} {
		one := chainHarness(t, 0)
		doc := pendingExportIn(one, format)
		if code := one.deliver(JobMessage{Kind: JobKindAccountExport, ExportID: doc.ID}, 1); code != http.StatusNoContent {
			t.Fatalf("%q: single delivery = %d", format, code)
		}
		want, ok := one.objs.get(doc.ObjectPath)
		if !ok || one.repo.exports[doc.ID].Status != ExportReady {
			t.Fatalf("%q: the single delivery did not finish", format)
		}
		for _, pageCap := range []int{1, 2, 3, 5} {
			h := chainHarness(t, pageCap)
			doc := pendingExportIn(h, format)
			h.pub.msgs = append(h.pub.msgs, JobMessage{Kind: JobKindAccountExport, ExportID: doc.ID})
			h.drain(50)
			got, ok := h.objs.get(doc.ObjectPath)
			if !ok || h.repo.exports[doc.ID].Status != ExportReady {
				t.Fatalf("%q cap %d: status %s, object %v", format, pageCap, h.repo.exports[doc.ID].Status, ok)
			}
			if format == ExportFormatZIP {
				if g, w := zipFiles(t, got), zipFiles(t, want); !maps.Equal(g, w) {
					t.Errorf("%q cap %d: chained archive differs:\n%q\nwant\n%q", format, pageCap, g, w)
				}
			} else if !bytes.Equal(got, want) {
				t.Errorf("%q cap %d: chained object differs:\n%q\nwant\n%q", format, pageCap, got, want)
			}
			if saves := h.log.count("repo.SaveExportJob"); saves < 2 {
				t.Errorf("%q cap %d: %d progress saves, want a chain", format, pageCap, saves)
			}
			if left := slices.Sorted(maps.Keys(h.objs.objects)); !slices.Equal(left, []string{doc.ObjectPath}) {
				t.Errorf("%q cap %d: objects left = %v, want only the export", format, pageCap, left)
			}
		}
	}
}

// zipFiles reads an archive into name -> content, its entry order kept in the key "order".
func zipFiles(t *testing.T, raw []byte) map[string]string {
	t.Helper()
	zr, err := zip.NewReader(bytes.NewReader(raw), int64(len(raw)))
	if err != nil {
		t.Fatal(err)
	}
	out := map[string]string{}
	var order []string
	for _, f := range zr.File {
		rc, err := f.Open()
		if err != nil {
			t.Fatal(err)
		}
		b, err := io.ReadAll(rc)
		_ = rc.Close()
		if err != nil {
			t.Fatal(err)
		}
		out[f.Name] = string(b)
		order = append(order, f.Name+"@"+f.Modified.UTC().Format(time.RFC3339Nano))
	}
	out["order"] = strings.Join(order, ",")
	return out
}

// TestExportChain_DeletingMidChain: an account deletion that starts while an export is chaining fails the export and
// removes every part it wrote.
func TestExportChain_DeletingMidChain(t *testing.T) {
	h := chainHarness(t, 1)
	doc := pendingExportIn(h, ExportFormatJSON)
	msg := JobMessage{Kind: JobKindAccountExport, ExportID: doc.ID}
	for range 4 {
		if code := h.deliver(msg, 1); code != http.StatusNoContent {
			t.Fatalf("delivery = %d", code)
		}
	}
	if job := h.repo.exports[doc.ID].Job; job == nil || partCount(job.Parts) == 0 {
		t.Fatalf("the export did not chain: %+v", job)
	}
	h.seedDeleting("u1", "Alice", time.Minute)
	if code := h.deliver(msg, 1); code != http.StatusNoContent {
		t.Fatalf("delivery = %d", code)
	}
	if st := h.repo.exports[doc.ID].Status; st != ExportFailed {
		t.Fatalf("status = %s, want FAILED", st)
	}
	if len(h.objs.objects) != 0 {
		t.Errorf("objects left = %v", slices.Sorted(maps.Keys(h.objs.objects)))
	}
}

// TestExportChain_MissingPartIsPermanent: a part that is gone when the parts are assembled fails the export.
func TestExportChain_MissingPartIsPermanent(t *testing.T) {
	h := chainHarness(t, 100)
	doc := pendingExportIn(h, ExportFormatJSON)
	// A chain saved with every item written and one part missing from the bucket.
	parts := map[string]int{"account": 1, "profile": 1, "graph": 1, "posts": 2}
	for name, n := range parts {
		for seq := range n {
			h.objs.objects[exportPartPath(doc.ObjectPath, name, seq)] = []byte("{}")
		}
	}
	delete(h.objs.objects, exportPartPath(doc.ObjectPath, "posts", 1))
	h.repo.exports[doc.ID].Job = &ExportJob{GeneratedAt: h.clock.Now(), Parts: parts, Assemble: true}
	if code := h.deliver(JobMessage{Kind: JobKindAccountExport, ExportID: doc.ID}, 1); code != http.StatusNoContent {
		t.Fatalf("delivery = %d", code)
	}
	if st := h.repo.exports[doc.ID].Status; st != ExportFailed {
		t.Fatalf("status = %s, want FAILED", st)
	}
	if !strings.Contains(h.logs.String(), "failed:permanent") {
		t.Errorf("log lacks failed:permanent:\n%s", h.logs.String())
	}
	if len(h.objs.objects) != 0 {
		t.Errorf("objects left = %v", slices.Sorted(maps.Keys(h.objs.objects)))
	}
}

// TestExportChain_DeletionStepRemovesParts: the identity step of an account deletion removes a chained export's parts,
// the unsaved next part included, with its object and doc.
func TestExportChain_DeletionStepRemovesParts(t *testing.T) {
	h := chainHarness(t, 0)
	p := h.seedDeleting("u1", "Alice", time.Minute)
	doc := pendingExportIn(h, ExportFormatJSON)
	h.repo.exports[doc.ID].Job = &ExportJob{Item: "posts", Parts: map[string]int{"account": 1, "profile": 1, "graph": 1, "posts": 1}}
	for _, name := range []string{"account", "profile", "graph", "posts"} {
		h.objs.objects[exportPartPath(doc.ObjectPath, name, 0)] = []byte("x")
	}
	h.objs.objects[exportPartPath(doc.ObjectPath, "posts", 1)] = []byte("x") // written by a delivery that crashed before saving
	var st jobStats
	if _, _, err := h.l.identityStep(context.Background(), p, &st); err != nil {
		t.Fatal(err)
	}
	if len(h.objs.objects) != 0 {
		t.Errorf("objects left = %v", slices.Sorted(maps.Keys(h.objs.objects)))
	}
	if _, ok := h.repo.exports[doc.ID]; ok {
		t.Error("the export doc survived the identity step")
	}
}

// TestExportChain_CloneDoesNotAlias: a delivery's copy of the job never aliases the job it read.
func TestExportChain_CloneDoesNotAlias(t *testing.T) {
	j := &ExportJob{Checkpoint: []byte("a"), Parts: map[string]int{"posts": 1}}
	c := j.clone()
	c.Parts["posts"]++
	c.Checkpoint[0] = 'b'
	if j.Parts["posts"] != 1 || string(j.Checkpoint) != "a" {
		t.Errorf("clone aliases the original: %+v", j)
	}
}
