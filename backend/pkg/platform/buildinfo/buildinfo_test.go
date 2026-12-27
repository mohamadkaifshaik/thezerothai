package buildinfo

import (
	"runtime/debug"
	"testing"
)

func TestCommitOf(t *testing.T) {
	info := &debug.BuildInfo{Settings: []debug.BuildSetting{{Key: "vcs.revision", Value: "abc123"}, {Key: "vcs.modified", Value: "true"}}}
	if c, dirty := commitOf(info); c != "abc123" || !dirty {
		t.Errorf("commitOf = %q, %v", c, dirty)
	}
	for _, info := range []*debug.BuildInfo{nil, {}} {
		if c, dirty := commitOf(info); c != "unknown" || dirty {
			t.Errorf("without VCS data: %q, %v", c, dirty)
		}
	}
	if len(Attrs())%2 != 0 {
		t.Error("Attrs must be key and value pairs")
	}
}
