package messaging

import (
	"encoding/hex"
	"encoding/json"
	"errors"
	"os"
	"testing"
)

// The real engine's commits (testdata/mls: v1 in the classical cipher suite, v2 in the hybrid one, which every binding is
// tested against) pass the header check at their epoch, and its application messages, welcomes and junk do not. The
// header is the same in both: it does not name the suite.
func TestCheckCommitHeader_RealVectors(t *testing.T) {
	for _, name := range []string{"vectors-v1.json", "vectors-v2.json"} {
		t.Run(name, func(t *testing.T) { checkRealVectors(t, name) })
	}
}

func checkRealVectors(t *testing.T, name string) {
	raw, err := os.ReadFile("../../../testdata/mls/" + name)
	if err != nil {
		t.Fatal(err)
	}
	var v struct {
		Steps []struct {
			Op  string `json:"op"`
			In  json.RawMessage
			Out json.RawMessage
		} `json:"steps"`
	}
	if err := json.Unmarshal(raw, &v); err != nil {
		t.Fatal(err)
	}
	unhex := func(s string) []byte {
		b, err := hex.DecodeString(s)
		if err != nil {
			t.Fatal(err)
		}
		return b
	}
	commits, messages, welcomes := 0, 0, 0
	for i, s := range v.Steps {
		var out struct {
			Commit, Welcome, Wire string
			Epoch                 uint64
		}
		switch s.Op {
		case "commit_change", "encrypt":
			if err := json.Unmarshal(s.Out, &out); err != nil {
				t.Fatal(err)
			}
		default:
			continue
		}
		if out.Commit != "" {
			commits++
			h, err := checkCommitHeader(unhex(out.Commit), out.Epoch)
			if err != nil || hex.EncodeToString(h.GroupID) != "abababababababababababababababababababababababababababababababab" {
				t.Errorf("step %d: commit header = %x, %v; want the vectors' group", i, h.GroupID, err)
			}
			if _, err := checkCommitHeader(unhex(out.Commit), out.Epoch+1); !errors.Is(err, errCommitEpoch) {
				t.Errorf("step %d: at another epoch = %v, want epoch_mismatch", i, err)
			}
		}
		if out.Wire != "" {
			messages++
			if _, err := checkCommitHeader(unhex(out.Wire), out.Epoch); !errors.Is(err, errCommitContentType) {
				t.Errorf("step %d: an application message as a commit = %v, want content_type", i, err)
			}
		}
		if out.Welcome != "" {
			welcomes++
			if _, err := checkCommitHeader(unhex(out.Welcome), out.Epoch); !errors.Is(err, errCommitWireFormat) {
				t.Errorf("step %d: a welcome as a commit = %v, want wire_format", i, err)
			}
		}
	}
	if commits < 3 || messages < 3 || welcomes < 2 {
		t.Fatalf("vectors gave %d commits, %d messages, %d welcomes: the test checked too little", commits, messages, welcomes)
	}
}

func TestCheckCommitHeader_Refusals(t *testing.T) {
	good := mlsWire("group", 4, mlsContentCommit, "body")
	if h, err := checkCommitHeader(good, 4); err != nil || string(h.GroupID) != "group" {
		t.Fatalf("good commit = %+v, %v", h, err)
	}
	with := func(i int, b byte) []byte {
		out := append([]byte(nil), good...)
		out[i] = b
		return out
	}
	for _, tc := range []struct {
		name string
		b    []byte
		want error
	}{
		{"empty", nil, errCommitNotMLS},
		{"junk", []byte("not an MLS message at all"), errCommitNotMLS},
		{"another protocol version", with(1, 2), errCommitNotMLS},
		{"a public message", with(3, 1), errCommitWireFormat},
		{"no group id", mlsWire("", 4, mlsContentCommit, "body"), errCommitNotMLS},
		{"a group id past the end", with(4, 0x3f), errCommitNotMLS},
		{"a length not in its shortest form", append([]byte{0, 1, 0, 2, 0x40}, good[4:]...), errCommitNotMLS},
		{"a reserved length prefix", with(4, 0xc5), errCommitNotMLS},
		{"a proposal", mlsWire("group", 4, 2, "body"), errCommitContentType},
		{"an application message", mlsWire("group", 4, 1, "body"), errCommitContentType},
		{"the epoch before", mlsWire("group", 3, mlsContentCommit, "body"), errCommitEpoch},
		{"no ciphertext", mlsWire("group", 4, mlsContentCommit, ""), errCommitNotMLS},
		{"bytes after the end", append(append([]byte(nil), good...), 0), errCommitNotMLS},
	} {
		if _, err := checkCommitHeader(tc.b, 4); !errors.Is(err, tc.want) {
			t.Errorf("%s = %v, want %v", tc.name, err, tc.want)
		}
	}
	for n := range good {
		if _, err := checkCommitHeader(good[:n], 4); err == nil {
			t.Errorf("a commit cut to %d of %d bytes passed", n, len(good))
		}
	}
}

func FuzzParsePrivateMessage(f *testing.F) {
	f.Add(mlsWire("group", 4, mlsContentCommit, "body"))
	f.Add([]byte{0, 1, 0, 2, 0xbf, 0xff, 0xff, 0xff})
	f.Fuzz(func(t *testing.T, b []byte) {
		if h, err := parsePrivateMessage(b); err == nil && len(h.GroupID) == 0 {
			t.Error("a header without a group id passed")
		}
	})
}
