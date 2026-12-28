package firestoreindexes_test

import (
	"go/ast"
	"go/parser"
	"go/token"
	"maps"
	"path/filepath"
	"slices"
	"strconv"
	"strings"
	"testing"
)

// Queries built over several statements:
//
//	q := r.client.Collection(c).Where("a", "==", x)
//	if byTime { q = q.OrderBy("at", firestore.Desc) }
//	docs, err := q.Limit(n).Documents(ctx).GetAll()
//
// The scan follows a local variable through a function and rebuilds the chain at each place the query is used, once for every way
// through the branches before it. It does not follow a query into another function, a struct field or a loop's second round, and it
// takes branches as independent, so two that exclude each other can combine into a query that never runs (chainAllowed is for those).

// maxVariants bounds the ways through one function's branches.
const maxVariants = 64

// steps holds, for each local variable that is a query, the expressions it can stand for.
type steps map[string][]ast.Expr

type stepReader struct {
	fset            *token.FileSet
	base            string
	consts, helpers map[string]string
	out             []queryChain
	seen            map[string]bool
}

// stepChains reads the queries of files that one method chain does not show.
func stepChains(fset *token.FileSet, base string, files []*ast.File, consts, helpers map[string]string) []queryChain {
	r := &stepReader{fset: fset, base: base, consts: consts, helpers: helpers, seen: map[string]bool{}}
	for _, f := range files {
		for _, d := range f.Decls {
			if fd, ok := d.(*ast.FuncDecl); ok && fd.Body != nil {
				r.block(fd.Body.List, steps{})
			}
		}
	}
	return r.out
}

// block walks the statements in order, updating env, and reports whether the end can be reached.
func (r *stepReader) block(list []ast.Stmt, env steps) bool {
	for _, s := range list {
		if !r.stmt(s, env) {
			return false
		}
	}
	return true
}

func (r *stepReader) stmt(s ast.Stmt, env steps) bool {
	switch s := s.(type) {
	case nil:
	case *ast.AssignStmt:
		r.assign(s, env)
	case *ast.BlockStmt:
		return r.block(s.List, env)
	case *ast.LabeledStmt:
		return r.stmt(s.Stmt, env)
	case *ast.IfStmt:
		r.stmt(s.Init, env)
		r.uses(s.Cond, env)
		var els []ast.Stmt
		if s.Else != nil {
			els = []ast.Stmt{s.Else}
		}
		return r.branches(env, false, s.Body.List, els)
	case *ast.SwitchStmt:
		r.stmt(s.Init, env)
		r.uses(s.Tag, env)
		return r.clauses(s.Body, env)
	case *ast.TypeSwitchStmt:
		r.stmt(s.Init, env)
		return r.clauses(s.Body, env)
	case *ast.SelectStmt:
		return r.clauses(s.Body, env)
	case *ast.ForStmt:
		r.stmt(s.Init, env)
		r.uses(s.Cond, env)
		r.branches(env, true, s.Body.List)
	case *ast.RangeStmt:
		r.uses(s.X, env)
		r.branches(env, true, s.Body.List)
	case *ast.ReturnStmt:
		r.uses(s, env)
		return false
	case *ast.BranchStmt:
		return false
	default:
		r.uses(s, env)
	}
	return true
}

func (r *stepReader) clauses(body *ast.BlockStmt, env steps) bool {
	var lists [][]ast.Stmt
	hasDefault := false
	for _, c := range body.List {
		switch c := c.(type) {
		case *ast.CaseClause:
			hasDefault = hasDefault || c.List == nil
			lists = append(lists, c.Body)
		case *ast.CommClause:
			hasDefault = true
			lists = append(lists, append([]ast.Stmt{c.Comm}, c.Body...))
		}
	}
	return r.branches(env, !hasDefault, lists...)
}

// branches walks each list from the same start and leaves in env what a variable can be after any of them. skip: none may run.
func (r *stepReader) branches(env steps, skip bool, lists ...[]ast.Stmt) bool {
	start := maps.Clone(env)
	var ends []steps
	if skip {
		ends = append(ends, start)
	}
	for _, l := range lists {
		e := maps.Clone(start)
		if r.block(l, e) {
			ends = append(ends, e)
		}
	}
	for name := range start {
		var all []ast.Expr
		for _, e := range ends {
			for _, x := range e[name] {
				if !slices.Contains(all, x) && len(all) < maxVariants {
					all = append(all, x)
				}
			}
		}
		env[name] = all
	}
	return len(ends) > 0
}

func (r *stepReader) assign(s *ast.AssignStmt, env steps) {
	for i, l := range s.Lhs {
		id, ok := l.(*ast.Ident)
		if !ok || len(s.Lhs) != len(s.Rhs) {
			continue
		}
		if values := r.expand(s.Rhs[i], env); isQueryChain(s.Rhs[i]) && len(values) > 0 {
			env[id.Name] = values
			return
		}
		if s.Tok == token.ASSIGN || env[id.Name] != nil {
			defer delete(env, id.Name) // now something else, once the right side is read
		}
	}
	for _, l := range s.Lhs {
		if _, plain := l.(*ast.Ident); !plain {
			r.uses(l, env)
		}
	}
	for _, v := range s.Rhs {
		r.uses(v, env)
	}
}

// isQueryChain: e ends in a method that gives a query, so assigning it is a step and not a use.
func isQueryChain(e ast.Expr) bool {
	call, ok := e.(*ast.CallExpr)
	if !ok {
		return false
	}
	sel, ok := call.Fun.(*ast.SelectorExpr)
	return ok && slices.Contains([]string{"Collection", "CollectionGroup", "Where", "OrderBy", "Select", "Limit", "Offset", "StartAt", "StartAfter", "EndAt", "EndBefore"}, sel.Sel.Name)
}

// uses reads every query that n runs or hands on: a chain on a known variable, or the variable itself as an argument or a result.
func (r *stepReader) uses(n ast.Node, env steps) {
	if n == nil {
		return
	}
	ast.Inspect(n, func(n ast.Node) bool {
		switch n := n.(type) {
		case *ast.FuncLit:
			r.block(n.Body.List, maps.Clone(env))
			return false
		case *ast.CallExpr:
			if root := chainRoot(n); root != nil && env[root.Name] != nil {
				r.emit(n, r.expand(n, env))
				for _, a := range n.Args {
					r.uses(a, env)
				}
				return false
			}
		case *ast.Ident:
			r.emit(n, env[n.Name])
		}
		return true
	})
}

// chainRoot is the variable a method chain starts from, or nil.
func chainRoot(e ast.Expr) *ast.Ident {
	for {
		switch x := e.(type) {
		case *ast.CallExpr:
			sel, ok := x.Fun.(*ast.SelectorExpr)
			if !ok {
				return nil
			}
			e = sel.X
		case *ast.Ident:
			return x
		default:
			return nil
		}
	}
}

// expand rewrites a chain that starts from a known variable into chains that start from its collection.
func (r *stepReader) expand(e ast.Expr, env steps) []ast.Expr {
	root := chainRoot(e)
	if root == nil || env[root.Name] == nil {
		return []ast.Expr{e}
	}
	var out []ast.Expr
	for _, v := range env[root.Name] {
		out = append(out, replaceRoot(e, v))
	}
	return out
}

func replaceRoot(e, with ast.Expr) ast.Expr {
	call, ok := e.(*ast.CallExpr)
	if !ok {
		return with
	}
	sel := call.Fun.(*ast.SelectorExpr)
	return &ast.CallExpr{Fun: &ast.SelectorExpr{X: replaceRoot(sel.X, with), Sel: sel.Sel}, Lparen: call.Lparen, Args: call.Args, Rparen: call.Rparen}
}

func (r *stepReader) emit(at ast.Node, values []ast.Expr) {
	for _, v := range values {
		call, ok := v.(*ast.CallExpr)
		if !ok {
			continue
		}
		c, ok := readChain(call, r.consts, r.helpers, map[ast.Node]bool{})
		if !ok {
			continue
		}
		p := r.fset.Position(at.Pos())
		rel, err := filepath.Rel(r.base, p.Filename)
		if err != nil || rel == "." {
			rel = p.Filename
		}
		c.pos = filepath.ToSlash(rel) + ":" + strconv.Itoa(p.Line)
		if key := c.key(); !r.seen[key] {
			r.seen[key] = true
			r.out = append(r.out, c)
		}
	}
}

func (c queryChain) key() string {
	var b strings.Builder
	b.WriteString(c.pos + "|" + c.collection + "|" + strconv.FormatBool(c.group) + strconv.FormatBool(c.partial))
	b.WriteString("|" + strings.Join(c.equal, ",") + "|" + strings.Join(c.arrays, ","))
	for _, o := range c.order {
		b.WriteString("|" + o[0] + " " + o[1])
	}
	return b.String()
}

func TestStepChainsFollowAQueryThroughAFunction(t *testing.T) {
	for name, tt := range map[string]struct {
		body string
		want []string // "line: equality fields; order"
	}{
		"added later": {`q := c.Collection("a").Where("x", "==", 1)
			q = q.OrderBy("at", firestore.Desc)
			q.Documents(ctx)`, []string{"5: x; at DESCENDING"}},
		"only sometimes": {`q := c.Collection("a").Where("x", "==", 1)
			if b { q = q.Where("y", "==", 2) }
			q.OrderBy("at", firestore.Asc).Documents(ctx)`, []string{"5: x; at ASCENDING", "5: x,y; at ASCENDING"}},
		"one or the other": {`q := c.Collection("a").Where("x", "==", 1)
			if b { q = q.OrderBy("p", firestore.Asc) } else { q = q.OrderBy("r", firestore.Desc) }
			return q.Documents(ctx)`, []string{"5: x; p ASCENDING", "5: x; r DESCENDING"}},
		"a branch that returns does not reach the end": {`q := c.Collection("a").Where("x", "==", 1)
			if b { q = q.OrderBy("p", firestore.Asc); return q.Documents(ctx) }
			q.OrderBy("r", firestore.Desc).Documents(ctx)`, []string{"4: x; p ASCENDING", "5: x; r DESCENDING"}},
		"a switch": {`q := c.Collection("a").Where("x", "==", 1)
			switch k { case 1: q = q.Where("y", "==", 2); case 2: q = q.Where("z", "==", 2) }
			run(ctx, q)`, []string{"5: x; ", "5: x,y; ", "5: x,z; "}},
		"in a closure": {`q := c.Collection("a").Where("x", "==", 1)
			tx(func() { q.OrderBy("at", firestore.Asc).Documents(ctx) })`, []string{"4: x; at ASCENDING"}},
		"the variable is reused for something else": {`q := c.Collection("a").Where("x", "==", 1)
			q = other()
			q.OrderBy("at", firestore.Asc).Documents(ctx)`, nil},
		"started without a filter": {`q := c.Collection("a").Limit(5)
			q = q.Where("x", "==", 1).OrderBy("at", firestore.Asc)
			q.Documents(ctx)`, []string{"5: x; at ASCENDING"}},
	} {
		t.Run(name, func(t *testing.T) {
			fset := token.NewFileSet()
			f, err := parser.ParseFile(fset, "x.go", "package x\nfunc f() {\n"+tt.body+"\n}", 0)
			if err != nil {
				t.Fatal(err)
			}
			var got []string
			for _, c := range stepChains(fset, "x.go", []*ast.File{f}, map[string]string{}, map[string]string{}) {
				eq := slices.Sorted(slices.Values(c.equal))
				var order []string
				for _, o := range c.order {
					order = append(order, o[0]+" "+o[1])
				}
				got = append(got, c.pos[strings.LastIndex(c.pos, ":")+1:]+": "+strings.Join(eq, ",")+"; "+strings.Join(order, ","))
			}
			slices.Sort(got)
			slices.Sort(tt.want)
			if !slices.Equal(got, tt.want) {
				t.Errorf("got %q, want %q", got, tt.want)
			}
		})
	}
}
