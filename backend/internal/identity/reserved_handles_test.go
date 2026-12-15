package identity

import "testing"

// Audit P3-3: reserved words were matched exactly, so a look-alike such as "dzer0th" could be claimed.
func TestHandleFormatIssue_ReservedLookalikes(t *testing.T) {
	t.Parallel()
	reserved := []string{
		"admin", "Support", // exact, any case
		"adm1n", "r00t", "supp0rt", "he1p", "ab0ut", "a_p_i", "adrnin", // look-alikes of a reserved word
		"dzer0th", "DZ3R0TH", "dz_eroth", "d2eroth", // look-alikes of the brand
		"admin_team", "adm1nbob", "moderator_x", "official_news", "0fficial1", "dzeroth_hq", // staff or brand prefix
		"real_dzeroth", "the_dzer0th_x", // brand anywhere
	}
	for _, h := range reserved {
		if got := handleFormatIssue(h); got != "reserved" {
			t.Errorf("handleFormatIssue(%q) = %q, want reserved", h, got)
		}
	}
	allowed := []string{"alice", "riya_2", "badminton", "rooted", "helpful_bob", "supporter", "about_me", "api_fan", "root_beer", "my_admin"}
	for _, h := range allowed {
		if got := handleFormatIssue(h); got != "" {
			t.Errorf("handleFormatIssue(%q) = %q, want it allowed", h, got)
		}
	}
}
