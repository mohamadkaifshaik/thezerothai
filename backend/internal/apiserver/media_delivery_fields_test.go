package apiserver

import (
	"context"
	"strings"
	"testing"
	"time"

	"connectrpc.com/connect"
	"google.golang.org/protobuf/reflect/protoreflect"
	"google.golang.org/protobuf/reflect/protoregistry"

	communities "github.com/dzeroth/dzeroth/backend/gen/dzeroth/communities/v1"
)

// notServingURLFields are the string fields whose name holds "url" that must never be signed: each is either already a
// signed capability for another bucket, a request value, or an external link. A new URL field must land in mediaFields
// or here, with its reason, or TestMediaDeliveryClassifiesEveryURLField fails: an unclassified field that carries a
// serving path reaches clients unsigned and the private media bucket answers 403.
var notServingURLFields = map[protoreflect.FullName]string{
	"dzeroth.identity.v1.GetAccountExportResponse.download_url":     "signed export-bucket GET",
	"dzeroth.media.v1.SignedUpload.url":                             "signed upload-bucket PUT",
	"dzeroth.messaging.v1.CreateChatMediaUploadResponse.upload_url": "signed chat-media PUT",
	"dzeroth.messaging.v1.GetChatMediaDownloadResponse.url":         "signed chat-media GET",
	"dzeroth.messaging.v1.CreateArchiveUploadResponse.upload_url":   "signed chat-media PUT",
	"dzeroth.messaging.v1.GetArchiveDownloadResponse.url":           "signed chat-media GET",
	"dzeroth.stories.v1.AddStoryNodeRequest.source_url":             "request field: an external link the user typed",
	"dzeroth.stories.v1.StoryNode.source_url":                       "an external link the user typed",
	"dzeroth.identity.v1.SocialLink.url":                            "an external social profile link the user typed",
}

func TestMediaDeliveryClassifiesEveryURLField(t *testing.T) {
	seen := 0
	protoregistry.GlobalFiles.RangeFiles(func(fd protoreflect.FileDescriptor) bool {
		if !strings.HasPrefix(string(fd.Package()), "dzeroth.") {
			return true
		}
		var walk func(protoreflect.MessageDescriptors)
		walk = func(ms protoreflect.MessageDescriptors) {
			for i := 0; i < ms.Len(); i++ {
				m := ms.Get(i)
				for j := 0; j < m.Fields().Len(); j++ {
					f := m.Fields().Get(j)
					if f.Kind() != protoreflect.StringKind || !strings.Contains(string(f.Name()), "url") {
						continue
					}
					seen++
					_, signed := mediaFields[f.FullName()]
					_, exempt := notServingURLFields[f.FullName()]
					switch {
					case signed && exempt:
						t.Errorf("%s is both signed and exempt", f.FullName())
					case !signed && !exempt:
						t.Errorf("%s is a URL field in neither mediaFields nor notServingURLFields: decide whether it carries media", f.FullName())
					}
				}
				walk(m.Messages())
			}
		}
		walk(fd.Messages())
		return true
	})
	if seen == 0 {
		t.Fatal("no dzeroth URL fields registered: the walk saw no generated packages")
	}
	for name := range mediaFields {
		if _, err := protoregistry.GlobalFiles.FindDescriptorByName(name); err != nil {
			t.Errorf("mediaFields names %s, which no registered message has", name)
		}
	}
	for name := range notServingURLFields {
		if _, err := protoregistry.GlobalFiles.FindDescriptorByName(name); err != nil {
			t.Errorf("notServingURLFields names %s, which no registered message has", name)
		}
	}
}

func TestMediaDeliverySignsCommunityAvatars(t *testing.T) {
	const base = "https://storage.googleapis.com/test-media"
	full := base + "/m/1234567890123456789-0123456789abcdef0123456789abcdef.webp"
	thumb := base + "/m/1234567890123456789-0123456789abcdef0123456789abcdef_t.webp"
	d := newMediaDelivery(base, func(_ context.Context, object string, _ time.Duration) (string, error) {
		return "signed:" + object, nil
	})
	handler := d.interceptor().WrapUnary(func(context.Context, connect.AnyRequest) (connect.AnyResponse, error) {
		return connect.NewResponse(&communities.GetCommunityResponse{Community: &communities.Community{AvatarUrl: full, AvatarThumbUrl: thumb}}), nil
	})
	resp, err := handler(context.Background(), connect.NewRequest(&communities.GetCommunityRequest{}))
	if err != nil {
		t.Fatal(err)
	}
	c := resp.Any().(*communities.GetCommunityResponse).Community
	if c.AvatarUrl != "signed:"+strings.TrimPrefix(full, base+"/") || c.AvatarThumbUrl != "signed:"+strings.TrimPrefix(thumb, base+"/") {
		t.Fatalf("community avatar not signed: %q %q", c.AvatarUrl, c.AvatarThumbUrl)
	}
}
