package firestoreindexes_test

import (
	"encoding/json"
	"go/ast"
	"go/parser"
	"go/token"
	"os"
	"path/filepath"
	"slices"
	"strconv"
	"strings"
	"testing"
)

// The emulator enforces no indexes, so a query without one passes every integration test and fails only on a real project.
// This file reads the Go queries and compares them with firebase/firestore.indexes.json. It checks two shapes that always
// need an index somebody has to declare:
//
//   - a filter or an order on a collection GROUP: automatic single-field indexes are COLLECTION scope only;
//   - equality filters plus an order (or a range) on another field: a composite index.
//
// and one the other way round: a field exempted from indexing must not be filtered or ordered on by itself.
//
// It reads single method chains, r.client.Collection(c).Where(...).OrderBy(...), and queries a function builds in steps
// (query_steps_test.go). A chain it cannot tie to a collection or a literal field is skipped, and so is a query passed on to another
// function, so it can miss one. Query Explain on a real project is the only complete check
// (docs/audits/firestore-performance-2026-12-23.md).

// queryChain is one method chain on a Firestore collection.
type queryChain struct {
	pos        string // backend-relative file:line
	collection string
	group      bool
	equal      []string    // fields with ==, in or array-contains(-any)
	arrays     []string    // those of equal with array-contains(-any): an index serves them with a CONTAINS field only
	order      [][2]string // field, direction; a range filter without an OrderBy orders by its field ascending
	partial    bool        // an operand could not be resolved
}

// chainAllowed lists chains (file:function-independent "file:collection:fields") a reviewer has confirmed are never run as
// they stand. Keep it empty if possible.
var chainAllowed = map[string]string{}

type compositeIndex struct {
	collection, scope string
	fields            [][2]string // field, direction or CONTAINS
}

func readComposites(t *testing.T, path string) []compositeIndex {
	t.Helper()
	b, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	return parseComposites(t, b)
}

func TestDeclaredIndexesCoverTheQueries(t *testing.T) {
	backend, path := locate(t)
	chains := scanChains(t, backend)
	t.Logf("%d chains", len(chains))
	if len(chains) < 60 {
		t.Fatalf("found only %d query chains; the scan is broken", len(chains))
	}
	msgs := checkChains(chains, readComposites(t, path), readOverrides(t, path))
	slices.Sort(msgs)
	for _, msg := range slices.Compact(msgs) { // a single chain is read both ways
		t.Error(msg)
	}
}

// The two queries that shipped without an index (audit 2026-12-23, P0-1 and P0-2), and their fixes.
func TestCheckChainsCatchesTheDigestAndClusterQueries(t *testing.T) {
	src := `package x
const settings, cases = "settings", "moderationCases"
func f() {
	c.CollectionGroup(settings).Where("digestMode", "==", m).Limit(n).Documents(ctx)
	c.Collection(cases).Where("state", "==", s).OrderBy("priority", firestore.Desc).Limit(n).Documents(ctx)
	c.Collection(cases).Where("state", "==", s).OrderBy("priority", firestore.Desc).OrderBy("firstReportedAt", firestore.Asc).OrderBy(firestore.DocumentID, firestore.Asc)
	c.Collection("posts").Where("text", "==", s)
}`
	fset := token.NewFileSet()
	f, err := parser.ParseFile(fset, "x.go", src, 0)
	if err != nil {
		t.Fatal(err)
	}
	chains := chainsOf(fset, "x.go", []*ast.File{f})
	idx := []compositeIndex{{"moderationCases", "COLLECTION", [][2]string{{"state", "ASCENDING"}, {"priority", "DESCENDING"}, {"firstReportedAt", "ASCENDING"}, {"__name__", "ASCENDING"}}}}
	exempt := map[[2]string]fieldOverride{{"posts", "text"}: {CollectionGroup: "posts", FieldPath: "text"}}
	got := checkChains(chains, idx, exempt)
	if len(got) != 3 || !strings.Contains(got[0], "x.go:4") || !strings.Contains(got[1], "x.go:5") || !strings.Contains(got[2], "x.go:7") {
		t.Fatalf("want the digest, the old cluster query and the exempted field, got %q", got)
	}
	exempt[[2]string{"settings", "digestMode"}] = overrideWith("settings", "digestMode", "ASCENDING", "COLLECTION_GROUP")
	if got := checkChains(chains, idx, exempt); len(got) != 2 {
		t.Errorf("with the collection-group index declared: %q", got)
	}
}

func overrideWith(collection, field, order, scope string) fieldOverride {
	o := fieldOverride{CollectionGroup: collection, FieldPath: field}
	o.Indexes = append(o.Indexes, struct {
		Order       string `json:"order"`
		ArrayConfig string `json:"arrayConfig"`
		QueryScope  string `json:"queryScope"`
	}{Order: order, QueryScope: scope})
	return o
}

// checkChains returns one message per chain no declared index serves.
func checkChains(chains []queryChain, idx []compositeIndex, overrides map[[2]string]fieldOverride) []string {
	var out []string
	for _, c := range chains {
		fields := slices.Clone(c.equal)
		for _, o := range c.order {
			if o[0] != "__name__" && !slices.Contains(fields, o[0]) {
				fields = append(fields, o[0])
			}
		}
		if len(fields) == 0 || c.partial {
			continue
		}
		if _, ok := chainAllowed[c.pos[:strings.LastIndex(c.pos, ":")]+":"+c.collection+":"+strings.Join(fields, ",")]; ok {
			continue
		}
		if servedByComposite(c, idx) {
			continue
		}
		desc := c.pos + ": " + c.collection + " by " + strings.Join(fields, ", ")
		ordered := len(c.order) > 0 && c.order[0][0] != "__name__"
		if len(c.equal) > 0 && ordered && !slices.Contains(c.equal, c.order[0][0]) {
			out = append(out, desc+": needs a composite index")
			continue
		}
		// Single-field indexes serve it: automatic ones for a collection, declared ones for a collection group.
		for _, f := range fields {
			o, declared := overrides[[2]string{c.collection, f}]
			scope := "COLLECTION"
			if c.group {
				scope = "COLLECTION_GROUP"
			}
			switch {
			case !declared && !c.group:
			case !slices.ContainsFunc(o.Indexes, func(ix struct {
				Order       string `json:"order"`
				ArrayConfig string `json:"arrayConfig"`
				QueryScope  string `json:"queryScope"`
			}) bool {
				return ix.QueryScope == scope
			}):
				out = append(out, desc+": "+f+" has no "+scope+" single-field index")
			}
		}
	}
	return out
}

// servedByComposite: the index starts with exactly the equality fields in any order (an array-contains one as CONTAINS, any
// other in either direction), then the order fields, and breaks ties by document id in the query's direction.
func servedByComposite(c queryChain, idx []compositeIndex) bool {
	scope := "COLLECTION"
	if c.group {
		scope = "COLLECTION_GROUP"
	}
	for _, ix := range idx {
		n := len(c.equal)
		if ix.collection != c.collection || ix.scope != scope || len(ix.fields) < n {
			continue
		}
		head := make([]string, 0, n)
		kinds := true
		for _, f := range ix.fields[:n] {
			head = append(head, f[0])
			kinds = kinds && (f[1] == "CONTAINS") == slices.Contains(c.arrays, f[0])
		}
		if !kinds {
			continue
		}
		want := slices.Clone(c.equal)
		slices.Sort(head)
		slices.Sort(want)
		if !slices.Equal(head, want) {
			continue
		}
		rest, order := trimName(ix.fields[n:]), trimName(c.order)
		if (slices.Equal(rest, order) && nameDir(ix.fields) == nameDir(c.order)) ||
			(slices.Equal(rest, reversed(order)) && nameDir(ix.fields) != nameDir(c.order)) {
			return true
		}
	}
	return false
}

// nameDir is the direction fs breaks ties by document id in: its explicit __name__, else that of its last field.
func nameDir(fs [][2]string) string {
	if n := len(fs); n > 0 && fs[n-1][1] == "DESCENDING" {
		return "DESCENDING"
	}
	return "ASCENDING"
}

func trimName(fs [][2]string) [][2]string {
	if n := len(fs); n > 0 && fs[n-1][0] == "__name__" {
		return fs[:n-1]
	}
	return fs
}

// reversed is the same order read backwards, which the same index serves.
func reversed(fs [][2]string) [][2]string {
	out := make([][2]string, len(fs))
	for i, f := range fs {
		d := "ASCENDING"
		if f[1] == "ASCENDING" {
			d = "DESCENDING"
		}
		out[i] = [2]string{f[0], d}
	}
	return out
}

// scanChains reads every query chain of the backend's non-test sources, one package (directory) at a time.
func scanChains(t *testing.T, backend string) []queryChain {
	t.Helper()
	var out []queryChain
	for _, root := range []string{"internal", "pkg", "cmd"} {
		err := filepath.WalkDir(filepath.Join(backend, root), func(path string, d os.DirEntry, err error) error {
			if err != nil || !d.IsDir() {
				return err
			}
			names, err := filepath.Glob(filepath.Join(path, "*.go"))
			if err != nil {
				return err
			}
			fset := token.NewFileSet()
			var files []*ast.File
			for _, n := range names {
				if strings.HasSuffix(n, "_test.go") {
					continue
				}
				f, err := parser.ParseFile(fset, n, nil, 0)
				if err != nil {
					return err
				}
				files = append(files, f)
			}
			out = append(out, chainsOf(fset, backend, files)...)
			return nil
		})
		if err != nil {
			t.Fatal(err)
		}
	}
	return out
}

// chainsOf reads the query chains of one package.
func chainsOf(fset *token.FileSet, base string, files []*ast.File) []queryChain {
	consts, helpers := map[string]string{}, map[string]string{}
	for _, f := range files {
		ast.Inspect(f, func(n ast.Node) bool {
			vs, ok := n.(*ast.ValueSpec)
			if !ok || len(vs.Names) != len(vs.Values) {
				return true
			}
			for i, name := range vs.Names {
				if s, ok := stringLit(vs.Values[i]); ok {
					consts[name.Name] = s
				}
			}
			return true
		})
	}
	// A method whose whole body returns a collection, such as r.col(), names that collection.
	for _, f := range files {
		for _, d := range f.Decls {
			fd, ok := d.(*ast.FuncDecl)
			if !ok || fd.Body == nil || len(fd.Body.List) != 1 {
				continue
			}
			if ret, ok := fd.Body.List[0].(*ast.ReturnStmt); ok && len(ret.Results) == 1 {
				if call, ok := ret.Results[0].(*ast.CallExpr); ok && isMethod(call, "Collection") && len(call.Args) == 1 {
					if name, ok := resolve(call.Args[0], consts); ok {
						if _, dup := helpers[fd.Name.Name]; dup {
							name = "" // two receivers share the name: ambiguous
						}
						helpers[fd.Name.Name] = name
					}
				}
			}
		}
	}
	var out []queryChain
	for _, f := range files {
		inner := map[ast.Node]bool{}
		ast.Inspect(f, func(n ast.Node) bool {
			call, ok := n.(*ast.CallExpr)
			if !ok || inner[call] {
				return true
			}
			c, ok := readChain(call, consts, helpers, inner)
			if ok {
				p := fset.Position(call.Pos())
				rel, err := filepath.Rel(base, p.Filename)
				if err != nil || rel == "." {
					rel = p.Filename
				}
				c.pos = filepath.ToSlash(rel) + ":" + strconv.Itoa(p.Line)
				out = append(out, c)
			}
			return true
		})
	}
	return append(out, stepChains(fset, base, files, consts, helpers)...)
}

// readChain reads a chain from its last call back to its collection; ok is false when there is no filter or order on a
// known collection. Every call of the chain is added to inner, so it is read once.
func readChain(call *ast.CallExpr, consts, helpers map[string]string, inner map[ast.Node]bool) (queryChain, bool) {
	var c queryChain
	var ranges []string
	found := false
	for cur := call; ; {
		inner[cur] = true
		sel, ok := cur.Fun.(*ast.SelectorExpr)
		if !ok {
			return c, false
		}
		switch sel.Sel.Name {
		case "Collection", "CollectionGroup":
			if len(cur.Args) != 1 {
				return c, false
			}
			name, ok := resolve(cur.Args[0], consts)
			c.collection, c.group = name, sel.Sel.Name == "CollectionGroup"
			return finish(c, ranges), ok && found
		case "Where":
			found = true
			field, okF := resolve(cur.Args[0], consts)
			if isDocumentID(cur.Args[0]) {
				break
			}
			op, okO := stringLit(cur.Args[1])
			switch {
			case !okF || !okO:
				c.partial = true
			case op == "==" || op == "in" || strings.HasPrefix(op, "array-contains"):
				c.equal = append(c.equal, field)
				if strings.HasPrefix(op, "array-contains") {
					c.arrays = append(c.arrays, field)
				}
			case !slices.Contains(ranges, field):
				ranges = append(ranges, field)
			}
		case "OrderBy":
			found = true
			if isDocumentID(cur.Args[0]) {
				c.order = append([][2]string{{"__name__", direction(cur.Args[1])}}, c.order...)
				break
			}
			field, ok := resolve(cur.Args[0], consts)
			dir := direction(cur.Args[1])
			if !ok || (dir != "ASCENDING" && dir != "DESCENDING") {
				c.partial = true
			}
			c.order = append([][2]string{{field, dir}}, c.order...)
		default:
			if name, ok := helpers[sel.Sel.Name]; ok {
				c.collection = name
				return finish(c, ranges), found && name != ""
			}
		}
		next, ok := sel.X.(*ast.CallExpr)
		if !ok {
			return c, false
		}
		cur = next
	}
}

// finish gives a range filter without an explicit order the order it implies.
func finish(c queryChain, ranges []string) queryChain {
	if len(ranges) == 1 && (len(c.order) == 0 || c.order[0][0] == "__name__") {
		c.order = append([][2]string{{ranges[0], "ASCENDING"}}, c.order...)
	}
	return c
}

func stringLit(e ast.Expr) (string, bool) {
	lit, ok := e.(*ast.BasicLit)
	if !ok || lit.Kind != token.STRING {
		return "", false
	}
	s, err := strconv.Unquote(lit.Value)
	return s, err == nil
}

func resolve(e ast.Expr, consts map[string]string) (string, bool) {
	if s, ok := stringLit(e); ok {
		return s, true
	}
	if id, ok := e.(*ast.Ident); ok {
		s, ok := consts[id.Name]
		return s, ok
	}
	return "", false
}

func parseComposites(t *testing.T, b []byte) []compositeIndex {
	t.Helper()
	var f struct {
		Indexes []struct {
			CollectionGroup string `json:"collectionGroup"`
			QueryScope      string `json:"queryScope"`
			Fields          []struct {
				FieldPath   string `json:"fieldPath"`
				Order       string `json:"order"`
				ArrayConfig string `json:"arrayConfig"`
			} `json:"fields"`
		} `json:"indexes"`
	}
	if err := json.Unmarshal(b, &f); err != nil {
		t.Fatal(err)
	}
	var out []compositeIndex
	for _, ix := range f.Indexes {
		c := compositeIndex{collection: ix.CollectionGroup, scope: ix.QueryScope}
		for _, fl := range ix.Fields {
			c.fields = append(c.fields, [2]string{fl.FieldPath, fl.Order + fl.ArrayConfig})
		}
		out = append(out, c)
	}
	return out
}

// An index must match in kind and in the direction of its document id, not in field names alone.
func TestServedByComposite_KindAndIDDirection(t *testing.T) {
	ix := func(fields ...[2]string) []compositeIndex { return []compositeIndex{{"c", "COLLECTION", fields}} }
	contains := queryChain{collection: "c", equal: []string{"tags"}, arrays: []string{"tags"}, order: [][2]string{{"at", "DESCENDING"}}}
	equal := queryChain{collection: "c", equal: []string{"tags"}, order: contains.order}
	array := ix([2]string{"tags", "CONTAINS"}, [2]string{"at", "DESCENDING"})
	plain := ix([2]string{"tags", "ASCENDING"}, [2]string{"at", "DESCENDING"})
	if !servedByComposite(contains, array) || servedByComposite(contains, plain) || !servedByComposite(equal, plain) || servedByComposite(equal, array) {
		t.Error("an array-contains filter needs a CONTAINS field, and an equality filter an ordered one")
	}
	mixed := queryChain{collection: "c", equal: []string{"a"}, order: [][2]string{{"at", "DESCENDING"}, {"__name__", "ASCENDING"}}}
	implicit := ix([2]string{"a", "ASCENDING"}, [2]string{"at", "DESCENDING"})
	explicit := ix([2]string{"a", "ASCENDING"}, [2]string{"at", "DESCENDING"}, [2]string{"__name__", "ASCENDING"})
	if servedByComposite(mixed, implicit) || !servedByComposite(mixed, explicit) {
		t.Error("a mixed document id order needs an explicit __name__")
	}
}
