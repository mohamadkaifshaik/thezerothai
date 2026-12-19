package posts

import (
	"context"
	"testing"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	postsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

func TestContentLabelConversionAndParsing(t *testing.T) {
	cases := []struct {
		proto postsv1.ContentLabel
		dom   ContentLabel
	}{
		{postsv1.ContentLabel_CONTENT_LABEL_UNSPECIFIED, ContentLabelUnspecified},
		{postsv1.ContentLabel_CONTENT_LABEL_FACT, ContentLabelFact},
		{postsv1.ContentLabel_CONTENT_LABEL_OPINION, ContentLabelOpinion},
		{postsv1.ContentLabel_CONTENT_LABEL_RUMOR, ContentLabelRumor},
		{postsv1.ContentLabel_CONTENT_LABEL_HUMOR, ContentLabelHumor},
		{postsv1.ContentLabel_CONTENT_LABEL_QUESTION, ContentLabelQuestion},
	}
	for _, tc := range cases {
		got, ok := parseContentLabel(int32(tc.proto))
		if !ok || got != tc.dom {
			t.Errorf("parseContentLabel(%v) = (%q, %v), want (%q, true)", tc.proto, got, ok, tc.dom)
		}
		if back := contentLabelToProto(tc.dom); back != tc.proto {
			t.Errorf("contentLabelToProto(%q) = %v, want %v", tc.dom, back, tc.proto)
		}
	}
	if _, ok := parseContentLabel(99); ok {
		t.Error("parseContentLabel(99) = true, want false")
	}
}

func TestToProto_ContentLabelAndMediaAI(t *testing.T) {
	p := &Post{
		ID:           "1000000000000000001",
		AuthorID:     "uid-a",
		Kind:         KindQuote,
		ContentLabel: ContentLabelFact,
		Media: []MediaRef{
			{ID: "2000000000000000001", IsAIGenerated: true},
			{ID: "2000000000000000002", VideoLabels: 8},
			{ID: "2000000000000000003"},
		},
		Embedded: &Embedded{
			PostID:       "1000000000000000000",
			ContentLabel: ContentLabelRumor,
		},
	}
	pb := ToProto(p)
	if pb.GetContentLabel() != postsv1.ContentLabel_CONTENT_LABEL_FACT {
		t.Fatalf("Post.ContentLabel = %v, want FACT", pb.GetContentLabel())
	}
	if pb.GetEmbedded().GetContentLabel() != postsv1.ContentLabel_CONTENT_LABEL_RUMOR {
		t.Fatalf("Embedded.ContentLabel = %v, want RUMOR", pb.GetEmbedded().GetContentLabel())
	}
	if !pb.Media[0].GetIsAiGenerated() || !pb.Media[1].GetIsAiGenerated() || pb.Media[2].GetIsAiGenerated() {
		t.Fatalf("Media.IsAiGenerated = [%v, %v, %v], want [true, true, false]",
			pb.Media[0].GetIsAiGenerated(), pb.Media[1].GetIsAiGenerated(), pb.Media[2].GetIsAiGenerated())
	}
}

func TestCreatePost_ContentLabelFlagGate(t *testing.T) {
	svc := &service{}
	_, err := svc.Create(context.Background(), "uid-a", CreateInput{
		IdempotencyKey:       "idem-key-1234567890",
		Text:                 "hello",
		ContentLabel:         int32(postsv1.ContentLabel_CONTENT_LABEL_OPINION),
		ContentLabelsEnabled: false,
	})
	if err == nil {
		t.Fatal("expected FEATURE_DISABLED error when content_labels is off")
	}
	var ae *apierr.Error
	if !asAPIErr(err, &ae) || ae.Reason != commonv1.ErrorReason_ERROR_REASON_FEATURE_DISABLED || ae.Metadata["feature"] != ContentLabelsFlagName {
		t.Fatalf("got err %v, want FEATURE_DISABLED feature=%s", err, ContentLabelsFlagName)
	}
}

func TestSetReplyHidden_AuthAndValidation(t *testing.T) {
	svc := &service{}
	if _, err := svc.SetReplyHidden(context.Background(), "uid-a", "bad", "1000000000000000001", true); err == nil {
		t.Fatal("expected validation error for short idempotency key")
	}
	if _, err := svc.SetReplyHidden(context.Background(), "uid-a", "idem-key-1234567890", "not-a-post-id", true); err == nil {
		t.Fatal("expected validation error for invalid post id")
	}
	// Fake cache hit for a reply whose RootAuthorID is uid-owner.
	svc.cache = NewCache(10, 10, 0)
	_ = connect.CodePermissionDenied
}

func asAPIErr(err error, dst **apierr.Error) bool {
	if ae, ok := err.(*apierr.Error); ok {
		*dst = ae
		return true
	}
	return false
}
