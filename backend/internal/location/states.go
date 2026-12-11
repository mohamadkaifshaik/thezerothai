package location

import "sort"

// The Indian states and union territories a catalogue CITY may name in its "state" field: ISO 3166-2:IN codes (the
// 2020 merger of Dadra and Nagar Haveli and Daman and Diu is IN-DH) mapped to their display names. Every CITY carries
// exactly one; an AREA inherits its city's. Rankings uses this as its State tier, so a city is never guessed into a state.
var states = map[string]string{
	"IN-AN": "Andaman and Nicobar Islands",
	"IN-AP": "Andhra Pradesh",
	"IN-AR": "Arunachal Pradesh",
	"IN-AS": "Assam",
	"IN-BR": "Bihar",
	"IN-CH": "Chandigarh",
	"IN-CG": "Chhattisgarh",
	"IN-DH": "Dadra and Nagar Haveli and Daman and Diu",
	"IN-DL": "Delhi",
	"IN-GA": "Goa",
	"IN-GJ": "Gujarat",
	"IN-HR": "Haryana",
	"IN-HP": "Himachal Pradesh",
	"IN-JK": "Jammu and Kashmir",
	"IN-JH": "Jharkhand",
	"IN-KA": "Karnataka",
	"IN-KL": "Kerala",
	"IN-LA": "Ladakh",
	"IN-LD": "Lakshadweep",
	"IN-MP": "Madhya Pradesh",
	"IN-MH": "Maharashtra",
	"IN-MN": "Manipur",
	"IN-ML": "Meghalaya",
	"IN-MZ": "Mizoram",
	"IN-NL": "Nagaland",
	"IN-OD": "Odisha",
	"IN-PY": "Puducherry",
	"IN-PB": "Punjab",
	"IN-RJ": "Rajasthan",
	"IN-SK": "Sikkim",
	"IN-TN": "Tamil Nadu",
	"IN-TG": "Telangana",
	"IN-TR": "Tripura",
	"IN-UP": "Uttar Pradesh",
	"IN-UK": "Uttarakhand",
	"IN-WB": "West Bengal",
}

// StateName returns the display name of an ISO 3166-2:IN state code (upper case); ok is false for any other value.
func StateName(code string) (string, bool) {
	name, ok := states[code]
	return name, ok
}

// StateCodes returns every known state code, sorted.
func StateCodes() []string {
	out := make([]string, 0, len(states))
	for c := range states {
		out = append(out, c)
	}
	sort.Strings(out)
	return out
}
