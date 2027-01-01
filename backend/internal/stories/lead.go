package stories

import (
	"fmt"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

// leadNote is storyDoc.Lead: what a feed draws under a post. It has no author: a feed never names who wrote a note.
type leadNote struct {
	NodeID       string `firestore:"nodeId"`
	Summary      string `firestore:"summary"`
	SourceDomain string `firestore:"sourceDomain,omitempty"`
	Reason       string `firestore:"reason,omitempty"`
	// AnswerPostID is nodeDoc.AnswerPostID; Summary is then empty: readers get the post itself, or nothing of it.
	AnswerPostID string `firestore:"answerPostId,omitempty"`
	// Helpful is the node's helpful votes, which another node has to beat.
	Helpful int64 `firestore:"helpful"`
}

func leadOf(n *nodeDoc) *leadNote {
	l := &leadNote{NodeID: n.ID, Summary: n.Summary, SourceDomain: DisplayDomain(RootDomain(n.SourceURL)), Reason: n.Reason, AnswerPostID: n.AnswerPostID, Helpful: n.Helpful}
	if n.isAnswer() {
		l.Summary = ""
	}
	return l
}

// trackLead keeps s.Lead right after n moved: a published node takes the place when it is free or when more people found
// it helpful, and the lead follows its own votes. It answers true when the lead left and other published nodes may take
// its place: the caller then reads them (nextLead).
func trackLead(s *storyDoc, n *nodeDoc) bool {
	isLead := s.Lead != nil && s.Lead.NodeID == n.ID
	switch {
	case n.Status == nodePublished && (s.Lead == nil || isLead || n.Helpful > s.Lead.Helpful):
		s.Lead = leadOf(n)
	case n.Status != nodePublished && isLead:
		s.Lead = nil
		return s.PublishedNodeCount > 0
	}
	return false
}

// bestLead is the PUBLISHED node of ns with the most helpful votes, the oldest of equals, leaving out the node except (as
// it was stored before the caller moved it); nil for none.
func bestLead(ns []*nodeDoc, except string) *leadNote {
	var best *nodeDoc
	for _, n := range ns {
		if n.Status != nodePublished || n.ID == except {
			continue
		}
		if best == nil || n.Helpful > best.Helpful || (n.Helpful == best.Helpful && n.ID < best.ID) {
			best = n
		}
	}
	if best == nil {
		return nil
	}
	return leadOf(best)
}

// sameLead reports whether two leads read the same and count the same.
func sameLead(a, b *leadNote) bool {
	if a == nil || b == nil {
		return a == b
	}
	return *a == *b
}

// keepLead is trackLead inside tx. It may read the story's nodes, so it runs before the transaction's first write.
func (r *firestoreRepo) keepLead(tx *firestore.Transaction, s *storyDoc, n *nodeDoc) error {
	if !trackLead(s, n) {
		return nil
	}
	docs, err := tx.Documents(r.client.Collection(nodesCollection).Where("storyId", "==", s.ID).Limit(MaxNodesEver)).GetAll()
	if err != nil {
		return fmt.Errorf("stories: next lead note: %w", err)
	}
	ns := make([]*nodeDoc, 0, len(docs))
	for _, d := range docs {
		next, err := decodeNode(d)
		if err != nil {
			return err
		}
		ns = append(ns, next)
	}
	s.Lead = bestLead(ns, n.ID)
	return nil
}

// visibleLead is the note a feed may show for s, or nil: never inside a scam warning, whose words are the operators'.
func visibleLead(s *storyDoc) *posts.StoryLead {
	if s.Lead == nil || s.PublishedNodeCount <= 0 || s.Status == storyScam {
		return nil
	}
	return &posts.StoryLead{NodeID: s.Lead.NodeID, Summary: s.Lead.Summary, SourceDomain: s.Lead.SourceDomain, Reason: reasonToWire(s.Lead.Reason), AnswerPostID: s.Lead.AnswerPostID}
}
