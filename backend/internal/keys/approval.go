package keys

import (
	"context"
	"crypto/ed25519"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// ApprovalLabel is the domain label in front of every device approval (crypto/dzmls approval.rs APPROVAL_LABEL). It
// keeps these signatures apart from MLS's own, whose signed content starts with a length-prefixed "MLS 1.0 " label.
const ApprovalLabel = "dzeroth/device-approval/v1"

// ApprovalSignatureBytes is the size of an approval (Ed25519).
const ApprovalSignatureBytes = ed25519.SignatureSize

// DeviceApprovalMessage is the bytes an approval signs: ApprovalLabel, a zero byte, the approving and the approved
// device ids (each prefixed by its one-byte length) and the approved device's 32-byte public key. It mirrors
// dzmls::device_approval_message; both pin the same vector (approval_test.go, crypto/dzmls/tests/approval.rs). The ids
// are checked by the caller (ValidDeviceID: at most 64 bytes, so the length fits a byte).
func DeviceApprovalMessage(approverDeviceID, approvedDeviceID string, approvedKey []byte) []byte {
	out := make([]byte, 0, len(ApprovalLabel)+3+len(approverDeviceID)+len(approvedDeviceID)+len(approvedKey))
	out = append(out, ApprovalLabel...)
	out = append(out, 0)
	for _, id := range []string{approverDeviceID, approvedDeviceID} {
		out = append(out, byte(min(len(id), 255))) // #nosec G115 -- ValidDeviceID caps ids at 64 bytes
		out = append(out, id...)
	}
	return append(out, approvedKey...)
}

// Approve validates the ids and the signature size, then runs Repo.Approve with an Ed25519 check of the signature under
// the approver's registered key. The hold flag is the handler's gate (DeviceHoldFlag); a stored hold is released here
// whatever the flag says. Reads 2 documents, at most 1 write.
func (s *service) Approve(ctx context.Context, uid, deviceID, approverDeviceID string, signature []byte) (Device, error) {
	begin(ctx, "approve")
	if err := validDeviceID(ctx, deviceID); err != nil {
		return Device{}, err
	}
	if !ValidDeviceID(approverDeviceID) || approverDeviceID == deviceID {
		return Device{}, invalid(ctx, "approver_device_id", "approver_device_id must be another of your encryption devices")
	}
	if len(signature) != ApprovalSignatureBytes {
		return Device{}, invalid(ctx, "signature", "signature must be exactly 64 bytes")
	}
	sig := cloneBytes(signature)
	verify := func(approverKey, approvedKey []byte) bool {
		if len(approverKey) != ed25519.PublicKeySize || len(approvedKey) != SignatureKeyBytes {
			return false
		}
		return ed25519.Verify(approverKey, DeviceApprovalMessage(approverDeviceID, deviceID, approvedKey), sig)
	}
	now := s.now()
	d, err := s.repo.Approve(ctx, uid, deviceID, approverDeviceID, now, verify)
	if err != nil {
		return Device{}, s.mapErr(ctx, "approve", uid, err)
	}
	logger.SetRequestField(ctx, fieldOutcome, outcomeDone)
	return cloneDevice(d), nil
}

// holdEnds is the end of a device's hold as the wire carries it: zero when not held at now.
func holdEnds(d Device, now time.Time) time.Time {
	if d.Held(now) {
		return d.HeldUntil
	}
	return time.Time{}
}
