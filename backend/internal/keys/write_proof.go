package keys

import (
	"context"
	"crypto/ed25519"
	"crypto/sha256"
	"encoding/base64"
	"encoding/binary"
	"errors"
	"strconv"
	"strings"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// Device-signed writes (Keys audit K-2): with SignedWritesFlag on for the caller, an UploadKeyPackages and a SIGN_OUT
// RemoveKeyDevice must carry a proof that a device of the caller holds its private key, so a stolen sign-in alone can no
// longer fill a device's pool with junk, replace its last-resort package or delete one of the user's devices. A REMOTE
// removal keeps its own guard (a recent sign-in) and carries no proof.
//
// The proof travels in the DeviceProofHeader request header, so the wire messages and the generated code stay as they
// are: "v1.<signer device id>.<unix seconds>.<signature>", the signature being 64 bytes of Ed25519 in unpadded base64url.
// It is signed with the device's existing approval signer (dzmls::approve_device, which the app already calls), over
// DeviceApprovalMessage(signer, WriteProofTag, WriteDigest(...)). WriteProofTag holds ':', which ValidDeviceID never
// accepts, so no write proof can ever pass as the approval of a device (Approve takes only a valid device id).

// SignedWritesFlag is the wire name of FEATURE_KEYS_SIGNED_WRITES. Off (the default everywhere): a proof is neither
// needed nor checked; whether one came is noted on the request line (device_proof=absent|present), so the share of
// signing builds can be read before the flag goes on. On for the caller: Upload and a SIGN_OUT removal need a valid
// proof (VALIDATION "device_proof" otherwise). Turn it on only for users whose app builds sign (a version floor first).
const SignedWritesFlag = "keys_signed_writes"

// DeviceProofHeader is the request header carrying the proof.
const DeviceProofHeader = "X-Dz-Device-Proof"

// WriteProofTag stands where an approval names the approved device. Its ':' keeps it from ever being a device id.
const WriteProofTag = "dzeroth:keys-write:v1"

// writeDigestLabel opens every write digest.
const writeDigestLabel = "dzeroth/keys-write/v1"

// WriteProofMaxSkew is how far a proof's time may be from the server's, either way.
const WriteProofMaxSkew = 10 * time.Minute

// proofVersion is the only proof format this server reads.
const proofVersion = "v1"

// WriteOp is the write a proof is for.
type WriteOp byte

const (
	// WriteUpload is UploadKeyPackages.
	WriteUpload WriteOp = 1
	// WriteSignOut is a SIGN_OUT RemoveKeyDevice.
	WriteSignOut WriteOp = 2
)

// Request-line field of the proof's presence and of a refusal's cause.
const (
	fieldDeviceProof = "device_proof"
	proofAbsent      = "absent"
	proofPresent     = "present"
)

// WriteProof is a parsed DeviceProofHeader.
type WriteProof struct {
	Signer    string
	SignedAt  time.Time
	Signature []byte
}

var errBadProof = errors.New("keys: malformed device proof")

// ParseWriteProof reads a DeviceProofHeader value. Anything but "v1.<device id>.<unix seconds>.<64-byte signature>" is
// an error.
func ParseWriteProof(v string) (WriteProof, error) {
	parts := strings.Split(v, ".")
	if len(parts) != 4 || parts[0] != proofVersion || !ValidDeviceID(parts[1]) {
		return WriteProof{}, errBadProof
	}
	secs, err := strconv.ParseInt(parts[2], 10, 64)
	if err != nil || secs <= 0 {
		return WriteProof{}, errBadProof
	}
	sig, err := base64.RawURLEncoding.DecodeString(parts[3])
	if err != nil || len(sig) != ed25519.SignatureSize {
		return WriteProof{}, errBadProof
	}
	return WriteProof{Signer: parts[1], SignedAt: time.Unix(secs, 0).UTC(), Signature: sig}, nil
}

// WriteDigest is the 32 bytes a proof signs for one write: SHA-256 of writeDigestLabel, a zero byte, the op byte, the
// uid (2-byte big-endian length first), the device id the write is for (1-byte length first), the proof's time in unix
// seconds (8 bytes big-endian) and, for an upload only, the package count (4 bytes), each package as sent (4-byte length
// first) and the last-resort package as sent (4-byte length first; 0 when absent). It mirrors the app's
// deviceWriteDigest (app/lib/features/keys/domain/device_write_proof.dart); both pin the same vector.
func WriteDigest(op WriteOp, uid, deviceID string, signedAt time.Time, packages [][]byte, lastResort []byte) [32]byte {
	b := make([]byte, 0, len(writeDigestLabel)+2+2+len(uid)+1+len(deviceID)+8+64)
	b = append(b, writeDigestLabel...)
	b = append(b, 0, byte(op))
	b = binary.BigEndian.AppendUint16(b, uint16(min(len(uid), 0xffff))) // #nosec G115 -- capped by min
	b = append(b, uid...)
	b = append(b, byte(min(len(deviceID), 0xff))) // #nosec G115 -- ValidDeviceID caps ids at 64 bytes
	b = append(b, deviceID...)
	b = binary.BigEndian.AppendUint64(b, uint64(signedAt.Unix())) // #nosec G115 -- ParseWriteProof refuses <= 0
	if op == WriteUpload {
		b = binary.BigEndian.AppendUint32(b, uint32(len(packages))) // #nosec G115 -- at most MaxUploadBatch
		for _, p := range packages {
			b = binary.BigEndian.AppendUint32(b, uint32(len(p))) // #nosec G115 -- at most MaxKeyPackageBytes
			b = append(b, p...)
		}
		b = binary.BigEndian.AppendUint32(b, uint32(len(lastResort))) // #nosec G115 -- at most MaxKeyPackageBytes
		b = append(b, lastResort...)
	}
	return sha256.Sum256(b)
}

// WriteProofMessage is the bytes the signer's key signs: an approval by signer of WriteProofTag "with key" digest.
func WriteProofMessage(signer string, digest [32]byte) []byte {
	return DeviceApprovalMessage(signer, WriteProofTag, digest[:])
}

type deviceProofKey struct{}

// withDeviceProof stores the raw DeviceProofHeader value (the handler's) for the service.
func withDeviceProof(ctx context.Context, raw string) context.Context {
	return context.WithValue(ctx, deviceProofKey{}, raw)
}

func deviceProofFrom(ctx context.Context) string {
	v, _ := ctx.Value(deviceProofKey{}).(string)
	return v
}

// checkWriteProof is the K-2 gate of Upload and of a SIGN_OUT removal, run after the request's own validation. With the
// flag off it only notes whether a proof came. With it on, the proof must parse, be within WriteProofMaxSkew of now and
// verify under the signer's registered key over this very write. The signer is the device itself for an upload; for a
// sign-out, the device itself or another of the caller's devices that is active and not held (an earlier sign-out sent
// again from the user's next device). A target device the caller's list does not show (never registered, removed, or
// carrying a removal mark) needs no proof: the repository answers an upload for it with NOT_FOUND or DEVICE_REMOVED,
// and a sign-out of it deletes nothing live. One List read (at most MaxDevicesPerUser documents) when the flag is on.
func (s *service) checkWriteProof(ctx context.Context, op WriteOp, uid, deviceID string, packages [][]byte, lastResort []byte) error {
	raw := deviceProofFrom(ctx)
	presence := proofAbsent
	if raw != "" {
		presence = proofPresent
	}
	logger.SetRequestField(ctx, fieldDeviceProof, presence)
	if s.flags == nil || !s.flags.Enabled(uid, SignedWritesFlag) {
		return nil
	}
	devices, err := s.repo.List(ctx, uid)
	if err != nil {
		name := "upload"
		if op == WriteSignOut {
			name = "remove"
		}
		return s.mapErr(ctx, name, uid, err)
	}
	byID := make(map[string]Device, len(devices))
	for _, d := range devices {
		byID[d.ID] = d
	}
	if _, listed := byID[deviceID]; !listed {
		return nil
	}
	refuse := func(cause string) error {
		logger.SetRequestField(ctx, fieldDeviceProof, cause)
		return invalid(ctx, fieldDeviceProof, "a proof from one of your devices is required for this change")
	}
	if raw == "" {
		return refuse("missing")
	}
	p, err := ParseWriteProof(raw)
	if err != nil {
		return refuse("malformed")
	}
	now := s.now()
	if skew := now.Sub(p.SignedAt); skew > WriteProofMaxSkew || skew < -WriteProofMaxSkew {
		return refuse("stale")
	}
	signer, ok := byID[p.Signer]
	switch {
	case !ok:
		return refuse("unknown_signer")
	case op == WriteUpload && p.Signer != deviceID:
		return refuse("other_signer")
	case p.Signer != deviceID && !signer.Usable(now):
		return refuse("unusable_signer")
	}
	if len(signer.SignatureKey) != ed25519.PublicKeySize {
		return refuse("unknown_signer")
	}
	digest := WriteDigest(op, uid, deviceID, p.SignedAt, packages, lastResort)
	if !ed25519.Verify(signer.SignatureKey, WriteProofMessage(p.Signer, digest), p.Signature) {
		return refuse("bad_signature")
	}
	logger.SetRequestField(ctx, fieldDeviceProof, "verified")
	return nil
}
