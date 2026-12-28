//go:build integration

package main

import (
	"bytes"
	"context"
	"fmt"
	"math/rand/v2"
	"os"
	"slices"
	"strings"
	"testing"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/fsclient"
)

type rig struct {
	t       *testing.T
	fs      *firestore.Client
	project string
}

func newRig(t *testing.T) *rig {
	t.Helper()
	if os.Getenv("FIRESTORE_EMULATOR_HOST") == "" {
		t.Skip("FIRESTORE_EMULATOR_HOST not set; run via `make test-int`")
	}
	project := fmt.Sprintf("demo-test-%d", rand.Int64())
	fs, err := firestore.NewClient(context.Background(), project)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = fs.Close() })
	return &rig{t: t, fs: fs, project: project}
}

func (r *rig) put(paths ...string) {
	r.t.Helper()
	w := r.fs.BulkWriter(context.Background())
	for _, p := range paths {
		if _, err := w.Set(r.fs.Doc(p), map[string]any{"x": 1}); err != nil {
			r.t.Fatal(err)
		}
	}
	w.End()
}

func (r *rig) left(paths []string) []string {
	r.t.Helper()
	var out []string
	for _, p := range paths {
		if s, err := r.fs.Doc(p).Get(context.Background()); err == nil && s.Exists() {
			out = append(out, p)
		}
	}
	return out
}

func (r *rig) run(in string, args ...string) (string, error) {
	var out bytes.Buffer
	err := run(context.Background(), append([]string{"--project", r.project}, args...), os.Getenv("FIRESTORE_EMULATOR_HOST"),
		strings.NewReader(in), &out, fsclient.New)
	return out.String(), err
}

var (
	oneToOne = []string{
		"users/ann/keyDevices/d1", "users/ann/keyDevices/d1/keyPackages/p1", "users/ann/keyDeviceRemovals/d0",
		"users/ann/dmWelcomes/w1", "users/ann/dmInbox/c1", "users/bob/dmRequests/c1",
		"users/gone/keyDevices/d9/keyPackages/p9", // its device document is missing
		"conversations/c1", "conversations/c1/messages/m1", "conversations/c1/commits/k1",
	}
	groupData = []string{
		"users/ann/groupWelcomes/w1", "users/ann/groupReads/g1", "users/ann/messageArchives/a1",
		"groups/g1", "groups/g1/groupMessages/m1", "groups/g1/groupCommits/k1", "groups/g1/groupWelcomeData/w1",
	}
	// Not ours, though some share a collection name.
	others = []string{
		"users/ann", "users/bob", "users/ann/settings/s1", "posts/p1", "communities/x/messages/m1", "communities/x/groups/g1",
		"communities/x/conversations/c1", "archive/x/users/ann/dmInbox/c1",
	}
)

func TestReset_ListsByDefaultAndWritesNothing(t *testing.T) {
	r := newRig(t)
	all := slices.Concat(oneToOne, groupData, others)
	r.put(all...)
	out, err := r.run("")
	if err != nil {
		t.Fatal(err)
	}
	for _, want := range []string{"Would delete 10 documents. Nothing was written.", "10 documents, of 3 accounts. The project has 2 accounts", "7 documents of group chats or history transfers stay"} {
		if !strings.Contains(out, want) {
			t.Errorf("output lacks %q:\n%s", want, out)
		}
	}
	for _, id := range []string{"bob", "gone", "c1", "p9"} {
		if strings.Contains(out, id) {
			t.Errorf("output names an account or a document (%s):\n%s", id, out)
		}
	}
	t.Log(out)
	if left := r.left(all); len(left) != len(all) {
		t.Errorf("%d of %d documents left after a list", len(left), len(all))
	}
}

func TestReset_NeedsTheExactConfirmation(t *testing.T) {
	r := newRig(t)
	r.put(oneToOne...)
	for _, in := range []string{"", "yes\n", "delete 9 from " + r.project + "\n", "delete 10 from " + devProject + "\n"} {
		if _, err := r.run(in, "--delete"); err == nil {
			t.Errorf("%q was taken as a confirmation", in)
		}
	}
	if left := r.left(oneToOne); len(left) != len(oneToOne) {
		t.Errorf("%d of %d documents left", len(left), len(oneToOne))
	}
}

func TestReset_DeletesOnlyItsOwnData(t *testing.T) {
	r := newRig(t)
	r.put(slices.Concat(oneToOne, groupData, others)...)
	out, err := r.run("delete 10 from "+r.project+"\n", "--delete")
	if err != nil {
		t.Fatalf("%v\n%s", err, out)
	}
	if left := r.left(oneToOne); len(left) > 0 {
		t.Errorf("not deleted: %v", left)
	}
	if left := r.left(slices.Concat(groupData, others)); len(left) != len(groupData)+len(others) {
		t.Errorf("only these are left of what must stay: %v", left)
	}
	if out, err = r.run("delete 7 from "+r.project+"\n", "--delete", "--groups"); err != nil {
		t.Fatalf("%v\n%s", err, out)
	}
	if left := r.left(groupData); len(left) > 0 {
		t.Errorf("not deleted: %v", left)
	}
	if left := r.left(others); len(left) != len(others) {
		t.Errorf("only these are left of what must stay: %v", left)
	}
	if out, err = r.run("", "--delete", "--groups"); err != nil || !strings.Contains(out, "Nothing to delete.") {
		t.Errorf("a second run: %v\n%s", err, out)
	}
}

// More than one page of the listing and more than one batch of deletes.
func TestReset_ManyDocuments(t *testing.T) {
	r := newRig(t)
	const n = 2*listPage + 1
	paths := make([]string, n)
	for i := range paths {
		paths[i] = fmt.Sprintf("conversations/c%d/messages/m%d", i%7, i)
	}
	r.put(paths...)
	out, err := r.run(fmt.Sprintf("delete %d from %s\n", n, r.project), "--delete")
	if err != nil {
		t.Fatalf("%v\n%s", err, out)
	}
	if !strings.Contains(out, fmt.Sprintf("Deleted %d documents", n)) {
		t.Errorf("output:\n%s", out)
	}
}
