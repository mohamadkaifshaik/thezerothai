package engagement

import (
	"slices"
	"strconv"
	"testing"
)

func TestUnseen(t *testing.T) {
	t.Parallel()
	full := make([]string, maxImpressionsPerDay-1)
	for i := range full {
		full[i] = "seen" + strconv.Itoa(i)
	}
	for name, c := range map[string]struct{ seen, ids, want []string }{
		"first call":         {nil, []string{"a", "b"}, []string{"a", "b"}},
		"already counted":    {[]string{"a", "b"}, []string{"b", "a"}, nil},
		"mixed, order kept":  {[]string{"b"}, []string{"c", "b", "a"}, []string{"c", "a"}},
		"repeated in a call": {nil, []string{"a", "a"}, []string{"a"}},
		"room for one":       {full, []string{"seen3", "a", "b"}, []string{"a"}},
		"no room":            {append(slices.Clone(full), "x"), []string{"a"}, nil},
	} {
		if got := unseen(c.seen, c.ids); !slices.Equal(got, c.want) {
			t.Errorf("%s: %v, want %v", name, got, c.want)
		}
	}
}
