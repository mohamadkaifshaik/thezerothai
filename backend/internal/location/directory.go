package location

import (
	"context"
	"fmt"
	"slices"
	"strings"
	"time"
	"unicode"

	"connectrpc.com/connect"
	"golang.org/x/text/unicode/norm"
	"google.golang.org/protobuf/proto"

	pb "github.com/dzeroth/dzeroth/backend/gen/dzeroth/location/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/cursor"
)

// Reference is derived from the validated parent links, never from a caller-supplied tuple.
func Reference(a Area, version int64) *pb.LocationRef {
	ref := &pb.LocationRef{CountryId: "IN", RegionId: a.State, CityId: a.CityID, DatasetVersion: version}
	if a.Kind == KindArea {
		ref.AreaId = a.ID
	}
	return ref
}

func normalized(s string) string {
	return strings.Join(strings.FieldsFunc(strings.ToLower(norm.NFKD.String(s)), func(r rune) bool { return !unicode.IsLetter(r) && !unicode.IsNumber(r) && !unicode.IsMark(r) }), " ")
}

type directory struct {
	entries       map[string]*pb.LocationEntry
	cities, terms map[string][]string
	text          map[string]string
	coverage      map[string]int
	regions       []string
}

func newDirectory(c *StaticCatalog) *directory {
	d := &directory{
		entries: map[string]*pb.LocationEntry{}, cities: map[string][]string{},
		terms: map[string][]string{}, text: map[string]string{}, coverage: map[string]int{}, regions: StateCodes(),
	}
	if c == nil {
		return d
	}
	add := func(id, name string, ref *pb.LocationRef) *pb.LocationEntry {
		e := &pb.LocationEntry{Ref: ref, Name: name, Slug: strings.ReplaceAll(normalized(name), " ", "-"), Iso3: "IND", Timezone: "Asia/Kolkata"}
		d.entries[id] = e
		return e
	}
	add("IN", "India", &pb.LocationRef{CountryId: "IN", DatasetVersion: c.Version()})
	for _, id := range d.regions {
		add(id, states[id], &pb.LocationRef{CountryId: "IN", RegionId: id, DatasetVersion: c.Version()})
	}
	for _, a := range c.areas {
		if a.Retired {
			continue
		}
		e := add(a.ID, a.Name, Reference(a, c.Version()))
		e.Aliases = slices.Clone(a.Aliases)
		e.CityName = a.CityName
		if a.Kind == KindCity {
			d.cities[a.State] = append(d.cities[a.State], a.ID)
		} else {
			// Match the picker's city priority using only curated coverage.
			d.coverage[a.CityID]++
		}
	}
	// Index short prefixes and individual trigrams. Use the shortest posting
	// list, then verify every term. Stable order is required across replicas.
	ids := make([]string, 0, len(d.entries))
	for id := range d.entries {
		ids = append(ids, id)
	}
	slices.SortFunc(ids, func(a, b string) int {
		if diff := d.coverage[b] - d.coverage[a]; diff != 0 {
			return diff
		}
		return strings.Compare(a, b)
	})
	for _, id := range ids {
		e := d.entries[id]
		d.text[id] = searchText(e)
		for _, word := range strings.Fields(d.text[id]) {
			r := []rune(word)
			for i := range r {
				for n := 1; n <= min(3, len(r)-i); n++ {
					if i > 0 && n < 3 {
						continue
					}
					k := string(r[i : i+n])
					list := d.terms[k]
					if len(list) == 0 || list[len(list)-1] != id {
						d.terms[k] = append(list, id)
					}
				}
			}
		}
	}
	return d
}

func searchText(e *pb.LocationEntry) string {
	return normalized(strings.Join([]string{e.Name, e.CityName, strings.Join(e.Aliases, " "), states[e.Ref.RegionId]}, " "))
}

func (d *directory) search(q, region string) []string {
	words := strings.Fields(q)
	var candidates []string
	for i, word := range words {
		r := []rune(word)
		ids := d.terms[string(r[:min(3, len(r))])]
		if i == 0 || len(ids) < len(candidates) {
			candidates = ids
		}
	}
	var buckets [3][]string
outer:
	for _, id := range candidates {
		e := d.entries[id]
		if region != "" && e.Ref.RegionId != region {
			continue
		}
		text := d.text[id]
		for _, word := range words {
			// A one- or two-rune token must be a prefix even when a
			// different token supplied the shortest posting list.
			if len([]rune(word)) < 3 {
				if !strings.HasPrefix(text, word) && !strings.Contains(text, " "+word) {
					continue outer
				}
				continue
			}
			if !strings.Contains(text, word) {
				continue outer
			}
		}
		score := 2
		if name := normalized(e.Name); name == q {
			score = 0
		} else if strings.HasPrefix(name, q) {
			score = 1
		}
		buckets[score] = append(buckets[score], id)
	}
	return slices.Concat(buckets[:]...)
}

type directoryQuery struct {
	rpc, id, region, query, token string
	limit                         int32
}
type directoryPage struct {
	entries []*pb.LocationEntry
	next    string
}

func (s *service) directoryPage(uid string, in directoryQuery) (directoryPage, error) {
	var out directoryPage
	d := s.directory
	if s.d.Catalog == nil {
		return out, connect.NewError(connect.CodeUnavailable, nil)
	}
	if len(in.query) > 128 || len(in.id) > 128 {
		return out, apierr.Validation("query", "location input too long")
	}
	if _, ok := StateName(in.region); !ok && (in.region != "" || in.rpc == "ListCities") {
		return out, apierr.Validation("region_id", "unknown region")
	}
	var ids []string
	switch in.rpc {
	case "ListCountries":
		ids = []string{"IN"}
	case "ListRegions":
		if in.id != "IN" {
			return out, apierr.Validation("country_id", "unknown country")
		}
		ids = d.regions
	case "ResolveLocation":
		id := in.id
		if a, ok := s.d.Catalog.Resolve(id); ok {
			id = a.ID
		}
		if d.entries[id] == nil {
			return out, apierr.Validation("id", "unknown location")
		}
		ids = []string{id}
	case "ListCities":
		ids = d.cities[in.region]
	case "SearchLocations":
		in.query = normalized(in.query)
		if in.query == "" {
			return out, apierr.Validation("query", "enter a location")
		}
		ids = d.search(in.query, in.region)
	default:
		return out, connect.NewError(connect.CodeUnimplemented, nil)
	}
	limit := int(in.limit)
	if limit <= 0 {
		limit = 50
	}
	limit = min(limit, 100)
	binding := fmt.Sprintf("directory/v1/%s/%s/%d/%s/%s", uid, in.rpc, s.d.Catalog.Version(), in.region, in.query)
	now := s.now()
	cur, err := cursor.DecodeAt(s.d.CursorKey, binding, in.token, now)
	if err != nil {
		return out, apierr.Validation("page_token", "invalid or expired token")
	}
	if !cursor.IsFirstPage(cur) {
		i := slices.Index(ids, cur.DocID)
		if i < 0 {
			return out, apierr.Validation("page_token", "restart the list")
		}
		ids = ids[i+1:]
	}
	if len(ids) > limit {
		ids = ids[:limit]
		out.next = cursor.EncodeAt(s.d.CursorKey, binding, cursor.Cursor{DocID: ids[limit-1], CreatedAt: time.Unix(0, 0).UTC()}, now)
	}
	for _, id := range ids {
		out.entries = append(out.entries, proto.CloneOf(d.entries[id]))
	}
	return out, nil
}

func (s *Server) readDirectory(ctx context.Context, q directoryQuery) (directoryPage, error) {
	_, cancel, uid, err := s.entry(ctx, q.rpc, gateNotOff)
	if err != nil {
		return directoryPage{}, err
	}
	defer cancel()
	return s.svc.directoryPage(uid, q)
}

func (s *Server) ListCountries(ctx context.Context, req *connect.Request[pb.ListCountriesRequest]) (*connect.Response[pb.ListCountriesResponse], error) {
	page, err := s.readDirectory(ctx, directoryQuery{rpc: "ListCountries"})
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&pb.ListCountriesResponse{Locations: page.entries}), nil
}

func (s *Server) ListRegions(ctx context.Context, req *connect.Request[pb.ListRegionsRequest]) (*connect.Response[pb.ListRegionsResponse], error) {
	m := req.Msg
	page, err := s.readDirectory(ctx, directoryQuery{rpc: "ListRegions", id: m.CountryId})
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&pb.ListRegionsResponse{Locations: page.entries}), nil
}

func (s *Server) ListCities(ctx context.Context, req *connect.Request[pb.ListCitiesRequest]) (*connect.Response[pb.ListCitiesResponse], error) {
	m := req.Msg
	page, err := s.readDirectory(ctx, directoryQuery{rpc: "ListCities", region: m.RegionId, limit: m.Limit, token: m.PageToken})
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&pb.ListCitiesResponse{Locations: page.entries, NextPageToken: page.next}), nil
}

func (s *Server) ResolveLocation(ctx context.Context, req *connect.Request[pb.ResolveLocationRequest]) (*connect.Response[pb.ResolveLocationResponse], error) {
	m := req.Msg
	page, err := s.readDirectory(ctx, directoryQuery{rpc: "ResolveLocation", id: m.Id})
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&pb.ResolveLocationResponse{Location: page.entries[0]}), nil
}

func (s *Server) SearchLocations(ctx context.Context, req *connect.Request[pb.SearchLocationsRequest]) (*connect.Response[pb.SearchLocationsResponse], error) {
	m := req.Msg
	page, err := s.readDirectory(ctx, directoryQuery{rpc: "SearchLocations", query: m.Query, region: m.RegionId, limit: m.Limit, token: m.PageToken})
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&pb.SearchLocationsResponse{Locations: page.entries, NextPageToken: page.next}), nil
}
