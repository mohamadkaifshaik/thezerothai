package keys

import (
	"context"
	"crypto/ed25519"
	"encoding/base64"
	"encoding/hex"
	"strconv"
	"strings"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	keysv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/keys/v1"
)

// Device-signed writes (Keys audit K-2): with SignedWritesFlag on, an upload and a SIGN_OUT removal need a proof that one
// of the caller's devices holds its private key.

// TestWriteDigest_MatchesTheApp pins the bytes app/test/features/keys/device_write_proof_test.dart pins: change both
// together.
func TestWriteDigest_MatchesTheApp(t *testing.T) {
	const dev = "device-alice-0000001"
	for _, tc := range []struct {
		name       string
		op         WriteOp
		packages   [][]byte
		lastResort []byte
		want       string
	}{
		{"upload", WriteUpload, [][]byte{[]byte("kp-1"), []byte("kp-22")}, []byte("lr"), "7afdf185f1e0d68fd79d98704f0f495b083e11bd85ff7ffc6b9a2f49010257b9"},
		{"empty upload", WriteUpload, nil, nil, "b4250c4ec2b6bd1187bb0fc2052dc7b71e0420221ab96772ef5a5a6e308214fd"},
		{"sign-out", WriteSignOut, nil, nil, "aaac6abf35923e61945beb4cf8608654ab4bce051a13696b1b2bc019f8808e16"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			d := WriteDigest(tc.op, "uid-alice", dev, t0, tc.packages, tc.lastResort)
			if got := hex.EncodeToString(d[:]); got != tc.want {
				t.Fatalf("digest\n got %s\nwant %s", got, tc.want)
			}
		})
	}
}

// TestWriteProof_CanNeverPassAsAnApproval: the tag sits where an approval names the approved device, and Approve takes
// only a valid device id there.
func TestWriteProof_CanNeverPassAsAnApproval(t *testing.T) {
	if ValidDeviceID(WriteProofTag) {
		t.Fatalf("%q is a valid device id", WriteProofTag)
	}
	if n := len(WriteProofTag); n < 16 || n > 64 {
		t.Fatalf("the engine signs only a 16-64 byte approved id, the tag is %d bytes", n)
	}
	r := newProofRig(t, true)
	r.register(t, devA1)
	_, err := r.svc.Approve(context.Background(), uidA, WriteProofTag, devA1, make([]byte, 64))
	wantValidation(t, err, "device_id")
}

func TestParseWriteProof(t *testing.T) {
	sig := base64.RawURLEncoding.EncodeToString(make([]byte, 64))
	ok := "v1." + devA1 + ".1795003200." + sig
	p, err := ParseWriteProof(ok)
	if err != nil || p.Signer != devA1 || !p.SignedAt.Equal(t0) || len(p.Signature) != 64 {
		t.Fatalf("ParseWriteProof(ok) = %+v, %v", p, err)
	}
	for _, bad := range []string{
		"",
		"v2." + devA1 + ".1795003200." + sig,
		"v1.short.1795003200." + sig,
		"v1." + devA1 + ".0." + sig,
		"v1." + devA1 + ".-5." + sig,
		"v1." + devA1 + ".soon." + sig,
		"v1." + devA1 + ".1795003200." + base64.RawURLEncoding.EncodeToString(make([]byte, 63)),
		"v1." + devA1 + ".1795003200." + base64.StdEncoding.EncodeToString(make([]byte, 64)),
		"v1." + devA1 + ".1795003200." + sig + ".extra",
	} {
		if _, err := ParseWriteProof(bad); err == nil {
			t.Errorf("ParseWriteProof(%q) accepted", bad)
		}
	}
}

type proofRig struct {
	svc  Service
	repo *fakeRepo
	clk  *fakeClock
	keys map[string]ed25519.PrivateKey
}

// newProofRig: alice has the e2ee flag on, and SignedWritesFlag when signed.
func newProofRig(t *testing.T, signed bool) *proofRig {
	t.Helper()
	r := &proofRig{repo: newFakeRepo(), clk: &fakeClock{t: t0}, keys: map[string]ed25519.PrivateKey{}}
	perm := &fakePermission{refuse: map[string]error{}, shares: map[string]bool{}}
	r.svc = New(Deps{Repo: r.repo, Now: r.clk.now, Permission: perm, ConversationID: fakeConvID,
		Flags: fakeFlags{on: map[string]bool{uidA: true}, hold: map[string]bool{uidA: true}, signed: map[string]bool{uidA: signed}}})
	return r
}

// register registers id for alice (held when she already has a device) with no upload.
func (r *proofRig) register(t *testing.T, id string) {
	t.Helper()
	pub, priv, err := ed25519.GenerateKey(nil)
	if err != nil {
		t.Fatal(err)
	}
	r.keys[id] = priv
	if _, err := r.svc.Register(context.Background(), uidA, id, pub); err != nil {
		t.Fatal(err)
	}
}

// proof is signer's header value for one write of alice's at signedAt.
func (r *proofRig) proof(signer string, op WriteOp, deviceID string, signedAt time.Time, packages [][]byte, lastResort []byte) string {
	d := WriteDigest(op, uidA, deviceID, signedAt, packages, lastResort)
	sig := ed25519.Sign(r.keys[signer], WriteProofMessage(signer, d))
	return "v1." + signer + "." + strconv.FormatInt(signedAt.Unix(), 10) + "." + base64.RawURLEncoding.EncodeToString(sig)
}

func (r *proofRig) upload(proof string, packages [][]byte, lastResort []byte) error {
	_, _, err := r.svc.Upload(withDeviceProof(context.Background(), proof), uidA, devA1, packages, lastResort)
	return err
}

func (r *proofRig) signOut(proof, deviceID string) error {
	_, err := r.svc.RemoveDevice(withDeviceProof(context.Background(), proof), uidA, deviceID, RemoveSignOut)
	return err
}

func TestWriteProof_FlagOffNeedsNoProof(t *testing.T) {
	r := newProofRig(t, false)
	r.register(t, devA1)
	if err := r.upload("", [][]byte{[]byte("kp")}, nil); err != nil {
		t.Fatalf("unsigned upload with the flag off: %v", err)
	}
	// A malformed proof is not even read with the flag off.
	if err := r.upload("garbage", [][]byte{[]byte("kp-2")}, nil); err != nil {
		t.Fatalf("upload with a malformed proof and the flag off: %v", err)
	}
	if err := r.signOut("", devA1); err != nil {
		t.Fatalf("unsigned sign-out with the flag off: %v", err)
	}
}

func TestWriteProof_UploadNeedsTheDevicesOwnProof(t *testing.T) {
	pkgs := [][]byte{[]byte("kp-1"), []byte("kp-2")}
	lr := []byte("lr")
	for _, tc := range []struct {
		name  string
		proof func(r *proofRig) string
		ok    bool
	}{
		{"its own proof", func(r *proofRig) string { return r.proof(devA1, WriteUpload, devA1, t0, pkgs, lr) }, true},
		{"its own proof, signed 9 minutes ago", func(r *proofRig) string {
			return r.proof(devA1, WriteUpload, devA1, t0.Add(-9*time.Minute), pkgs, lr)
		}, true},
		{"no proof", func(*proofRig) string { return "" }, false},
		{"malformed", func(*proofRig) string { return "v1." + devA1 }, false},
		{"stale", func(r *proofRig) string { return r.proof(devA1, WriteUpload, devA1, t0.Add(-11*time.Minute), pkgs, lr) }, false},
		{"from the future", func(r *proofRig) string { return r.proof(devA1, WriteUpload, devA1, t0.Add(11*time.Minute), pkgs, lr) }, false},
		{"other packages", func(r *proofRig) string {
			return r.proof(devA1, WriteUpload, devA1, t0, [][]byte{[]byte("kp-1"), []byte("junk")}, lr)
		}, false},
		{"another last-resort package", func(r *proofRig) string { return r.proof(devA1, WriteUpload, devA1, t0, pkgs, []byte("junk")) }, false},
		{"a sign-out proof", func(r *proofRig) string { return r.proof(devA1, WriteSignOut, devA1, t0, nil, nil) }, false},
		{"signed by another of her devices", func(r *proofRig) string { return r.proof(devA2, WriteUpload, devA1, t0, pkgs, lr) }, false},
		{"another device's key under this device's name", func(r *proofRig) string {
			d := WriteDigest(WriteUpload, uidA, devA1, t0, pkgs, lr)
			sig := ed25519.Sign(r.keys[devA2], WriteProofMessage(devA1, d))
			return "v1." + devA1 + ".1795003200." + base64.RawURLEncoding.EncodeToString(sig)
		}, false},
		{"signed by an unknown device", func(r *proofRig) string {
			_, priv, _ := ed25519.GenerateKey(nil)
			r.keys[devA3] = priv
			return r.proof(devA3, WriteUpload, devA1, t0, pkgs, lr)
		}, false},
	} {
		t.Run(tc.name, func(t *testing.T) {
			r := newProofRig(t, true)
			r.register(t, devA1)
			r.register(t, devA2)
			err := r.upload(tc.proof(r), pkgs, lr)
			if tc.ok {
				if err != nil {
					t.Fatalf("upload refused: %v", err)
				}
				if got := len(r.repo.pool[devKey(uidA, devA1)]); got != 2 {
					t.Fatalf("pool = %d, want 2", got)
				}
				return
			}
			wantValidation(t, err, fieldDeviceProof)
			if got := len(r.repo.pool[devKey(uidA, devA1)]); got != 0 {
				t.Fatalf("a refused upload stored %d packages", got)
			}
		})
	}
}

func TestWriteProof_UploadForAnUnlistedDeviceIsTheRepositorysAnswer(t *testing.T) {
	r := newProofRig(t, true)
	r.register(t, devA2)
	// devA1 was never registered: no proof is asked for, the repository answers NOT_FOUND as before.
	wantErr(t, r.upload("", [][]byte{[]byte("kp")}, nil), connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED)
}

func TestWriteProof_SignOut(t *testing.T) {
	for _, tc := range []struct {
		name    string
		proof   func(r *proofRig) string
		release bool // devA2's hold is released (approved) first
		ok      bool
	}{
		{"its own proof", func(r *proofRig) string { return r.proof(devA1, WriteSignOut, devA1, t0, nil, nil) }, false, true},
		{"from her other usable device", func(r *proofRig) string { return r.proof(devA2, WriteSignOut, devA1, t0, nil, nil) }, true, true},
		{"from her other device still held", func(r *proofRig) string { return r.proof(devA2, WriteSignOut, devA1, t0, nil, nil) }, false, false},
		{"no proof", func(*proofRig) string { return "" }, false, false},
		{"for another device", func(r *proofRig) string { return r.proof(devA1, WriteSignOut, devA2, t0, nil, nil) }, false, false},
		{"an upload proof", func(r *proofRig) string { return r.proof(devA1, WriteUpload, devA1, t0, nil, nil) }, false, false},
		{"stale", func(r *proofRig) string { return r.proof(devA1, WriteSignOut, devA1, t0.Add(-time.Hour), nil, nil) }, false, false},
	} {
		t.Run(tc.name, func(t *testing.T) {
			r := newProofRig(t, true)
			r.register(t, devA1)
			r.register(t, devA2) // held: alice already has devA1
			if tc.release {
				pub := r.keys[devA2].Public().(ed25519.PublicKey)
				sig := ed25519.Sign(r.keys[devA1], DeviceApprovalMessage(devA1, devA2, pub))
				if _, err := r.svc.Approve(context.Background(), uidA, devA2, devA1, sig); err != nil {
					t.Fatal(err)
				}
			}
			err := r.signOut(tc.proof(r), devA1)
			still := r.repo.find(uidA, devA1) >= 0
			if tc.ok {
				if err != nil || still {
					t.Fatalf("sign-out = %v, device still there = %v", err, still)
				}
				return
			}
			wantValidation(t, err, fieldDeviceProof)
			if !still {
				t.Fatal("a refused sign-out removed the device")
			}
		})
	}
}

func TestWriteProof_SignOutOfAnUnlistedDeviceNeedsNoProof(t *testing.T) {
	r := newProofRig(t, true)
	r.register(t, devA2)
	if err := r.signOut("", devA1); err != nil {
		t.Fatalf("sign-out of a device that is not there: %v", err)
	}
}

func TestWriteProof_RemoteRemovalNeedsNoProof(t *testing.T) {
	r := newProofRig(t, true)
	r.register(t, devA1)
	r.register(t, devA2)
	_, err := r.svc.RemoveDevice(context.Background(), uidA, devA2, RemoveRemote)
	if err != nil && strings.Contains(err.Error(), fieldDeviceProof) {
		t.Fatalf("a REMOTE removal asked for a device proof: %v", err)
	}
}

// TestServer_PassesTheDeviceProofHeader: the handler hands the header, untouched, to the service of both writes.
func TestServer_PassesTheDeviceProofHeader(t *testing.T) {
	on := fakeFlags{on: map[string]bool{srvCaller: true}}
	const proof = "v1.device-0123456789ab.1795003200.sig"
	svc := &fakeService{}
	up := connect.NewRequest(&keysv1.UploadKeyPackagesRequest{IdempotencyKey: srvKey, DeviceId: srvDevice, KeyPackages: [][]byte{{1}}})
	up.Header().Set(DeviceProofHeader, proof)
	if _, err := NewServer(on, svc).UploadKeyPackages(srvCtx(srvCaller), up); err != nil {
		t.Fatal(err)
	}
	if svc.proof != proof {
		t.Fatalf("upload: the service saw %q", svc.proof)
	}
	svc = &fakeService{}
	rm := connect.NewRequest(&keysv1.RemoveKeyDeviceRequest{IdempotencyKey: srvKey, DeviceId: srvDevice,
		Reason: keysv1.RemoveReason_REMOVE_REASON_SIGN_OUT})
	rm.Header().Set(DeviceProofHeader, proof)
	if _, err := NewServer(on, svc).RemoveKeyDevice(srvCtx(srvCaller), rm); err != nil {
		t.Fatal(err)
	}
	if svc.proof != proof {
		t.Fatalf("remove: the service saw %q", svc.proof)
	}
}
