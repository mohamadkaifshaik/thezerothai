package identity

import (
	"io/fs"
	"os"
	"path/filepath"
	"reflect"
	"slices"
	"strings"
	"testing"
)

// TestSignInTrust_OnlyKeysWiring enforces §4.6 / §7: SignInTrust is reachable from outside identity only through
// apiserver/keys_wiring.go, which hands it to keys' REMOTE RemoveDevice. It is not a method of Service or SessionCuts,
// identity.SignInTrust is named outside identity only in keys_wiring.go, and SignInTrust / SignInMethodTrusted appear
// outside identity only in keys_wiring.go and keys' seam (api.go, service.go). Test files are exempt (fakes).
func TestSignInTrust_OnlyKeysWiring(t *testing.T) {
	for _, iface := range []reflect.Type{reflect.TypeFor[Service](), reflect.TypeFor[SessionCuts]()} {
		if _, ok := iface.MethodByName("SignInMethodTrusted"); ok {
			t.Errorf("%s has SignInMethodTrusted: SignInTrust must stay confined to keys_wiring", iface)
		}
	}
	root, err := filepath.Abs(filepath.Join("..", ".."))
	if err != nil {
		t.Fatal(err)
	}
	allowedIface := []string{"internal/apiserver/keys_wiring.go"}
	allowedRefs := []string{"internal/apiserver/keys_wiring.go", "internal/keys/api.go", "internal/keys/service.go"}
	var badIface, badRefs []string
	err = filepath.WalkDir(root, func(path string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		rel := filepath.ToSlash(strings.TrimPrefix(path, root+string(filepath.Separator)))
		if d.IsDir() {
			if rel == "gen" || rel == "internal/identity" || strings.HasPrefix(d.Name(), ".") {
				return filepath.SkipDir
			}
			return nil
		}
		if !strings.HasSuffix(rel, ".go") || strings.HasSuffix(rel, "_test.go") {
			return nil
		}
		b, err := os.ReadFile(path) //nolint:gosec // a repository source file under the module root
		if err != nil {
			return err
		}
		src := string(b)
		if strings.Contains(src, "identity.SignInTrust") && !slices.Contains(allowedIface, rel) {
			badIface = append(badIface, rel)
		}
		if (strings.Contains(src, "SignInTrust") || strings.Contains(src, "SignInMethodTrusted")) && !slices.Contains(allowedRefs, rel) {
			badRefs = append(badRefs, rel)
		}
		return nil
	})
	if err != nil {
		t.Fatal(err)
	}
	if len(badIface) > 0 {
		t.Errorf("identity.SignInTrust is held outside apiserver/keys_wiring.go: %v", badIface)
	}
	if len(badRefs) > 0 {
		t.Errorf("SignInTrust/SignInMethodTrusted is referenced outside keys_wiring.go and keys' seam: %v", badRefs)
	}
	for _, f := range allowedRefs {
		if _, err := os.Stat(filepath.Join(root, filepath.FromSlash(f))); err != nil {
			t.Errorf("allowed file %s not found under %s: %v", f, root, err)
		}
	}
}
