package main

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"

	"connectrpc.com/connect"

	identityv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1/identityv1connect"
)

// fakeUser is one account the fake Auth emulator knows.
type fakeUser struct {
	UID   string
	Email string
}

// fakeFirebase plays the Firebase Auth emulator for the Admin SDK (lookup, create, update) and for
// signInWithPassword. It answers by path suffix, so the exact project paths do not matter.
type fakeFirebase struct {
	srv *httptest.Server

	mu           sync.Mutex
	users        map[string]fakeUser // by uid
	passwords    map[string]string   // by email
	updates      []map[string]any    // accounts:update bodies, in order
	updateStatus int                 // non-zero: accounts:update answers this status
	created      int
}

func newFakeFirebase(t *testing.T) *fakeFirebase {
	t.Helper()
	f := &fakeFirebase{users: map[string]fakeUser{}, passwords: map[string]string{}}
	f.srv = httptest.NewServer(http.HandlerFunc(f.serve))
	t.Cleanup(f.srv.Close)
	return f
}

// URL is the emulator profile's AuthEmulatorURL.
func (f *fakeFirebase) URL() string { return f.srv.URL }

// addUser registers a Firebase user with its current password.
func (f *fakeFirebase) addUser(uid, email, password string) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.users[uid] = fakeUser{UID: uid, Email: email}
	f.passwords[email] = password
}

func (f *fakeFirebase) updateCount() int {
	f.mu.Lock()
	defer f.mu.Unlock()
	return len(f.updates)
}

func (f *fakeFirebase) serve(w http.ResponseWriter, r *http.Request) {
	var body map[string]any
	_ = json.NewDecoder(r.Body).Decode(&body)
	f.mu.Lock()
	defer f.mu.Unlock()
	reply := func(status int, v any) {
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(status)
		_ = json.NewEncoder(w).Encode(v)
	}
	path := r.URL.Path
	switch {
	case strings.HasSuffix(path, "accounts:lookup"):
		var found []map[string]any
		for _, u := range f.users {
			if matches(body["localId"], u.UID) || matches(body["email"], u.Email) {
				found = append(found, map[string]any{"localId": u.UID, "email": u.Email, "emailVerified": true})
			}
		}
		if len(found) == 0 {
			reply(http.StatusOK, map[string]any{})
			return
		}
		reply(http.StatusOK, map[string]any{"users": found})
	case strings.HasSuffix(path, "/accounts"):
		f.created++
		uid := fmt.Sprintf("u-%d", f.created)
		email, _ := body["email"].(string)
		pw, _ := body["password"].(string)
		f.users[uid] = fakeUser{UID: uid, Email: email}
		f.passwords[email] = pw
		reply(http.StatusOK, map[string]any{"localId": uid})
	case strings.HasSuffix(path, "accounts:update"):
		f.updates = append(f.updates, body)
		if f.updateStatus != 0 {
			reply(f.updateStatus, map[string]any{"error": map[string]any{"code": f.updateStatus, "message": "INTERNAL_ERROR"}})
			return
		}
		uid, _ := body["localId"].(string)
		u := f.users[uid]
		if pw, ok := body["password"].(string); ok {
			f.passwords[u.Email] = pw
		}
		if email, ok := body["email"].(string); ok {
			delete(f.passwords, u.Email)
			u.Email = email
			f.users[uid] = u
		}
		reply(http.StatusOK, map[string]any{"localId": uid})
	case strings.HasSuffix(path, "accounts:signInWithPassword"):
		email, _ := body["email"].(string)
		pw, _ := body["password"].(string)
		if want, ok := f.passwords[email]; !ok || want != pw {
			reply(http.StatusBadRequest, map[string]any{"error": map[string]any{"code": 400, "message": "INVALID_LOGIN_CREDENTIALS"}})
			return
		}
		uid := ""
		for _, u := range f.users {
			if u.Email == email {
				uid = u.UID
			}
		}
		reply(http.StatusOK, map[string]any{"idToken": "tok-" + uid, "expiresIn": "3600", "localId": uid})
	default:
		reply(http.StatusNotFound, map[string]any{"error": map[string]any{"message": "fake: no route " + path}})
	}
}

// matches reports whether a lookup field (a list of strings) names want.
func matches(field any, want string) bool {
	list, _ := field.([]any)
	for _, v := range list {
		if s, _ := v.(string); s == want && want != "" {
			return true
		}
	}
	return false
}

// newEmulatorVault is a vault in a temp dir whose emulator profile (the active one) points at f.
func newEmulatorVault(t *testing.T, f *fakeFirebase) *Vault {
	t.Helper()
	v, err := OpenVault(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	_, profiles, _ := v.Profiles()
	emu := profiles[EnvEmulator]
	emu.AuthEmulatorURL = f.URL()
	if err := v.SetEnv(EnvEmulator, &emu, ""); err != nil {
		t.Fatal(err)
	}
	return v
}

// fakeIdentity plays the API's IdentityService only (any other service, media uploads included, answers 404). It
// counts CreateProfile and UpdateProfile calls.
type fakeIdentity struct {
	identityv1connect.UnimplementedIdentityServiceHandler
	srv *httptest.Server

	mu            sync.Mutex
	createProfile int
	updateProfile int
	refuseAuth    bool // UpdateProfile answers UNAUTHENTICATED, as the API does for a token cut by a password change
	// updateErrs are UpdateProfile's next answers, one per call (nil: it succeeds); profileUpdates is what each call asked.
	updateErrs     []error
	profileUpdates []*identityv1.UpdateProfileRequest
}

func newFakeIdentity(t *testing.T) *fakeIdentity {
	t.Helper()
	f := &fakeIdentity{}
	path, h := identityv1connect.NewIdentityServiceHandler(f)
	mux := http.NewServeMux()
	mux.Handle(path, h)
	f.srv = httptest.NewServer(mux)
	t.Cleanup(f.srv.Close)
	return f
}

func (f *fakeIdentity) CreateProfile(_ context.Context, req *connect.Request[identityv1.CreateProfileRequest]) (*connect.Response[identityv1.CreateProfileResponse], error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.createProfile++
	return connect.NewResponse(&identityv1.CreateProfileResponse{
		Profile: &identityv1.Profile{PublicId: "p-" + req.Msg.GetHandle()},
	}), nil
}

func (f *fakeIdentity) UpdateProfile(_ context.Context, req *connect.Request[identityv1.UpdateProfileRequest]) (*connect.Response[identityv1.UpdateProfileResponse], error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.updateProfile++
	f.profileUpdates = append(f.profileUpdates, req.Msg)
	if len(f.updateErrs) > 0 {
		err := f.updateErrs[0]
		f.updateErrs = f.updateErrs[1:]
		if err != nil {
			return nil, err
		}
	}
	if f.refuseAuth {
		return nil, connect.NewError(connect.CodeUnauthenticated, errors.New("you were signed out on this device, please sign in again"))
	}
	return connect.NewResponse(&identityv1.UpdateProfileResponse{}), nil
}

func (f *fakeIdentity) updates() int {
	f.mu.Lock()
	defer f.mu.Unlock()
	return f.updateProfile
}

// pointAPIAt makes the vault's emulator profile call api for the app's API.
func pointAPIAt(t *testing.T, v *Vault, api *fakeIdentity) {
	t.Helper()
	_, profiles, _ := v.Profiles()
	emu := profiles[EnvEmulator]
	emu.APIURL = api.srv.URL
	emu.PaceMillis = 0
	if err := v.SetEnv(EnvEmulator, &emu, ""); err != nil {
		t.Fatal(err)
	}
}
