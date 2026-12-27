package mw

import (
	"net/http"
	"strings"
	"testing"
)

func TestClientRequestID(t *testing.T) {
	const id = "3f2504e0-4f89-41d3-9a0c-0305e82c3301"
	for in, want := range map[string]string{
		id:                                     id,
		strings.ToUpper(id):                    strings.ToUpper(id),
		"":                                     "",
		"someone@example.com":                  "",
		id + "0":                               "",
		strings.ReplaceAll(id, "-", "0"):       "",
		"3f2504e0-4f89-41d3-9a0c-0305e82c330g": "",
	} {
		h := http.Header{}
		h.Set("X-Request-Id", in)
		if got := clientRequestID(h); got != want {
			t.Errorf("clientRequestID(%q) = %q, want %q", in, got, want)
		}
	}
}
