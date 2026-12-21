package location

import "testing"

func TestDirectory(t *testing.T) {
	c, err := DefaultCatalog()
	if err != nil {
		t.Fatal(err)
	}
	s := New(Deps{Catalog: c, CursorKey: []byte("0123456789abcdef0123456789abcdef")})
	q := directoryQuery{rpc: "SearchLocations", query: " PuNe ", limit: 1}
	p, err := s.directoryPage("one", q)
	if err != nil || len(p.entries) != 1 || p.entries[0].Ref.CityId != "in.pune" || p.entries[0].Ref.RegionId != "IN-MH" {
		t.Fatalf("search %v %v", p, err)
	}
	for _, query := range []string{"pune u", "u pune"} {
		p, err := s.directoryPage("one", directoryQuery{rpc: "SearchLocations", query: query})
		if err != nil {
			t.Fatal(err)
		}
		for _, entry := range p.entries {
			if entry.Ref.CityId == "in.pune" && entry.Ref.AreaId == "" {
				t.Fatalf("matched an interior short token: %q", query)
			}
		}
	}
	q = directoryQuery{rpc: "ListCities", region: "IN-MH", limit: 1}
	p, err = s.directoryPage("one", q)
	if err != nil || p.next == "" {
		t.Fatalf("missing cursor %v", err)
	}
	q.token = p.next
	if _, err = s.directoryPage("two", q); err == nil {
		t.Fatal("cross-user cursor")
	}
	next, err := s.directoryPage("one", q)
	if err != nil || next.entries[0].Ref.CityId == p.entries[0].Ref.CityId {
		t.Fatal("invalid second page")
	}
	q.region = "IN-KA"
	if _, err = s.directoryPage("one", q); err == nil {
		t.Fatal("cross-region cursor")
	}
	for _, a := range c.areas {
		p, err = s.directoryPage("one", directoryQuery{rpc: "ResolveLocation", id: a.ID})
		live, ok := c.Resolve(a.ID)
		if !ok || err != nil || p.entries[0].Ref.CityId != live.CityID {
			t.Fatalf("resolve %q: %v", a.ID, err)
		}
	}
}
