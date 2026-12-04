package ticks

import (
	"sync"

	"google.golang.org/protobuf/reflect/protoreflect"
)

// The messages that carry a tick, matched by full name so any nesting of them is found, and the fields read and set
// on them, matched by name.
const (
	authorSnapshotName protoreflect.FullName = "dzeroth.common.v1.AuthorSnapshot"
	profileName        protoreflect.FullName = "dzeroth.identity.v1.Profile"

	userIDField               protoreflect.Name = "user_id"
	brandField                protoreflect.Name = "verified"
	subscriptionVerifiedField protoreflect.Name = "subscription_verified"
)

func isTarget(name protoreflect.FullName) bool {
	return name == authorSnapshotName || name == profileName
}

// walker finds the tick-carrying messages in a response. Safe for concurrent use; its only state is the reachability
// cache.
type walker struct {
	// reach maps a message full name to whether that type can hold a target at any depth (itself included).
	reach sync.Map // protoreflect.FullName -> bool
}

// reachable reports whether a message of type md can hold a target at any depth, md itself included. The answer is
// computed once per type and cached.
func (w *walker) reachable(md protoreflect.MessageDescriptor) bool {
	name := md.FullName()
	if v, ok := w.reach.Load(name); ok {
		return v.(bool)
	}
	r := w.search(md, map[protoreflect.FullName]struct{}{})
	w.reach.Store(name, r)
	return r
}

// search is a depth-first search of the type graph from md. seen guards recursion (self-referential types): a type
// already visited in this search is answered false, which is exact for the root because a visited type that reaches a
// target would already have ended the search with true. Only the root's answer is cached (by reachable), since an
// inner false can depend on a cycle cut short.
func (w *walker) search(md protoreflect.MessageDescriptor, seen map[protoreflect.FullName]struct{}) bool {
	name := md.FullName()
	if isTarget(name) {
		return true
	}
	if v, ok := w.reach.Load(name); ok {
		return v.(bool)
	}
	if _, ok := seen[name]; ok {
		return false
	}
	seen[name] = struct{}{}
	fields := md.Fields()
	for i := range fields.Len() {
		if sub := messageOf(fields.Get(i)); sub != nil && w.search(sub, seen) {
			return true
		}
	}
	return false
}

// messageOf is the message type a field holds (a map's value type for a map), or nil for a scalar field.
func messageOf(fd protoreflect.FieldDescriptor) protoreflect.MessageDescriptor {
	if fd.IsMap() {
		return fd.MapValue().Message()
	}
	return fd.Message()
}

// collect appends to out every target message within m (m included), walking only populated fields whose type can
// hold a target. Lists, maps, oneofs and any depth are covered.
func (w *walker) collect(m protoreflect.Message, out []protoreflect.Message) []protoreflect.Message {
	if isTarget(m.Descriptor().FullName()) {
		out = append(out, m)
	}
	m.Range(func(fd protoreflect.FieldDescriptor, v protoreflect.Value) bool {
		sub := messageOf(fd)
		if sub == nil || !w.reachable(sub) {
			return true
		}
		switch {
		case fd.IsMap():
			v.Map().Range(func(_ protoreflect.MapKey, mv protoreflect.Value) bool {
				out = w.collect(mv.Message(), out)
				return true
			})
		case fd.IsList():
			l := v.List()
			for i := range l.Len() {
				out = w.collect(l.Get(i).Message(), out)
			}
		default:
			out = w.collect(v.Message(), out)
		}
		return true
	})
	return out
}

// tickFields are a target's user id and two tick fields.
type tickFields struct {
	uid, brand, person protoreflect.FieldDescriptor
}

// fieldsOf finds the tick fields of a target type by name; ok is false when the type lacks them or they have an
// unexpected shape (then the message is left alone).
func fieldsOf(md protoreflect.MessageDescriptor) (tickFields, bool) {
	fs := md.Fields()
	f := tickFields{uid: fs.ByName(userIDField), brand: fs.ByName(brandField), person: fs.ByName(subscriptionVerifiedField)}
	ok := f.uid != nil && f.uid.Kind() == protoreflect.StringKind && f.uid.Cardinality() != protoreflect.Repeated &&
		f.brand != nil && f.brand.Kind() == protoreflect.BoolKind && f.brand.Cardinality() != protoreflect.Repeated &&
		f.person != nil && f.person.Kind() == protoreflect.BoolKind && f.person.Cardinality() != protoreflect.Repeated
	return f, ok
}

// set writes tick onto m: verified for a brand, subscription_verified for a person, both false otherwise.
func (f tickFields) set(m protoreflect.Message, tick Tick) {
	setBool(m, f.brand, tick == TickBrand)
	setBool(m, f.person, tick == TickPerson)
}

func setBool(m protoreflect.Message, fd protoreflect.FieldDescriptor, v bool) {
	if v {
		m.Set(fd, protoreflect.ValueOfBool(true))
		return
	}
	m.Clear(fd)
}
