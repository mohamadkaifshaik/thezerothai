package identity

// IAM control C2 as an AST-based CI guard using stdlib go/parser (no golang.org/x/tools/go/packages
// dependency). The runtime service account can read, disable and delete any Firebase Auth user, so only
// internal/identity's authAdmin wrapper (which enforces C1 and writes the C3 audit line) and the
// founder's own cmd/opsctl and cmd/seedstudio may use the Admin SDK's user-management methods.

import (
	"go/ast"
	"go/parser"
	"go/token"
	"io/fs"
	"os"
	"path/filepath"
	"slices"
	"strconv"
	"strings"
	"testing"
)

const (
	backendModule = "github.com/dzeroth/dzeroth/backend"
	authSDKPath   = "firebase.google.com/go/v4/auth"
	firebaseSDK   = "firebase.google.com/go/v4"
	identityPkg   = backendModule + "/internal/identity"
)

// authClientBuilderFiles (paths relative to backend/) are the only files that may build an Auth client with
// (*firebase.App).Auth: the token verifier (VerifyIDToken only, enforced by the first rule), apiserver.Build (which
// hands the client to authn and identity alone), the founder's opsctl and the founder's local Seed Studio.
var authClientBuilderFiles = []string{"pkg/platform/authn/firebase.go", "internal/apiserver/apiserver.go", "cmd/opsctl/", "cmd/seedstudio/"}

// guardedAuthMethods is the set of Firebase Admin Auth user/tenant-management methods outside the verify-only set.
var guardedAuthMethods = map[string]bool{
	"CreateUser":                        true,
	"UpdateUser":                        true,
	"DeleteUser":                        true,
	"DeleteUsers":                       true,
	"GetUser":                           true,
	"GetUserByEmail":                    true,
	"GetUserByPhoneNumber":              true,
	"GetUsers":                          true,
	"Users":                             true,
	"ImportUsers":                       true,
	"RevokeRefreshTokens":               true,
	"SetCustomUserClaims":               true,
	"CustomToken":                       true,
	"CustomTokenWithClaims":             true,
	"SessionCookie":                     true,
	"EmailVerificationLink":             true,
	"EmailVerificationLinkWithSettings": true,
	"PasswordResetLink":                 true,
	"PasswordResetLinkWithSettings":     true,
	"EmailSignInLink":                   true,
	"CreateTenant":                      true,
	"UpdateTenant":                      true,
	"DeleteTenant":                      true,
	"Tenant":                            true,
	"Tenants":                           true,
	"CreateOIDCProviderConfig":          true,
	"UpdateOIDCProviderConfig":          true,
	"DeleteOIDCProviderConfig":          true,
	"CreateSAMLProviderConfig":          true,
	"UpdateSAMLProviderConfig":          true,
	"DeleteSAMLProviderConfig":          true,
}

func mayUseAuthAdmin(rel string) bool {
	switch {
	case strings.HasPrefix(rel, "cmd/opsctl/"):
		return true
	case strings.HasPrefix(rel, "cmd/seedstudio/"):
		// Founder-approved (2026-12-21): Seed Studio is, like opsctl, a local-only tool run on the founder's machine
		// with the founder's own credentials. It only creates or updates the starter accounts its own vault created.
		return true
	case rel == "internal/apiserver/account_lifecycle_crash_integration_test.go":
		// Exact-path exception (founder-approved): a test-only, pure pass-through wrapper (crashAuth) that forwards
		// each call unchanged to the wrapper-built client and kills the instance afterwards, to inject crashes after
		// Auth calls. It implements no authorization and bypasses none in production code.
		return true
	case strings.HasPrefix(rel, "internal/identity/"):
		return rel == "internal/identity/authadmin.go" || strings.HasSuffix(rel, "_test.go")
	}
	return false
}

type parsedFile struct {
	rel  string
	fset *token.FileSet
	file *ast.File
}

type authGuardResult struct {
	violations  []string // sorted, "file:line: message"
	allowedUses int      // guarded uses inside the allowed packages: proves the walk saw real code
}

func parseModuleFiles(t *testing.T, root string, overlay map[string][]byte, subdirs ...string) []parsedFile {
	t.Helper()
	var out []parsedFile
	seen := map[string]bool{}

	parseOne := func(abs string, src any) {
		rel, err := filepath.Rel(root, abs)
		if err != nil {
			t.Fatalf("rel %s: %v", abs, err)
		}
		rel = filepath.ToSlash(rel)
		if seen[rel] {
			return
		}
		seen[rel] = true
		fset := token.NewFileSet()
		f, err := parser.ParseFile(fset, abs, src, 0)
		if err != nil {
			t.Fatalf("parse %s: %v", rel, err)
		}
		out = append(out, parsedFile{rel: rel, fset: fset, file: f})
	}

	for abs, src := range overlay {
		parseOne(abs, src)
	}

	roots := []string{root}
	if len(subdirs) > 0 {
		roots = nil
		for _, sd := range subdirs {
			roots = append(roots, filepath.Join(root, filepath.FromSlash(sd)))
		}
	}
	for _, r := range roots {
		if _, err := os.Stat(r); err != nil {
			continue
		}
		err := filepath.WalkDir(r, func(path string, d fs.DirEntry, err error) error {
			if err != nil {
				return err
			}
			if d.IsDir() {
				name := d.Name()
				if name == ".git" || name == "vendor" || name == "testdata" {
					return filepath.SkipDir
				}
				return nil
			}
			if !strings.HasSuffix(path, ".go") {
				return nil
			}
			parseOne(path, nil)
			return nil
		})
		if err != nil {
			t.Fatalf("walk %s: %v", r, err)
		}
	}
	return out
}

func fileImports(f *ast.File) map[string]bool {
	m := make(map[string]bool, len(f.Imports))
	for _, imp := range f.Imports {
		p, err := strconv.Unquote(imp.Path.Value)
		if err == nil {
			m[p] = true
		}
	}
	return m
}

func authAdminViolations(files []parsedFile) authGuardResult {
	var res authGuardResult
	seen := map[string]bool{}
	for _, pf := range files {
		imports := fileImports(pf.file)
		hasFirebase := imports[firebaseSDK]
		hasAuthSDK := imports[authSDKPath]
		hasIdentity := imports[identityPkg] || strings.HasPrefix(pf.rel, "internal/identity/")
		canBuildAuth := slices.ContainsFunc(authClientBuilderFiles, func(p string) bool {
			return strings.HasPrefix(pf.rel, p)
		})

		if !hasFirebase && !hasAuthSDK && !hasIdentity {
			continue
		}

		var stack []ast.Node
		ast.Inspect(pf.file, func(n ast.Node) bool {
			if n == nil {
				stack = stack[:len(stack)-1]
				return false
			}
			var parent ast.Node
			if len(stack) > 0 {
				parent = stack[len(stack)-1]
			}
			stack = append(stack, n)

			sel, ok := n.(*ast.SelectorExpr)
			if !ok {
				return true
			}
			name := sel.Sel.Name
			pos := pf.fset.Position(sel.Sel.Pos())
			where := pf.rel + ":" + strconv.Itoa(pos.Line)

			// Check (*firebase.App).Auth client construction outside allowed builder files.
			if name == "Auth" && hasFirebase && !canBuildAuth {
				if k := where + name; !seen[k] {
					seen[k] = true
					res.violations = append(res.violations, where+": builds a Firebase Auth admin client outside the allowed files (ADR-0011 C2)")
				}
				return true
			}

			// Check guarded Firebase Admin Auth methods.
			if guardedAuthMethods[name] {
				// Ignore slice/field accesses like `r.Users[0]` or `len(r.Users)` that share a name with an SDK method.
				if idx, ok := parent.(*ast.IndexExpr); ok && idx.X == sel {
					return true
				}
				if call, ok := parent.(*ast.CallExpr); ok && call.Fun != sel {
					if fn, ok := call.Fun.(*ast.Ident); ok && fn.Name == "len" {
						return true
					}
				}
				if mayUseAuthAdmin(pf.rel) {
					res.allowedUses++
				} else if hasAuthSDK || hasFirebase || hasIdentity {
					// Avoid false positives on non-auth types that happen to share a generic method name
					// (e.g. a repo or struct method like Users) unless the file actually references the
					// Auth SDK, firebase.App, or identity.AuthClient/AuthBaselineClient.
					if !hasAuthSDK && !hasFirebase && !referencesIdentityAuthClient(pf.file) {
						return true
					}
					if k := where + name; !seen[k] {
						seen[k] = true
						res.violations = append(res.violations, where+": uses the Firebase Admin Auth method "+name+" outside internal/identity/authadmin.go and cmd/opsctl (ADR-0011 C2)")
					}
				}
			}
			return true
		})
	}
	slices.Sort(res.violations)
	return res
}

func referencesIdentityAuthClient(f *ast.File) bool {
	found := false
	ast.Inspect(f, func(n ast.Node) bool {
		if found {
			return false
		}
		if id, ok := n.(*ast.Ident); ok && (id.Name == "AuthClient" || id.Name == "AuthBaselineClient") {
			found = true
			return false
		}
		return true
	})
	return found
}

func backendRoot(t *testing.T) string {
	t.Helper()
	root, err := filepath.Abs(filepath.Join("..", ".."))
	if err != nil {
		t.Fatal(err)
	}
	return root
}

// TestAuthAdminConfinement is the CI guard of IAM control C2.
func TestAuthAdminConfinement(t *testing.T) {
	root := backendRoot(t)
	files := parseModuleFiles(t, root, nil)
	if len(files) < 100 {
		t.Fatalf("parsed only %d files: the load root is wrong", len(files))
	}
	res := authAdminViolations(files)
	if len(res.violations) > 0 {
		t.Fatalf("Firebase Admin Auth use outside the narrow wrapper:\n%s", strings.Join(res.violations, "\n"))
	}
	if res.allowedUses == 0 {
		t.Error("saw no Auth admin method use in internal/identity or cmd/opsctl: the AST walk is not resolving the SDK")
	}
	// The one place that builds the client hands it only to authn (VerifyIDToken) and identity.
	b, err := os.ReadFile(filepath.Join(root, "internal", "apiserver", "apiserver.go")) //nolint:gosec // G304: this repository's own source
	if err != nil {
		t.Fatal(err)
	}
	if n := strings.Count(string(b), "authAdminClient"); n != 4 {
		t.Errorf("apiserver.go mentions authAdminClient %d times, want 4 (built once, passed to authn.NewIDTokenVerifierFromClient, identity.WithSignupAuth and identity.NewLifecycle)", n)
	}
}

// TestAuthAdminConfinement_ClosedHoles feeds the guard the evasions and requires each to be caught.
func TestAuthAdminConfinement_ClosedHoles(t *testing.T) {
	root := backendRoot(t)
	files := map[string]string{
		"internal/sneaky/a.go": "package sneaky\nimport (\n\t\"context\"\n\tfirebase \"firebase.google.com/go/v4\"\n)\n" +
			"func A(ctx context.Context, app *firebase.App) error { c, _ := app.Auth(ctx); return c.DeleteUser(ctx, \"someone-else\") }\n",
		"internal/sneaky/b.go": "package sneaky\nimport fbauth \"firebase.google.com/go/v4/auth\"\n" +
			"func B(c *fbauth.Client) { del := c.DeleteUser; _ = del }\n",
		"internal/sneaky/c.go": "package sneaky\nimport (\n\t\"context\"\n\tfbauth \"firebase.google.com/go/v4/auth\"\n)\n" +
			"type wrap struct{ *fbauth.Client }\n" +
			"func C(ctx context.Context, w wrap) error { return w.DeleteUser(ctx, \"u\") }\n" +
			"func D(ctx context.Context, tc *fbauth.TenantClient) error { return tc.DeleteUser(ctx, \"u\") }\n",
		"pkg/platform/authn/zz_evil.go": "package authn\nimport (\n\t\"context\"\n\tfbauth \"firebase.google.com/go/v4/auth\"\n)\n" +
			"type zzEvil struct{ client *fbauth.Client }\n" +
			"func (e zzEvil) wipe(ctx context.Context) error { return e.client.RevokeRefreshTokens(ctx, \"u\") }\n",
		"internal/apiserver/zz_builder.go": "package apiserver\nimport (\n\t\"context\"\n\tfirebase \"firebase.google.com/go/v4\"\n)\n" +
			"func zzBuild(ctx context.Context, app *firebase.App) { _, _ = app.Auth(ctx) }\n",
		"internal/sneaky/d.go": "package sneaky\nimport (\n\t\"context\"\n\t\"github.com/dzeroth/dzeroth/backend/internal/identity\"\n)\n" +
			"func E(ctx context.Context, c identity.AuthClient) error { return c.DeleteUser(ctx, \"u\") }\n",
		"internal/identity/zz_server.go": "package identity\nimport (\n\t\"context\"\n\tfbauth \"firebase.google.com/go/v4/auth\"\n)\n" +
			"func zzSDK(ctx context.Context, c *fbauth.Client) error { return c.DeleteUser(ctx, \"u\") }\n" +
			"func zzIface(ctx context.Context, c AuthClient) error { return c.RevokeRefreshTokens(ctx, \"u\") }\n" +
			"func zzBaselineIface(ctx context.Context, c AuthBaselineClient) error { _, err := c.GetUsers(ctx, nil); return err }\n",
		"internal/identity/zz_ok_test.go": "package identity\nimport (\n\t\"context\"\n\tfbauth \"firebase.google.com/go/v4/auth\"\n)\n" +
			"func zzOK(ctx context.Context, c *fbauth.Client) error { _, _ = c.VerifyIDToken(ctx, \"t\"); return c.DeleteUser(ctx, \"u\") }\n",
	}
	overlay := map[string][]byte{}
	for rel, src := range files {
		overlay[filepath.Join(root, filepath.FromSlash(rel))] = []byte(src)
	}
	parsed := parseModuleFiles(t, root, overlay, "internal/sneaky", "pkg/platform/authn", "internal/apiserver", "internal/identity")
	res := authAdminViolations(parsed)
	byFile := map[string]int{}
	for _, v := range res.violations {
		byFile[v[:strings.Index(v, ":")]]++
	}
	want := map[string]int{
		"internal/sneaky/a.go":             2,
		"internal/sneaky/b.go":             1,
		"internal/sneaky/c.go":             2,
		"internal/sneaky/d.go":             1,
		"internal/identity/zz_server.go":   3,
		"pkg/platform/authn/zz_evil.go":    1,
		"internal/apiserver/zz_builder.go": 1,
	}
	for f, n := range want {
		if byFile[f] != n {
			t.Errorf("%s: %d violations, want %d\nall: %v", f, byFile[f], n, res.violations)
		}
	}
	if len(byFile) != len(want) {
		t.Errorf("violations in unexpected files (identity's real files and the verifier's real code must stay clean): %v", res.violations)
	}
}
