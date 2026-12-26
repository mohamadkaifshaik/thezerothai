package media

import (
	"context"
	"testing"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	mediav1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/media/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

type staticFlagChecker map[string]bool

func (f staticFlagChecker) Enabled(_ string, name string) bool { return f[name] }

func TestGuardContentDisclosure_IsAIGenerated(t *testing.T) {
	srvOff := NewServer(nil, staticFlagChecker{FlagName: true})
	err := srvOff.guardContentDisclosure(context.Background(), "uid-a", []*mediav1.UploadItem{{IsAiGenerated: true}})
	if err == nil {
		t.Fatal("expected FEATURE_DISABLED when content_disclosure is off")
	}
	ae, ok := err.(*apierr.Error)
	if !ok || ae.Reason != commonv1.ErrorReason_ERROR_REASON_FEATURE_DISABLED || ae.Metadata["feature"] != ContentDisclosureFlagName {
		t.Fatalf("got err %v, want FEATURE_DISABLED feature=%s", err, ContentDisclosureFlagName)
	}

	srvOn := NewServer(nil, staticFlagChecker{FlagName: true, ContentDisclosureFlagName: true})
	if err := srvOn.guardContentDisclosure(context.Background(), "uid-a", []*mediav1.UploadItem{{IsAiGenerated: true}}); err != nil {
		t.Fatalf("unexpected error when content_disclosure is on: %v", err)
	}
}

func TestRefToProto_SyncsVideoLabelBit8AndIsAIGenerated(t *testing.T) {
	pb1 := RefToProto(Ref{ID: "1000000000000000001", IsAIGenerated: true})
	if !pb1.GetIsAiGenerated() {
		t.Fatal("expected IsAiGenerated=true")
	}
	pb2 := RefToProto(Ref{ID: "1000000000000000002", VideoLabels: VideoLabelAIGenerated})
	if !pb2.GetIsAiGenerated() {
		t.Fatal("expected IsAiGenerated=true when video_labels bit 8 is set")
	}
	pb3 := RefToProto(Ref{ID: "1000000000000000003"})
	if pb3.GetIsAiGenerated() {
		t.Fatal("expected IsAiGenerated=false when neither is set")
	}
}

func TestGuardContentDisclosure_AIVideoLabelToo(t *testing.T) {
	label := []*mediav1.UploadItem{{VideoLabels: VideoLabelAIGenerated}}
	off := &Server{}
	if err := off.guardContentDisclosure(context.Background(), "uid-a", label); err == nil {
		t.Fatal("the AI video label passed with content_disclosure off")
	}
	other := []*mediav1.UploadItem{{VideoLabels: 1}}
	if err := off.guardContentDisclosure(context.Background(), "uid-a", other); err != nil {
		t.Fatalf("another label was refused: %v", err)
	}
}
