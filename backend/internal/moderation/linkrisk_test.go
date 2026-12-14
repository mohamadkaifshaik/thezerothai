package moderation

import (
	"reflect"
	"strings"
	"testing"
)

func TestLinkFlags(t *testing.T) {
	cases := []struct {
		name string
		text []string
		want []LinkFlag
	}{
		{"no links", []string{"hello world, see you at 5. e.g. tomorrow"}, nil},
		{"ordinary links", []string{"read https://dzeroth.app/p/1 and https://www.paypal.com/help and www.google.com/maps"}, nil},
		{"shortener", []string{"look bit.ly/3abcd"}, []LinkFlag{LinkShortener}},
		{"shortener with scheme", []string{"look https://bit.ly/3abcd"}, []LinkFlag{LinkShortener}},
		{"ip host", []string{"go to http://192.168.10.4/login now"}, []LinkFlag{LinkIPHost}},
		{"ipv6 host", []string{"go to http://[2001:db8::1]/x"}, []LinkFlag{LinkIPHost}},
		{"punycode", []string{"https://xn--pple-43d.com/"}, []LinkFlag{LinkPunycode}},
		{"non-ascii host", []string{"https://аpple.com/"}, []LinkFlag{LinkPunycode}},
		{"userinfo", []string{"https://paypal.com@evil.example/login"}, []LinkFlag{LinkUserinfo}},
		{"lookalike", []string{"https://paypal-secure-login.com/verify"}, []LinkFlag{LinkLookalike}},
		{"brand subdomain is fine", []string{"https://help.netflix.com/x"}, nil},
		{"risky tld", []string{"free stuff at https://prizes.top/"}, []LinkFlag{LinkRiskyTLD}},
		{"credential bait", []string{"Your account will be suspended, verify your account at https://example.com/x"}, []LinkFlag{LinkCredentialBait}},
		{"bait without a link is no flag", []string{"please verify your account in settings"}, nil},
		{"many links", []string{"https://a.example/1 https://b.example/2 https://c.example/3 https://d.example/4 https://e.example/5"}, []LinkFlag{LinkMany}},
		{"same link twice is one", []string{"https://a.example/1 https://a.example/1 https://a.example/1 https://a.example/1 https://a.example/1"}, nil},
		{"across fields", []string{"bio", "https://bit.ly/x", "", "https://10.0.0.1/"}, []LinkFlag{LinkIPHost, LinkShortener}},
		{"trailing punctuation", []string{"see https://bit.ly/x."}, []LinkFlag{LinkShortener}},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			if got := LinkFlags(c.text...); !reflect.DeepEqual(got, c.want) {
				t.Fatalf("LinkFlags(%q) = %v, want %v", c.text, got, c.want)
			}
		})
	}
}

func TestLinkFlags_BoundedWork(t *testing.T) {
	var b strings.Builder
	for i := 0; i < 10_000; i++ {
		b.WriteString("https://bit.ly/x")
		b.WriteString(strings.Repeat("a", i%7))
		b.WriteByte(' ')
	}
	got := LinkFlags(b.String())
	if !reflect.DeepEqual(got, []LinkFlag{LinkMany, LinkShortener}) {
		t.Fatalf("got %v", got)
	}
}

func TestLinkRisk(t *testing.T) {
	if LinkRisk(nil) != 0 || LinkRisk([]LinkFlag{LinkShortener}) >= linkRiskHigh {
		t.Fatal("a shortener alone must not be high risk")
	}
	if LinkRisk([]LinkFlag{LinkShortener, LinkCredentialBait}) < linkRiskHigh || LinkRisk([]LinkFlag{LinkUserinfo}) < linkRiskHigh {
		t.Fatal("bait behind a shortener, or userinfo, is high risk")
	}
}

func TestEvidenceTexts_CoversEveryFreeTextField(t *testing.T) {
	e := &Evidence{Text: "t", Bio: "b", Website: "w", ListDescription: "ld", CommunityDescription: "cd", BeaconDetails: "bd",
		BeaconVenue: "bv", ArticleTitle: "at", ArticleBody: "ab", DisplayName: "dn", ListName: "ln", CommunityName: "cn",
		BeaconTitle: "bt", CommunityRules: []CommunityRule{{Title: "rt", Text: "rx"}}}
	got := strings.Join(evidenceTexts(e), ",")
	for _, w := range []string{"t", "b", "w", "ld", "cd", "bd", "bv", "at", "ab", "dn", "ln", "cn", "bt", "rt", "rx"} {
		if !strings.Contains(","+got+",", ","+w+",") {
			t.Fatalf("evidenceTexts misses %q: %s", w, got)
		}
	}
	if evidenceTexts(nil) != nil {
		t.Fatal("nil evidence")
	}
}
