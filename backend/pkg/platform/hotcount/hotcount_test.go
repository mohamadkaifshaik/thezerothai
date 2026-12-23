package hotcount

import "testing"

func TestHot(t *testing.T) {
	t.Parallel()
	var off *Counter
	for _, c := range []struct {
		name  string
		c     *Counter
		known int64
		want  bool
	}{
		{"nil counter", off, 1 << 40, false},
		{"threshold 0 is off", New(nil, Family{}, 0), 1 << 40, false},
		{"negative is off", New(nil, Family{}, -1), 5, false},
		{"below", New(nil, Family{}, 1000), 999, false},
		{"at", New(nil, Family{}, 1000), 1000, true},
		{"unknown count", New(nil, Family{}, 1), 0, false},
	} {
		if got := c.c.Hot(c.known); got != c.want {
			t.Errorf("%s: Hot(%d) = %v, want %v", c.name, c.known, got, c.want)
		}
	}
}
