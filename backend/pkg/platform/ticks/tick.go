// Package ticks holds the verification mark shown next to an account name. It imports nothing, so any module (and the
// response interceptor) can name a Tick without depending on identity, which computes them.
package ticks

// Tick is the mark an account shows next to its name.
type Tick uint8

const (
	// TickNone is no mark. It is the zero value, so a uid missing from a lookup's answer reads as none.
	TickNone Tick = iota
	// TickPerson is the teal Plus tick: an active paid subscriber (users/{uid}.plusUntil in the future). It says nothing
	// about who the person is.
	TickPerson
	// TickBrand is the gold tick: a team-verified brand (users/{uid}.verified). It wins over TickPerson.
	TickBrand
)
