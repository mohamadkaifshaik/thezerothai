// Package buildinfo says which commit a binary was built from, so a log line or a crash can be matched to a release.
package buildinfo

import (
	"os"
	"runtime/debug"
)

// Attrs are the slog attributes of the "starting" line: the commit (which go build records in the binary when it runs in the
// repository) and the Cloud Run revision. The commit is "unknown" when the binary has none.
func Attrs() []any {
	info, _ := debug.ReadBuildInfo()
	commit, dirty := commitOf(info)
	return []any{"commit", commit, "dirty", dirty, "revision", os.Getenv("K_REVISION")}
}

func commitOf(info *debug.BuildInfo) (commit string, dirty bool) {
	commit = "unknown"
	if info == nil {
		return commit, false
	}
	for _, s := range info.Settings {
		switch s.Key {
		case "vcs.revision":
			commit = s.Value
		case "vcs.modified":
			dirty = s.Value == "true"
		}
	}
	return commit, dirty
}
