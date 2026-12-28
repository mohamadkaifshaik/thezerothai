// Command e2eereset clears the dev project's encrypted-messaging data, once, for the change to the hybrid cipher suite
// (X25519 + ML-KEM-768): a build with the new suite refuses keys and chats made with the old one, and there are no real
// users to migrate. It lists by default and deletes only with --delete and a typed confirmation.
//
// It is not part of opsctl on purpose: opsctl runs against prod, and nothing here may ever do that. The one real project
// it accepts is a constant, and any other is refused before a connection is opened. Delete this directory once the change
// is out.
//
//	cd backend
//	go run ./cmd/e2eereset --project dzeroth-dev                    # list: writes nothing
//	go run ./cmd/e2eereset --project dzeroth-dev --delete           # list, ask, delete, count again
//	go run ./cmd/e2eereset --project dzeroth-dev --delete --groups  # group chats and history transfers too
//
// It needs Application Default Credentials (gcloud auth application-default login). Deploy the server with the new limits
// first, and reset encryption on every test device afterwards: a device keeps its own copy of its keys and chats.
//
// It deletes all direct messages, the plaintext ones included. Output is counts only: no user id, no document id. Files
// in Cloud Storage (encrypted attachments and archives) are not touched: nothing refers to them any more.
package main

import (
	"bufio"
	"context"
	"errors"
	"flag"
	"fmt"
	"io"
	"os"
	"os/signal"
	"strings"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/fsclient"
)

const (
	devProject = "dzeroth-dev"
	// emulatorPrefix marks a project id that exists only on the Firebase emulators.
	emulatorPrefix = "demo-"
	listPage       = 500
)

// target is one collection to clear, as the collection names on the path from the root.
type target struct {
	path   []string
	groups bool // only with --groups
}

func (t target) name() string { return strings.Join(t.path, "/*/") }

// targets lists children before their parents, so a run that stops halfway leaves no document whose parent is gone.
var targets = []target{
	{path: []string{"users", "keyDevices", "keyPackages"}},
	{path: []string{"users", "keyDevices"}},
	{path: []string{"users", "keyDeviceRemovals"}},
	{path: []string{"users", "dmWelcomes"}},
	{path: []string{"users", "dmInbox"}},
	{path: []string{"users", "dmRequests"}},
	{path: []string{"conversations", "messages"}},
	{path: []string{"conversations", "commits"}},
	{path: []string{"conversations"}},
	{path: []string{"users", "groupWelcomes"}, groups: true},
	{path: []string{"users", "groupReads"}, groups: true},
	{path: []string{"users", "messageArchives"}, groups: true},
	{path: []string{"groups", "groupMessages"}, groups: true},
	{path: []string{"groups", "groupCommits"}, groups: true},
	{path: []string{"groups", "groupWelcomeData"}, groups: true},
	{path: []string{"groups"}, groups: true},
}

func main() {
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt)
	err := run(ctx, os.Args[1:], os.Getenv("FIRESTORE_EMULATOR_HOST"), os.Stdin, os.Stdout, fsclient.New)
	stop()
	if err != nil {
		fmt.Fprintln(os.Stderr, "e2eereset:", err)
		os.Exit(1)
	}
}

// checkProject refuses everything but the dev project, and a demo project when the emulator is set.
func checkProject(project, emulator string) error {
	switch {
	case project == "":
		return errors.New("--project is required")
	case strings.HasPrefix(project, emulatorPrefix) && emulator != "":
		return nil
	case project != devProject:
		return fmt.Errorf("refused: this command only ever runs on %s, not %q", devProject, project)
	case emulator != "":
		return fmt.Errorf("refused: FIRESTORE_EMULATOR_HOST is set, so this would not reach %s; unset it", devProject)
	}
	return nil
}

func run(ctx context.Context, args []string, emulator string, in io.Reader, out io.Writer, open func(context.Context, string) (*firestore.Client, error)) error {
	fs := flag.NewFlagSet("e2eereset", flag.ContinueOnError)
	fs.SetOutput(out)
	project := fs.String("project", "", "the project to clear: "+devProject)
	del := fs.Bool("delete", false, "delete what is listed, after a typed confirmation (default: only list)")
	groups := fs.Bool("groups", false, "also clear group chats and message history transfers")
	if err := fs.Parse(args); err != nil {
		if errors.Is(err, flag.ErrHelp) {
			return nil
		}
		return err
	}
	if fs.NArg() > 0 {
		return fmt.Errorf("unexpected argument %q", fs.Arg(0))
	}
	if err := checkProject(*project, emulator); err != nil {
		return err
	}
	client, err := open(ctx, *project)
	if err != nil {
		return err
	}
	defer func() { _ = client.Close() }()

	fmt.Fprintf(out, "Project %s\n\n", *project)
	refs, err := list(ctx, client, *groups, out)
	if err != nil {
		return err
	}
	if len(refs) == 0 {
		fmt.Fprintln(out, "Nothing to delete.")
		return nil
	}
	if !*del {
		fmt.Fprintf(out, "Would delete %d documents. Nothing was written. Add --delete to delete them.\n", len(refs))
		return nil
	}
	want := fmt.Sprintf("delete %d from %s", len(refs), *project)
	fmt.Fprintf(out, "This cannot be undone. To go on, type: %s\n> ", want)
	line, err := bufio.NewReader(in).ReadString('\n')
	if err != nil && !errors.Is(err, io.EOF) {
		return fmt.Errorf("read the confirmation: %w", err)
	}
	if strings.TrimSpace(line) != want {
		return errors.New("the confirmation did not match: nothing was deleted")
	}
	if err := remove(ctx, client, refs); err != nil {
		return fmt.Errorf("stopped; run it again to finish: %w", err)
	}
	fmt.Fprintf(out, "\nDeleted %d documents. What is there now:\n\n", len(refs))
	left, err := list(ctx, client, *groups, out)
	if err != nil {
		return err
	}
	if len(left) > 0 {
		return fmt.Errorf("%d documents were written meanwhile: close the test apps and run it again", len(left))
	}
	fmt.Fprintln(out, "Done. Now reset encryption on every test device.")
	return nil
}

// list prints the count of every target and answers the documents this run may delete, children first. The groups targets
// are always counted, so data that --groups would clear is never missed in silence.
func list(ctx context.Context, client *firestore.Client, groups bool, out io.Writer) ([]*firestore.DocumentRef, error) {
	var refs []*firestore.DocumentRef
	owners := map[string]bool{}
	kept := 0
	for _, t := range targets {
		found, err := documents(ctx, client, t)
		if err != nil {
			return nil, fmt.Errorf("list %s: %w", t.name(), err)
		}
		note := ""
		switch {
		case !t.groups || groups:
			refs = append(refs, found...)
			for _, r := range found {
				if t.path[0] == "users" {
					owners[rootID(r)] = true
				}
			}
		case len(found) > 0:
			note = "  (kept: needs --groups)"
			kept += len(found)
		}
		fmt.Fprintf(out, "%7d  %s%s\n", len(found), t.name(), note)
	}
	accounts, err := client.Collection("users").Select().Documents(ctx).GetAll()
	if err != nil {
		return nil, fmt.Errorf("count users: %w", err)
	}
	fmt.Fprintf(out, "\n%d documents, of %d accounts. The project has %d accounts: check that all of them are test accounts.\n",
		len(refs), len(owners), len(accounts))
	if kept > 0 {
		fmt.Fprintf(out, "%d documents of group chats or history transfers stay. The new apps cannot read them: add --groups to clear them.\n", kept)
	}
	return refs, nil
}

// documents answers every document of t. It asks for the last collection wherever it is, which also finds documents whose
// parent is gone, and keeps only those exactly at t's path: a collection of the same name elsewhere is not ours.
func documents(ctx context.Context, client *firestore.Client, t target) ([]*firestore.DocumentRef, error) {
	base := client.CollectionGroup(t.path[len(t.path)-1]).Select().OrderBy(firestore.DocumentID, firestore.Asc).Limit(listPage)
	var out []*firestore.DocumentRef
	q := base
	for {
		docs, err := q.Documents(ctx).GetAll()
		if err != nil {
			return nil, err
		}
		for _, d := range docs {
			if at(d.Ref, t.path) {
				out = append(out, d.Ref)
			}
		}
		if len(docs) < listPage {
			return out, nil
		}
		q = base.StartAfter(docs[len(docs)-1])
	}
}

// at reports whether the collections on ref's path are exactly path.
func at(ref *firestore.DocumentRef, path []string) bool {
	for i := len(path) - 1; i >= 0; i-- {
		if ref == nil || ref.Parent.ID != path[i] {
			return false
		}
		ref = ref.Parent.Parent
	}
	return ref == nil
}

// rootID is the id of the root document ref is under: the account, for a users path.
func rootID(ref *firestore.DocumentRef) string {
	for ref.Parent.Parent != nil {
		ref = ref.Parent.Parent
	}
	return ref.ID
}

// remove deletes refs in order, a batch at a time, so children go before their parents.
func remove(ctx context.Context, client *firestore.Client, refs []*firestore.DocumentRef) error {
	for len(refs) > 0 {
		n := min(listPage, len(refs))
		w := client.BulkWriter(ctx)
		jobs := make([]*firestore.BulkWriterJob, 0, n)
		for _, r := range refs[:n] {
			job, err := w.Delete(r)
			if err != nil {
				w.End()
				return err
			}
			jobs = append(jobs, job)
		}
		w.End()
		for _, job := range jobs {
			if _, err := job.Results(); err != nil {
				return err
			}
		}
		refs = refs[n:]
	}
	return nil
}
