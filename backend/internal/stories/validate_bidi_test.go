package stories

import "testing"

// A direction override makes a note read differently from what it says (and from what a reviewer sees in a log), so notes
// and titles refuse the characters that posts refuse.
func TestValidate_RefusesDirectionOverrides(t *testing.T) {
	for _, r := range []rune{0x202A, 0x202E, 0x2066, 0x2069} {
		if _, err := validateSummary("This clip is from 2019" + string(r) + ", not today."); err == nil {
			t.Errorf("a summary with %U was accepted", r)
		}
		if _, err := validateTitle("Old clip" + string(r)); err == nil {
			t.Errorf("a title with %U was accepted", r)
		}
	}
	if _, err := validateSummary("यह वीडियो 2019 का है, आज का नहीं"); err != nil {
		t.Errorf("an ordinary summary was refused: %v", err)
	}
}
