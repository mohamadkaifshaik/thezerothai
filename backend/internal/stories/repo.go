package stories

import (
	"context"
	"errors"
	"fmt"
	"reflect"
	"slices"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// The collections this module owns (the lifecycle guard in apiserver has a row for each).
const (
	storiesCollection = "stories"
	nodesCollection   = "storyNodes"
	votesCollection   = "storyNodeVotes"
	votersCollection  = "storyVoters"
	claimsCollection  = "storyVoteClaims"
)

// addInput is one AddStoryNode, validated, with its ids drawn before the transaction.
type addInput struct {
	UID, PostID string
	// PostAuthorID is the post's author (follow-graph isolation of the node's votes).
	PostAuthorID string
	// StoryID is the story the caller asked for ("" for none).
	StoryID string
	// Title is the validated title ("" when none was sent), Type the stored story type.
	Title, Type               string
	Phase, Summary, SourceURL string
	// Reason is why the note was added ("" for none), ShowAuthor whether its author is named once it is published.
	Reason                string
	ShowAuthor            bool
	NewStoryID, NewNodeID string
	// Answer says the note is a post (AnswerPostID; not known yet on a DryRun).
	Answer       bool
	AnswerPostID string
	// DryRun applies every rule and writes nothing.
	DryRun bool
	// AuthorNetwork is the keyed hash of the caller's network on the new node (nodeDoc.AuthorNetwork).
	AuthorNetwork        string
	IdemKey, RequestHash string
	Now                  time.Time
}

// addResult is what AddStoryNode wrote (or found, for a replay).
type addResult struct {
	Story *storyDoc
	Node  *nodeDoc
}

// voteResult is a node after a vote or a report, with its story and the caller's vote doc.
type voteResult struct {
	Node       *nodeDoc
	Story      *storyDoc
	Mine       *voteDoc
	Transition transition
	// Outcome is the follow-up of a note this act published or dismissed, staged with it; nil for none.
	Outcome *OutcomeWork
}

// repository is the storage seam of the service (firestoreRepo in production, memRepo in tests). The state machine
// itself lives in rules.go and decide*.go, so both implementations run the same rules.
type repository interface {
	story(ctx context.Context, id string) (*storyDoc, error)
	// nodes is every node of the story (at most MaxNodesPerStory exist).
	nodes(ctx context.Context, storyID string) ([]*nodeDoc, error)
	votes(ctx context.Context, uid string, nodeIDs []string) (map[string]*voteDoc, error)
	add(ctx context.Context, in addInput) (addResult, error)
	// replayed answers a retried AddStoryNode from its idempotency record (ok false when there is none); a different
	// request under the same key is IDEMPOTENCY_KEY_REUSED.
	replayed(ctx context.Context, in addInput) (res addResult, ok bool, err error)
	// node reads one node (ErrNodeNotFound when unknown), outside any transaction: its authors never change.
	node(ctx context.Context, id string) (*nodeDoc, error)
	vote(ctx context.Context, in voteInput) (voteResult, error)
	report(ctx context.Context, in voteInput) (voteResult, error)
	summaries(ctx context.Context, ids []string) (map[string]*storyDoc, error)
	// contributors is the totals of the accounts that have any (an account without a note is absent).
	contributors(ctx context.Context, uids []string) (map[string]*contributorDoc, error)
	// myNodes is a page of uid's notes in every status, newest first, after the note after ("" for the first page). An
	// after that is not one of uid's notes is ErrNodeNotFound.
	myNodes(ctx context.Context, uid, after string, limit int) ([]*nodeDoc, error)
	// pending is a page of the notes in review of every story, newest first, before the note before ("" for the first page).
	pending(ctx context.Context, before string, limit int) ([]*nodeDoc, error)
	// wroteIn reports whether uid has a note in the story, of any status.
	wroteIn(ctx context.Context, uid, storyID string) (bool, error)
	// addRead counts one more person who opened the story (reads.go).
	addRead(ctx context.Context, storyID string, now time.Time) error
}

type firestoreRepo struct {
	client *firestore.Client
	links  PostLinker
	idem   *idempotency.Store
	// outbox makes what follows an outcome durable; nil stages nothing (an operator's tool, tests).
	outbox WorkOutbox
}

func newFirestoreRepo(client *firestore.Client, links PostLinker) *firestoreRepo {
	return &firestoreRepo{client: client, links: links, idem: idempotency.New(client)}
}

func (r *firestoreRepo) storyRef(id string) *firestore.DocumentRef {
	return r.client.Collection(storiesCollection).Doc(id)
}
func (r *firestoreRepo) nodeRef(id string) *firestore.DocumentRef {
	return r.client.Collection(nodesCollection).Doc(id)
}
func (r *firestoreRepo) voteRef(nodeID, uid string) *firestore.DocumentRef {
	return r.client.Collection(votesCollection).Doc(voteDocID(nodeID, uid))
}

func decodeStory(snap *firestore.DocumentSnapshot) (*storyDoc, error) {
	s := &storyDoc{ID: snap.Ref.ID}
	if err := snap.DataTo(s); err != nil {
		return nil, fmt.Errorf("stories: decode story: %w", err)
	}
	return s, nil
}

func decodeNode(snap *firestore.DocumentSnapshot) (*nodeDoc, error) {
	n := &nodeDoc{ID: snap.Ref.ID}
	if err := snap.DataTo(n); err != nil {
		return nil, fmt.Errorf("stories: decode node: %w", err)
	}
	return n, nil
}

func (r *firestoreRepo) story(ctx context.Context, id string) (*storyDoc, error) {
	snap, err := r.storyRef(id).Get(ctx)
	switch {
	case status.Code(err) == codes.NotFound:
		return nil, ErrStoryNotFound
	case err != nil:
		return nil, fmt.Errorf("stories: get story: %w", err)
	}
	return decodeStory(snap)
}

// nodes is one equality query (served by the automatic single-field index; no composite index), bounded by the cap
// of every node a story ever takes (MaxNodesEver; GetStory drops the REJECTED ones).
func (r *firestoreRepo) nodes(ctx context.Context, storyID string) ([]*nodeDoc, error) {
	docs, err := r.client.Collection(nodesCollection).Where("storyId", "==", storyID).Limit(MaxNodesEver).Documents(ctx).GetAll()
	if err != nil {
		return nil, fmt.Errorf("stories: list nodes: %w", err)
	}
	out := make([]*nodeDoc, 0, len(docs))
	for _, d := range docs {
		n, err := decodeNode(d)
		if err != nil {
			return nil, err
		}
		out = append(out, n)
	}
	return out, nil
}

// votes is one GetAll of the caller's natural-key vote docs on the given nodes.
func (r *firestoreRepo) votes(ctx context.Context, uid string, nodeIDs []string) (map[string]*voteDoc, error) {
	out := map[string]*voteDoc{}
	if len(nodeIDs) == 0 {
		return out, nil
	}
	refs := make([]*firestore.DocumentRef, len(nodeIDs))
	for i, id := range nodeIDs {
		refs[i] = r.voteRef(id, uid)
	}
	snaps, err := r.client.GetAll(ctx, refs)
	if err != nil {
		return nil, fmt.Errorf("stories: get votes: %w", err)
	}
	for i, s := range snaps {
		if !s.Exists() {
			continue
		}
		v := &voteDoc{}
		if err = s.DataTo(v); err != nil {
			return nil, fmt.Errorf("stories: decode vote: %w", err)
		}
		out[nodeIDs[i]] = v
	}
	return out, nil
}

func (r *firestoreRepo) summaries(ctx context.Context, ids []string) (map[string]*storyDoc, error) {
	out := map[string]*storyDoc{}
	if len(ids) == 0 {
		return out, nil
	}
	refs := make([]*firestore.DocumentRef, len(ids))
	for i, id := range ids {
		refs[i] = r.storyRef(id)
	}
	snaps, err := r.client.GetAll(ctx, refs)
	if err != nil {
		return nil, fmt.Errorf("stories: get %d stories: %w", len(ids), err)
	}
	for _, s := range snaps {
		if !s.Exists() {
			continue
		}
		d, err := decodeStory(s)
		if err != nil {
			return nil, err
		}
		out[d.ID] = d
	}
	return out, nil
}

// add is AddStoryNode's one transaction. Reads first (the idempotency record, the post's link, the target story, the
// caller's nodes in it), then decideAdd, then the writes: the story (created or counted), the node, the post's link
// when it had none, and the idempotency record.
func (r *firestoreRepo) add(ctx context.Context, in addInput) (addResult, error) {
	var out addResult
	var linked bool
	err := r.client.RunTransaction(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		linked = false
		rec, err := r.idem.Get(ctx, tx, in.IdemKey)
		switch {
		case err == nil:
			return r.replayAdd(tx, in, rec, &out)
		case !errors.Is(err, idempotency.ErrNotFound):
			return err
		}
		if in.AnswerPostID != "" {
			// Read here, so that an answer deleted at the same moment either never joins or is taken out by its deletion.
			if _, _, err = r.links.ReadStoryLink(tx, in.AnswerPostID); errors.Is(err, posts.ErrNotFound) {
				return errPostNotFound()
			} else if err != nil {
				return err
			}
		}
		kind, current, err := r.links.ReadStoryLink(tx, in.PostID)
		if err != nil {
			if errors.Is(err, posts.ErrNotFound) {
				return errPostNotFound()
			}
			return err
		}
		target := current
		if target == "" {
			target = in.StoryID
		}
		var existing *storyDoc
		var mine []*nodeDoc
		if target != "" && (current == "" || in.StoryID == "" || in.StoryID == current) {
			snap, err := tx.Get(r.storyRef(target))
			switch {
			case status.Code(err) == codes.NotFound:
			case err != nil:
				return fmt.Errorf("stories: get story: %w", err)
			default:
				if existing, err = decodeStory(snap); err != nil {
					return err
				}
				q := r.client.Collection(nodesCollection).Where("storyId", "==", target).Where("authorId", "==", in.UID).Limit(8)
				docs, err := tx.Documents(q).GetAll()
				if err != nil {
					return fmt.Errorf("stories: list own nodes: %w", err)
				}
				for _, d := range docs {
					n, err := decodeNode(d)
					if err != nil {
						return err
					}
					mine = append(mine, n)
				}
			}
		}
		plan, err := decideAdd(in, kind, current, existing, mine)
		if err != nil {
			return err
		}
		totals := &contributorDoc{}
		if _, err = getOptional(tx, r.contributorRef(in.UID), totals); err != nil {
			return fmt.Errorf("stories: get contributor: %w", err)
		}
		if err = totals.countAdd(in.Now); err != nil {
			return err
		}
		if in.DryRun {
			return nil
		}
		b := store.NewFirestoreTxBatch(tx)
		b.Set(r.contributorRef(in.UID), totals)
		if plan.NewStory {
			b.Create(r.storyRef(plan.Story.ID), plan.Story)
		} else {
			b.Set(r.storyRef(plan.Story.ID), plan.Story)
		}
		b.Create(r.nodeRef(plan.Node.ID), plan.Node)
		if plan.Link {
			r.links.StageStoryLink(b, in.PostID, plan.Story.ID)
			linked = true
		}
		r.idem.Put(b, in.IdemKey, idempotency.Record{
			UID: in.UID, RPC: rpcAddStoryNode, RequestHash: in.RequestHash,
			Result: map[string]string{"storyId": plan.Story.ID, "nodeId": plan.Node.ID},
		})
		out = addResult{Story: plan.Story, Node: plan.Node}
		return b.Err()
	})
	if err == nil && linked {
		r.links.ForgetPosts(in.PostID)
	}
	return out, err
}

func (r *firestoreRepo) replayed(ctx context.Context, in addInput) (addResult, bool, error) {
	var out addResult
	found := false
	err := r.client.RunTransaction(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		found = false
		rec, err := r.idem.Get(ctx, tx, in.IdemKey)
		switch {
		case errors.Is(err, idempotency.ErrNotFound):
			return nil
		case err != nil:
			return err
		}
		found = true
		return r.replayAdd(tx, in, rec, &out)
	}, firestore.ReadOnly)
	return out, found, err
}

// replayAdd answers a replayed AddStoryNode from its record: the same request gets the node it created, a different
// one is IDEMPOTENCY_KEY_REUSED.
func (r *firestoreRepo) replayAdd(tx *firestore.Transaction, in addInput, rec idempotency.Record, out *addResult) error {
	if rec.RequestHash != in.RequestHash {
		return errKeyReused()
	}
	nodeSnap, err := tx.Get(r.nodeRef(rec.Result["nodeId"]))
	if err != nil {
		if status.Code(err) == codes.NotFound {
			return errNodeNotFound()
		}
		return fmt.Errorf("stories: replay node: %w", err)
	}
	storySnap, err := tx.Get(r.storyRef(rec.Result["storyId"]))
	if err != nil {
		if status.Code(err) == codes.NotFound {
			return errStoryNotFound()
		}
		return fmt.Errorf("stories: replay story: %w", err)
	}
	if out.Node, err = decodeNode(nodeSnap); err != nil {
		return err
	}
	out.Story, err = decodeStory(storySnap)
	return err
}

// readNodeState reads, in tx, the node, the caller's vote doc and the node's story (all reads, before any write).
func (r *firestoreRepo) readNodeState(tx *firestore.Transaction, uid, nodeID string) (*nodeDoc, *storyDoc, *voteDoc, error) {
	snap, err := tx.Get(r.nodeRef(nodeID))
	switch {
	case status.Code(err) == codes.NotFound:
		return nil, nil, nil, ErrNodeNotFound
	case err != nil:
		return nil, nil, nil, fmt.Errorf("stories: get node: %w", err)
	}
	n, err := decodeNode(snap)
	if err != nil {
		return nil, nil, nil, err
	}
	var mine *voteDoc
	vs, err := tx.Get(r.voteRef(nodeID, uid))
	switch {
	case status.Code(err) == codes.NotFound:
	case err != nil:
		return nil, nil, nil, fmt.Errorf("stories: get vote: %w", err)
	default:
		mine = &voteDoc{}
		if err = vs.DataTo(mine); err != nil {
			return nil, nil, nil, fmt.Errorf("stories: decode vote: %w", err)
		}
	}
	ss, err := tx.Get(r.storyRef(n.StoryID))
	if err != nil {
		return nil, nil, nil, fmt.Errorf("stories: get node story: %w", err)
	}
	s, err := decodeStory(ss)
	if err != nil {
		return nil, nil, nil, err
	}
	return n, s, mine, nil
}

// node implements repository.
func (r *firestoreRepo) node(ctx context.Context, id string) (*nodeDoc, error) {
	snap, err := r.nodeRef(id).Get(ctx)
	switch {
	case status.Code(err) == codes.NotFound:
		return nil, ErrNodeNotFound
	case err != nil:
		return nil, fmt.Errorf("stories: get node: %w", err)
	}
	return decodeNode(snap)
}

func (r *firestoreRepo) voterRef(uid string) *firestore.DocumentRef {
	return r.client.Collection(votersCollection).Doc(uid)
}

// claimRef is the dedup claim of one hash (already salted with the node id); kind is "d" (device) or "s" (network).
func (r *firestoreRepo) claimRef(kind, hash string) *firestore.DocumentRef {
	return r.client.Collection(claimsCollection).Doc(kind + "_" + hash)
}

// getOptional reads ref in tx into out; false when the document does not exist.
func getOptional(tx *firestore.Transaction, ref *firestore.DocumentRef, out any) (bool, error) {
	snap, err := tx.Get(ref)
	switch {
	case status.Code(err) == codes.NotFound:
		return false, nil
	case err != nil:
		return false, err
	}
	return true, snap.DataTo(out)
}

// readClaim reads the claim of hash ("" reads nothing).
func (r *firestoreRepo) readClaim(tx *firestore.Transaction, kind, hash string) (*claimDoc, error) {
	if hash == "" {
		return nil, nil
	}
	c := &claimDoc{}
	ok, err := getOptional(tx, r.claimRef(kind, hash), c)
	if err != nil || !ok {
		return nil, err
	}
	return c, nil
}

// readVoteState reads, in tx, everything the earned-vote rule needs: the node, its story, the caller's vote doc, the
// caller's voter standing and the device and network claims (all reads, before any write).
func (r *firestoreRepo) readVoteState(tx *firestore.Transaction, in voteInput) (voteState, error) {
	n, s, mine, err := r.readNodeState(tx, in.UID, in.NodeID)
	if err != nil {
		return voteState{}, err
	}
	st := voteState{Node: n, Story: s, Mine: mine}
	voter := &voterDoc{}
	ok, err := getOptional(tx, r.voterRef(in.UID), voter)
	if err != nil {
		return voteState{}, fmt.Errorf("stories: get voter: %w", err)
	}
	if ok {
		st.Voter = voter
	}
	if st.DeviceClaim, err = r.readClaim(tx, "d", in.DeviceHash); err != nil {
		return voteState{}, fmt.Errorf("stories: get device claim: %w", err)
	}
	if st.Subnet, err = r.readClaim(tx, "s", in.SubnetHash); err != nil {
		return voteState{}, fmt.Errorf("stories: get network claim: %w", err)
	}
	return st, nil
}

// stageClaims takes the device and network claims a counted vote or report needs: it creates a missing claim and adds
// the caller to a network claim with room (voteWeight refused a taken device and a full network). The claims were read
// in the same transaction, so two concurrent votes cannot both take the last place.
func (r *firestoreRepo) stageClaims(b *store.FirestoreTxBatch, in voteInput, st voteState) {
	fresh := claimDoc{NodeID: in.NodeID, UserID: in.UID, UserIDs: []string{in.UID}, CreatedAt: in.Now, ExpireAt: in.Now.Add(ClaimTTL)}
	if in.DeviceHash != "" && st.DeviceClaim == nil {
		b.Create(r.claimRef("d", in.DeviceHash), fresh)
	}
	if in.SubnetHash == "" {
		return
	}
	switch c := st.Subnet; {
	case c == nil:
		b.Create(r.claimRef("s", in.SubnetHash), fresh)
	case !c.holds(in.UID):
		next := *c
		next.UserIDs = append(slices.Clone(c.UserIDs), in.UID)
		if len(c.UserIDs) == 0 && c.UserID != "" {
			next.UserIDs = []string{c.UserID, in.UID}
		}
		next.ExpireAt = in.Now.Add(ClaimTTL)
		b.Set(r.claimRef("s", in.SubnetHash), next)
	}
}

// vote is VoteStoryNode's one transaction: the earned-vote rule, the counters, the velocity breaker and promotion or
// dismissal, atomically, so two concurrent votes can never both promote a node or both claim one device or network
// (Firestore retries the loser on the fresh state).
func (r *firestoreRepo) vote(ctx context.Context, in voteInput) (voteResult, error) {
	return r.earnedTx(ctx, in, decideVote, func(m *voteDoc) int64 { return m.Weight })
}

// report is ReportStoryNode's one transaction: the earned-vote rule and the freeze rule, atomically.
func (r *firestoreRepo) report(ctx context.Context, in voteInput) (voteResult, error) {
	return r.earnedTx(ctx, in, decideReport, func(m *voteDoc) int64 { return m.ReportWeight })
}

// nodeMoved reports whether a vote or report changed anything of the node but its updatedAt.
func nodeMoved(before, after *nodeDoc) bool {
	a, b := *before, *after
	a.UpdatedAt, b.UpdatedAt = time.Time{}, time.Time{}
	return !reflect.DeepEqual(normNode(a), normNode(b))
}

// normNode makes empty and nil slices compare equal.
func normNode(n nodeDoc) nodeDoc {
	if len(n.RecentHelpfulAt) == 0 {
		n.RecentHelpfulAt = nil
	}
	if len(n.ReportNetworks) == 0 {
		n.ReportNetworks = nil
	}
	if len(n.HelpfulNetworks) == 0 {
		n.HelpfulNetworks = nil
	}
	return n
}

// earnedTx runs one earned vote or report: read the state, decide, then write the viewer's vote, the node, the story
// when the decision moved the node or its lead note, and the device and network claims when the act counted
// ([weight] > 0).
func (r *firestoreRepo) earnedTx(
	ctx context.Context,
	in voteInput,
	decide func(voteInput, voteState) (voteResult, bool, error),
	weight func(*voteDoc) int64,
) (voteResult, error) {
	var out voteResult
	err := r.client.RunTransaction(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		st, err := r.readVoteState(tx, in)
		if err != nil {
			return err
		}
		res, changed, err := decide(in, st)
		if err != nil {
			return err
		}
		out = res
		if !changed {
			return nil
		}
		// The author's totals move in the same transaction as the note that moved them.
		stageRewards := func(store.Batch) {}
		if res.Transition != transitionNone {
			if stageRewards, err = r.settleTx(tx, res.Node, in.Now); err != nil {
				return err
			}
		}
		lead := res.Story.Lead
		if err = r.keepLead(tx, res.Story, res.Node); err != nil {
			return err
		}
		b := store.NewFirestoreTxBatch(tx)
		stageRewards(b)
		if out.Outcome, err = r.stageOutcome(b, res.Node, res.Transition, in.Now); err != nil {
			return err
		}
		b.Set(r.voteRef(in.NodeID, in.UID), res.Mine)
		// The node doc is the hot document of a busy note (Firestore sustains about one write a second per document):
		// it is written only when the act moved it, never for a recorded-only (weight 0, shadow-muted) vote or report.
		if nodeMoved(st.Node, res.Node) {
			b.Set(r.nodeRef(in.NodeID), res.Node)
		}
		if res.Transition != transitionNone || !sameLead(lead, res.Story.Lead) {
			b.Set(r.storyRef(st.Story.ID), res.Story)
		}
		if weight(res.Mine) > 0 {
			r.stageClaims(b, in, st)
		}
		return b.Err()
	})
	return out, err
}
