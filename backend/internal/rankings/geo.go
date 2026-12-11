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

// GeoHierarchy holds the standardized 3-tier geographic codes for a user or board.
type GeoHierarchy struct {
	CountryCode  string
	CountryName  string
	StateCode    string
	StateName    string
	DistrictCode string
	DistrictName string
}

// indianStates maps canonical Indian state/UT names (as listed in areas.json city aliases) to ISO 3166-2:IN codes.
var indianStates = map[string]struct {
	code string
	name string
}{
	"andaman and nicobar islands": {code: "IN-AN", name: "Andaman and Nicobar Islands"},
	"andhra pradesh":              {code: "IN-AP", name: "Andhra Pradesh"},
	"arunachal pradesh":           {code: "IN-AR", name: "Arunachal Pradesh"},
	"assam":                       {code: "IN-AS", name: "Assam"},
	"bihar":                       {code: "IN-BR", name: "Bihar"},
	"chandigarh":                  {code: "IN-CH", name: "Chandigarh"},
	"chhattisgarh":                {code: "IN-CG", name: "Chhattisgarh"},
	"dadra and nagar haveli and daman and diu": {code: "IN-DH", name: "Dadra and Nagar Haveli and Daman and Diu"},
	"delhi":             {code: "IN-DL", name: "Delhi"},
	"goa":               {code: "IN-GA", name: "Goa"},
	"gujarat":           {code: "IN-GJ", name: "Gujarat"},
	"haryana":           {code: "IN-HR", name: "Haryana"},
	"himachal pradesh":  {code: "IN-HP", name: "Himachal Pradesh"},
	"jammu and kashmir": {code: "IN-JK", name: "Jammu and Kashmir"},
	"jharkhand":         {code: "IN-JH", name: "Jharkhand"},
	"karnataka":         {code: "IN-KA", name: "Karnataka"},
	"kerala":            {code: "IN-KL", name: "Kerala"},
	"ladakh":            {code: "IN-LA", name: "Ladakh"},
	"lakshadweep":       {code: "IN-LD", name: "Lakshadweep"},
	"madhya pradesh":    {code: "IN-MP", name: "Madhya Pradesh"},
	"maharashtra":       {code: "IN-MH", name: "Maharashtra"},
	"manipur":           {code: "IN-MN", name: "Manipur"},
	"meghalaya":         {code: "IN-ML", name: "Meghalaya"},
	"mizoram":           {code: "IN-MZ", name: "Mizoram"},
	"nagaland":          {code: "IN-NL", name: "Nagaland"},
	"odisha":            {code: "IN-OD", name: "Odisha"},
	"puducherry":        {code: "IN-PY", name: "Puducherry"},
	"punjab":            {code: "IN-PB", name: "Punjab"},
	"rajasthan":         {code: "IN-RJ", name: "Rajasthan"},
	"sikkim":            {code: "IN-SK", name: "Sikkim"},
	"tamil nadu":        {code: "IN-TN", name: "Tamil Nadu"},
	"telangana":         {code: "IN-TG", name: "Telangana"},
	"tripura":           {code: "IN-TR", name: "Tripura"},
	"uttar pradesh":     {code: "IN-UP", name: "Uttar Pradesh"},
	"uttarakhand":       {code: "IN-UK", name: "Uttarakhand"},
	"west bengal":       {code: "IN-WB", name: "West Bengal"},
}

// cityStateOverrides handles union territories or cities whose state name is identical to the city name
// (so areas.json omits a redundant state alias).
var cityStateOverrides = map[string]string{
	"in.chandigarh": "chandigarh",
	"in.del":        "delhi",
	"in.goa":        "goa",
	"in.puducherry": "puducherry",
}

var stateByCode = func() map[string]string {
	out := make(map[string]string, len(indianStates))
	for _, st := range indianStates {
		out[st.code] = st.name
	}
	return out
}()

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
	area, ok := g.catalog.Lookup(areaID)
	if !ok {
		return GeoHierarchy{}, ErrInvalidRegion
	}
	city := area
	if area.Kind != location.KindCity {
		c, ok := g.catalog.Lookup(area.CityID)
		if !ok {
			return GeoHierarchy{}, ErrInvalidRegion
		}
		city = c
	}

	stateCode, stateName := resolveCityState(city)
	return GeoHierarchy{
		CountryCode:  DefaultCountryCode,
		CountryName:  DefaultCountryName,
		StateCode:    stateCode,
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
	case ScopeCountry:
		if strings.EqualFold(geoCode, DefaultCountryCode) {
			return DefaultCountryName, true
		}
		return "", false
	case ScopeState:
		name, ok := stateByCode[strings.ToUpper(geoCode)]
		return name, ok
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
	case ScopeCountry:
		if strings.EqualFold(raw, DefaultCountryCode) {
			return DefaultCountryCode, true
		}
		return "", false
	case ScopeState:
		code := strings.ToUpper(raw)
		if _, ok := stateByCode[code]; ok {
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

func resolveCityState(city location.Area) (string, string) {
	if override, ok := cityStateOverrides[city.ID]; ok {
		if st, ok := indianStates[override]; ok {
			return st.code, st.name
		}
	}
	// Check city aliases for a known Indian state / UT name.
	for _, alias := range city.Aliases {
		if st, ok := indianStates[strings.ToLower(strings.TrimSpace(alias))]; ok {
			return st.code, st.name
		}
	}
	// Check city name itself (covers UTs like Chandigarh, Puducherry, Delhi).
	if st, ok := indianStates[strings.ToLower(strings.TrimSpace(city.Name))]; ok {
		return st.code, st.name
	}
	return "IN-UN", "India"
}
