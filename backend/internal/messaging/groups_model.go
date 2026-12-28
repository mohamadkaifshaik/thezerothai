package messaging

// groups_model.go holds the stored shape of plaintext group chats (the "Group chats" section of the proto): groups/{gid}
// and groups/{gid}/groupMessages/{msgId}. The subcollection is not named "messages" on purpose: the collection-group
// sweeps and lookups of the 1:1 messages (retention, disappearing, reports) must never see a group message.

import (
	"slices"
	"time"
)

// GroupsFlagName is the wire name of FEATURE_GROUPS: the `feature` metadata of FEATURE_DISABLED and the string in
// GetMe.enabled_features. Every group RPC checks it after FlagName.
const GroupsFlagName = "groups"

// LargeGroupsFlagName is the wire name of FEATURE_GROUPS_LARGE: whoever it is on for may make and grow a group to
// MaxLargeGroupMembers. That is no more than anyone may until large groups fit the hybrid cipher suite.
const LargeGroupsFlagName = "groups_large"

// Group limits, the caller included. MaxGroupDevices is what the encryption takes: with the hybrid cipher suite a welcome
// carries about 2.6 KB per device, and one to a group of 20 whose members have all updated their keys is 52 KB of the 64 KB
// a device can process (MaxGroupWelcomeBytes; crypto/dzmls/tests/post_quantum.rs holds it). Everyone needs a device in the
// group, so it takes no more people either. The app's copy: kMaxGroupMembers and kMaxGroupDevices. Larger groups
// need a design of their own first (crypto/README.md, "The hybrid cipher suite").
const (
	MaxGroupMembers      = 20
	MaxLargeGroupMembers = MaxGroupMembers
	MaxGroupDevices      = 20
	// maxProfileBatch is the most ids one GetProfiles takes (identity.Directory).
	maxProfileBatch     = 50
	maxGroupNameRunes   = 64
	groupPageDefault    = 20
	groupPageMax        = 50
	groupMsgPageDefault = 30
	groupMsgPageMax     = 50
	groupSincePage      = 100
)

// Collections of the group subsystem.
const (
	groupsCollection   = "groups"
	groupMsgCollection = "groupMessages"
)

// Group message kinds as stored (GroupMsgDoc.Event). Never rename one: stored documents keep them.
const (
	groupEvText         = "text"
	groupEvCreated      = "created"
	groupEvRenamed      = "renamed"
	groupEvAdded        = "added"
	groupEvRemoved      = "removed"
	groupEvLeft         = "left"
	groupEvAdminGranted = "admin_on"
	groupEvAdminRevoked = "admin_off"
	groupEvDescription  = "description"
	groupEvInfoLocked   = "info_locked"
	groupEvInfoUnlocked = "info_unlocked"
	groupEvReset        = "enc_reset"
	groupEvPlan         = "plan"
	groupEvPhoto        = "photo"
)

// Operation names of the group key digests (keyDigest).
const (
	opCreateGroup = "CreateGroup"
	opSendGroup   = "SendGroupMessage"
	opGroupEvent  = "GroupEvent"
)

// GroupLast is the preview of a group's newest message, kept on the group document.
type GroupLast struct {
	MsgID    string    `firestore:"msgId,omitempty"`
	SenderID string    `firestore:"senderId,omitempty"`
	Snippet  string    `firestore:"snippet,omitempty"`
	Event    string    `firestore:"event,omitempty"`
	Unsent   bool      `firestore:"unsent,omitempty"`
	At       time.Time `firestore:"at,omitempty"`
}

// GroupDoc is groups/{gid}. Members keeps join order (the oldest member first); Admins is a subset of Members.
// JoinedAt and Unread are keyed by member uid and lose a member's key when they leave. UpdatedAt is the ListGroups sort
// key (members array-contains uid ORDER BY updatedAt DESC, a composite index).
type GroupDoc struct {
	Name      string               `firestore:"name"`
	Members   []string             `firestore:"members"`
	Admins    []string             `firestore:"admins"`
	JoinedAt  map[string]time.Time `firestore:"joinedAt"`
	Unread    map[string]int64     `firestore:"unread"`
	CreatedBy string               `firestore:"createdBy"`
	CreatedAt time.Time            `firestore:"createdAt"`
	UpdatedAt time.Time            `firestore:"updatedAt"`
	Last      GroupLast            `firestore:"last"`
	// End-to-end encryption (groups_mls.go): Enc "mls" for good once set; the current pair; the device ids of people who
	// left that a commit must remove before anyone sends; and the devices recorded per member (the commit senders and
	// the welcomed devices, less the removed ones), so a leaver's devices are known.
	Enc      string `firestore:"enc,omitempty"`
	MlsGen   int64  `firestore:"mlsGen,omitempty"`
	MlsEpoch int64  `firestore:"mlsEpoch,omitempty"`
	// MlsGroupID is the MLS group id of the current generation, read from the commit that created or reset it; empty on a
	// group from before it was stored. Every later commit must carry it.
	MlsGroupID     []byte              `firestore:"mlsGroupId,omitempty"`
	PendingDevices []string            `firestore:"pendingDevices,omitempty"`
	Devices        map[string][]string `firestore:"devices,omitempty"`
	// Rejoin is, per member, the devices that lost their group state and asked to be added again (RejoinGroup); a commit
	// that welcomes one clears it, and a member who leaves takes theirs along.
	Rejoin map[string][]string `firestore:"rejoin,omitempty"`
	// Settings (UpdateGroupSettings): the description, whether only admins may change the name and description, and
	// the members who muted the group (no push for them; leaving drops the entry).
	Description string `firestore:"description,omitempty"`
	// BeaconID is the plan the group is about (groups_plan.go), an id that is never followed here.
	BeaconID string `firestore:"beaconId,omitempty"`
	// The group's photo (groups_photo.go): its GROUP_AVATAR media id, the member who uploaded it ("" once they
	// left) and its public URLs.
	AvatarMediaID  string   `firestore:"avatarMediaId,omitempty"`
	AvatarBy       string   `firestore:"avatarBy,omitempty"`
	AvatarURL      string   `firestore:"avatarUrl,omitempty"`
	AvatarThumbURL string   `firestore:"avatarThumbUrl,omitempty"`
	InfoAdminsOnly bool     `firestore:"infoAdminsOnly,omitempty"`
	Muted          []string `firestore:"muted,omitempty"`
	// Each member's own settings (UpdateChatSettings, chat_settings.go), dropped when they leave. MutedUntil is a mute with
	// an end; one without is in Muted. A new message empties ArchivedBy but for the members who muted the group.
	MutedUntil map[string]time.Time `firestore:"mutedUntil,omitempty"`
	PinnedBy   []string             `firestore:"pinnedBy,omitempty"`
	ArchivedBy []string             `firestore:"archivedBy,omitempty"`
}

// GroupMsgDoc is groups/{gid}/groupMessages/{msgId}: a text message (Event "text") or a system line. UpdatedAt moves on
// every send, edit and unsend: the since order of ListGroupMessages.
type GroupMsgDoc struct {
	SenderID  string    `firestore:"senderId"`
	Text      string    `firestore:"text"`
	Event     string    `firestore:"event"`
	Targets   []string  `firestore:"targets,omitempty"`
	EventText string    `firestore:"eventText,omitempty"`
	CreatedAt time.Time `firestore:"createdAt"`
	UpdatedAt time.Time `firestore:"updatedAt"`
	EditedAt  time.Time `firestore:"editedAt,omitempty"`
	Unsent    bool      `firestore:"unsent,omitempty"`
	// Removed: a moderator took the message down (TakedownGroupMessage). It is also Unsent, so every client, an old one
	// included, shows no content; a client that knows Removed says why.
	Removed bool `firestore:"removed,omitempty"`
	// Encrypted groups: the MLS application message, the sender's report commitment, the pair it was built in and
	// whether it is a control payload (no preview, unread or push). Ciphertext and Commitment are deleted by an unsend.
	Ciphertext []byte `firestore:"ciphertext,omitempty"`
	Commitment []byte `firestore:"commitment,omitempty"`
	MlsGen     int64  `firestore:"mlsGen,omitempty"`
	MlsEpoch   int64  `firestore:"mlsEpoch,omitempty"`
	Control    bool   `firestore:"control,omitempty"`
	// CtExpireAt is the retention sweep's trigger (createdAt + CiphertextRetention; never a TTL policy, which would
	// delete the record); CtRemoved is set when the sweep deleted the ciphertext.
	CtExpireAt time.Time `firestore:"ctExpireAt,omitempty"`
	CtRemoved  bool      `firestore:"ctRemoved,omitempty"`
}

// GroupMsgRow is a stored group message with its id.
type GroupMsgRow struct {
	ID string
	GroupMsgDoc
}

// GroupRow is a stored group with its id.
type GroupRow struct {
	ID string
	GroupDoc
}

// GroupID is the id of the group a CreateGroup call creates: keyDigest(creator, "CreateGroup", key), so a retry finds it.
func GroupID(creatorUID, key string) string { return keyDigest(creatorUID, opCreateGroup, key) }

// GroupMessageID is the id of a SendGroupMessage: keyDigest(sender, "SendGroupMessage", gid + "|" + key).
func GroupMessageID(senderUID, groupID, key string) string {
	return keyDigest(senderUID, opSendGroup, groupID+"|"+key)
}

// groupEventID is the id of a system line written by a group change: unique per (actor, group, key, kind, index), so a
// retried change with the same key rewrites the same line instead of adding one.
func groupEventID(actorUID, groupID, key, kind string, i int) string {
	return keyDigest(actorUID, opGroupEvent, groupID+"|"+key+"|"+kind+"|"+string(rune('a'+i))) //nolint:gosec // G115: i is a line index below MaxGroupMembers
}

func (g GroupDoc) isMember(uid string) bool { return uid != "" && slices.Contains(g.Members, uid) }
func (g GroupDoc) isAdmin(uid string) bool  { return uid != "" && slices.Contains(g.Admins, uid) }

// canEditInfo: whether uid may change the name or the description (any member, admins only while InfoAdminsOnly).
func (g GroupDoc) canEditInfo(uid string) bool {
	return g.isMember(uid) && (!g.InfoAdminsOnly || g.isAdmin(uid))
}

// lastOf is the group preview of one stored message.
func lastOf(id string, m GroupMsgDoc) GroupLast {
	l := GroupLast{MsgID: id, SenderID: m.SenderID, Event: m.Event, Unsent: m.Unsent, At: m.CreatedAt}
	if m.Event == groupEvText && !m.Unsent {
		l.Snippet = snippetOf(m.Text)
	}
	return l
}

// removeMember drops uid from the group's member list, admins, join times and unread counts. When the group still has
// members but no admin, the longest-standing member becomes admin (promoted is that uid, "" otherwise).
func (g *GroupDoc) removeMember(uid string) (promoted string) {
	g.Members = slices.DeleteFunc(slices.Clone(g.Members), func(m string) bool { return m == uid })
	g.Admins = slices.DeleteFunc(slices.Clone(g.Admins), func(m string) bool { return m == uid })
	g.Muted, g.PinnedBy, g.ArchivedBy = setMember(g.Muted, uid, false), setMember(g.PinnedBy, uid, false), setMember(g.ArchivedBy, uid, false)
	delete(g.MutedUntil, uid)
	delete(g.JoinedAt, uid)
	if g.AvatarBy == uid {
		g.AvatarBy = "" // the photo stays the group's
	}
	if len(g.Members) == 0 {
		g.setPhoto("", "")
	}
	delete(g.Unread, uid)
	if len(g.Admins) == 0 && len(g.Members) > 0 {
		g.Admins = []string{g.Members[0]}
		return g.Members[0]
	}
	return ""
}
