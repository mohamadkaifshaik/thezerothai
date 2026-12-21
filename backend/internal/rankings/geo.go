package rankings

import (
	"fmt"
	"strings"

	"github.com/dzeroth/dzeroth/backend/internal/location"
)

const (
	// DefaultCountryCode is the ISO 3166-1 alpha-2 code for India (matching location's India catalogue).
	DefaultCountryCode = "IN"
	// DefaultCountryName is the display label for the Country tier.
	DefaultCountryName = "India"
)

// GeoHierarchy holds the standardized 3-tier geographic codes for a user or board. The lowest tier is a catalogue CITY:
// the wire and storage name it "district" (RANKING_SCOPE_DISTRICT, districtCode) for compatibility; the app labels it City.
type GeoHierarchy struct {
	CountryCode  string
	CountryName  string
	StateCode    string
	StateName    string
	DistrictCode string
	DistrictName string
}

// GeoResolver maps Dzeroth's location.Catalog entries onto the 3-tier Country / State / District hierarchy.
type GeoResolver struct {
	catalog location.Catalog
}

// NewGeoResolver returns a resolver backed by the embedded location catalogue.
func NewGeoResolver(cat location.Catalog) *GeoResolver {
	return &GeoResolver{catalog: cat}
}

// ResolveArea maps any catalogue area_id or city_id (e.g. "in.hyd" or "in.blr.indiranagar")
// to its standardized Country, State, and District codes.
func (g *GeoResolver) ResolveArea(areaID string) (GeoHierarchy, error) {
	if g == nil || g.catalog == nil {
		return GeoHierarchy{}, fmt.Errorf("rankings: location catalog unavailable")
	}
	// Resolve follows a retired id to its successor (for example in.ncr.gurugram -> in.gurugram), so a profile stored
	// before a catalogue change re-buckets deterministically.
	area, ok := g.catalog.Resolve(areaID)
	if !ok {
		return GeoHierarchy{}, ErrInvalidRegion
	}
	city := area
	if area.Kind != location.KindCity {
		c, ok := g.catalog.Resolve(area.CityID)
		if !ok {
			return GeoHierarchy{}, ErrInvalidRegion
		}
		city = c
	}
	stateName, ok := location.StateName(city.State)
	if !ok {
		return GeoHierarchy{}, ErrInvalidRegion
	}
	return GeoHierarchy{
		CountryCode:  DefaultCountryCode,
		CountryName:  DefaultCountryName,
		StateCode:    city.State,
		StateName:    stateName,
		DistrictCode: city.ID,
		DistrictName: city.Name,
	}, nil
}

// Pickable reports whether areaID is a valid, non-retired catalogue entry.
func (g *GeoResolver) Pickable(areaID string) bool {
	return g != nil && g.catalog != nil && g.catalog.Pickable(areaID)
}

// LabelFor returns the human-readable region name for a (scope, geoCode) pair.
func (g *GeoResolver) LabelFor(scope Scope, geoCode string) (string, bool) {
	switch scope {
	case ScopeGlobal:
		return "Global", strings.EqualFold(geoCode, "GLOBAL")
	case ScopeCountry:
		if strings.EqualFold(geoCode, DefaultCountryCode) {
			return DefaultCountryName, true
		}
		return "", false
	case ScopeState:
		return location.StateName(strings.ToUpper(geoCode))
	case ScopeDistrict:
		if g == nil || g.catalog == nil {
			return "", false
		}
		a, ok := g.catalog.Lookup(geoCode)
		if !ok {
			return "", false
		}
		if a.Kind == location.KindCity {
			return a.Name, true
		}
		return a.CityName, a.CityName != ""
	default:
		return "", false
	}
}

// CanonicalGeo validates a client-supplied geo code for scope and returns its canonical form:
// "IN" for the country, an upper-case ISO 3166-2:IN code for a state, and a catalogue CITY id for a city
// (an AREA id is folded into its city). ok is false for anything else, including retired catalogue entries.
func (g *GeoResolver) CanonicalGeo(scope Scope, raw string) (string, bool) {
	raw = strings.TrimSpace(raw)
	if raw == "" {
		return "", false
	}
	switch scope {
	case ScopeGlobal:
		return "GLOBAL", strings.EqualFold(raw, "GLOBAL")
	case ScopeCountry:
		if strings.EqualFold(raw, DefaultCountryCode) {
			return DefaultCountryCode, true
		}
		return "", false
	case ScopeState:
		code := strings.ToUpper(raw)
		if _, ok := location.StateName(code); ok {
			return code, true
		}
		return "", false
	case ScopeDistrict:
		if g == nil || g.catalog == nil {
			return "", false
		}
		id := strings.ToLower(raw)
		if !g.catalog.Pickable(id) {
			return "", false
		}
		a, ok := g.catalog.Lookup(id)
		if !ok {
			return "", false
		}
		if a.Kind == location.KindCity {
			return a.ID, true
		}
		if a.CityID == "" || !g.catalog.Pickable(a.CityID) {
			return "", false
		}
		return a.CityID, true
	default:
		return "", false
	}
}
