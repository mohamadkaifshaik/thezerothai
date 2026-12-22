package messaging

// mls_header.go reads the cleartext header of an MLS commit (RFC 9420 section 6, MLSMessage holding a PrivateMessage). The
// server never sees what is encrypted: the header is all it can check, and it is enough to refuse bytes that no member of
// the group could apply (audit R1).

import (
	"encoding/binary"
	"errors"
)

// RFC 9420 constants: ProtocolVersion mls10, WireFormat mls_private_message, ContentType application/proposal/commit.
const (
	mlsVersion10        = 1
	mlsWirePrivate      = 2
	mlsContentCommit    = 3
	maxMLSGroupIDLen    = 255
	mlsHeaderFixedBytes = 4 // version and wire format
)

// Why a commit was refused from its header (the reason of the group_commit_refused log line).
var (
	errCommitNotMLS      = errors.New("not_mls")
	errCommitWireFormat  = errors.New("wire_format")
	errCommitContentType = errors.New("content_type")
	errCommitEpoch       = errors.New("epoch_mismatch")
	errCommitGroupID     = errors.New("group_id_mismatch")
)

// mlsHeader is the readable part of a PrivateMessage.
type mlsHeader struct {
	GroupID     []byte
	Epoch       uint64
	ContentType byte
}

// parsePrivateMessage reads the header of an MLSMessage holding a PrivateMessage and checks that the rest is framed as
// one: group_id<V>, epoch, content_type, authenticated_data<V>, encrypted_sender_data<V>, ciphertext<V>, and nothing after.
func parsePrivateMessage(b []byte) (mlsHeader, error) {
	if len(b) < mlsHeaderFixedBytes || binary.BigEndian.Uint16(b) != mlsVersion10 {
		return mlsHeader{}, errCommitNotMLS
	}
	if binary.BigEndian.Uint16(b[2:]) != mlsWirePrivate {
		return mlsHeader{}, errCommitWireFormat
	}
	gid, rest, ok := mlsVector(b[mlsHeaderFixedBytes:])
	if !ok || len(gid) == 0 || len(gid) > maxMLSGroupIDLen || len(rest) < 9 {
		return mlsHeader{}, errCommitNotMLS
	}
	h := mlsHeader{GroupID: gid, Epoch: binary.BigEndian.Uint64(rest), ContentType: rest[8]}
	rest = rest[9:]
	if _, rest, ok = mlsVector(rest); !ok { // authenticated_data
		return mlsHeader{}, errCommitNotMLS
	}
	senderData, rest, ok := mlsVector(rest)
	if !ok || len(senderData) == 0 {
		return mlsHeader{}, errCommitNotMLS
	}
	ciphertext, rest, ok := mlsVector(rest)
	if !ok || len(ciphertext) == 0 || len(rest) != 0 {
		return mlsHeader{}, errCommitNotMLS
	}
	return h, nil
}

// mlsVector reads a variable-size vector (RFC 9420 section 2.1.2: a 1, 2 or 4 byte length in its shortest form).
func mlsVector(b []byte) (v, rest []byte, ok bool) {
	if len(b) == 0 {
		return nil, nil, false
	}
	size := 1 << (b[0] >> 6)
	if size > 4 || len(b) < size {
		return nil, nil, false
	}
	n := int(b[0] & 0x3f)
	for _, c := range b[1:size] {
		n = n<<8 | int(c)
	}
	if (size == 2 && n < 1<<6) || (size == 4 && n < 1<<14) {
		return nil, nil, false
	}
	b = b[size:]
	if len(b) < n {
		return nil, nil, false
	}
	return b[:n], b[n:], true
}

// checkCommitHeader reads the header of a commit that says it is built on epoch.
func checkCommitHeader(commit []byte, epoch uint64) (mlsHeader, error) {
	h, err := parsePrivateMessage(commit)
	switch {
	case err != nil:
		return mlsHeader{}, err
	case h.ContentType != mlsContentCommit:
		return mlsHeader{}, errCommitContentType
	case h.Epoch != epoch:
		return mlsHeader{}, errCommitEpoch
	}
	return h, nil
}
