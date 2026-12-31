package posts

import (
	"fmt"
	"slices"
	"strings"
	"testing"
)

// One post may hold a 15,000 character link. Its keys are stored on the post and looked up in Firestore, so a host that
// no DNS name can have gives none, and one that is merely deep gives a bounded number.
func TestLinkKeys_Bounded(t *testing.T) {
	for name, host := range map[string]string{
		"longer than a DNS name": strings.Repeat("a.", 7490) + "com",
		"a label over 63 bytes":  strings.Repeat("a", 64) + ".example",
		"an empty label":         "a..example",
	} {
		if keys := LinkKeys("https://" + host); len(keys) != 0 {
			t.Errorf("%s: %d keys, want none", name, len(keys))
		}
	}

	deep := strings.Repeat("a.", 120) + "evil.example"
	keys := LinkKeys("https://" + deep + "/login")
	for _, want := range []string{"host:" + deep, "host:evil.example", "host:a.evil.example", "url:" + deep + "/login"} {
		if !slices.Contains(keys, want) {
			t.Errorf("a deep host has no key %.40q", want)
		}
	}
	if len(keys) == 0 || keys[0] != "host:"+deep {
		t.Error("the link's own host is not its first key")
	}
	if len(keys) > maxHostKeys+2 {
		t.Errorf("a deep host has %d keys, want at most %d", len(keys), maxHostKeys+2)
	}
}

// Any verified account can send 15,000 characters: whether it may post them is only decided in the write.
func TestPostLinkKeys_StayFarBelowTheDocumentLimit(t *testing.T) {
	var post strings.Builder
	for i := 0; post.Len() < 15_000; i++ {
		fmt.Fprintf(&post, "https://%s%d.example ", strings.Repeat("a.", 115), i)
	}
	n := 0
	for _, k := range PostLinkKeys(post.String()) {
		n += len(k)
	}
	if n > 200_000 {
		t.Errorf("a full post of deep links has %d bytes of keys, want at most 200,000 (a document holds 1 MiB)", n)
	}
}
