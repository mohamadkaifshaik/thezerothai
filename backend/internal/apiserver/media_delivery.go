package apiserver

import (
	"context"
	"errors"
	"log/slog"
	"regexp"
	"strings"
	"sync"
	"time"

	"connectrpc.com/connect"
	"golang.org/x/sync/singleflight"
	"google.golang.org/protobuf/proto"
	"google.golang.org/protobuf/reflect/protoreflect"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/cache"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/mw"
)

// Only server-resolved attachment fields may mint a capability. Text, links in
// article bodies, request messages and upload/download URLs never enter the signer.
var mediaFields = map[protoreflect.FullName]bool{
	"dzeroth.common.v1.MediaRef.url":                    true,
	"dzeroth.common.v1.MediaRef.thumb_url":              true,
	"dzeroth.common.v1.AuthorSnapshot.avatar_url":       true,
	"dzeroth.identity.v1.Profile.avatar_url":            true,
	"dzeroth.identity.v1.Profile.avatar_thumb_url":      true,
	"dzeroth.communities.v1.Community.avatar_url":       true,
	"dzeroth.communities.v1.Community.avatar_thumb_url": true,
	"dzeroth.messaging.v1.Group.avatar_url":             true,
	"dzeroth.messaging.v1.Group.avatar_thumb_url":       true,
	"dzeroth.articles.v1.Article.cover_url":             true,
	"dzeroth.posts.v1.ArticlePreview.cover_url":         true,
	"dzeroth.identity.v1.CreatorTopPost.thumb_url":      true,
}

// servingName matches the published object names media writes: m/<19-digit id>[-<32 hex>][_t].<ext>, where <ext> is
// exactly what media's extension() produces (jpg, webp, gif, mp4; media audit M-18).
var servingName = regexp.MustCompile(`^m/[0-9]{19}(-[0-9a-f]{32})?(_t)?\.(jpg|webp|gif|mp4)$`)

type mediaDelivery struct {
	prefix string
	sign   func(context.Context, string, time.Duration) (string, error)
	cache  *cache.LRU[string, string]
	sf     singleflight.Group
	log    *slog.Logger
}

const (
	// mediaSignedURLTTL is how long one signed read stays valid. A URL is reused from the cache for at most
	// mediaSignedCacheTTL, so every URL a client receives has at least mediaSignedURLTTL - mediaSignedCacheTTL
	// (30 minutes) left: enough to finish a long video started late, and never less than the object's browser
	// max-age (media.servingCacheControl, 30 minutes).
	mediaSignedURLTTL   = 60 * time.Minute
	mediaSignedCacheTTL = 30 * time.Minute
	// mediaSignedMinRemaining is the shortest life a delivered URL may have left.
	mediaSignedMinRemaining = 30 * time.Minute
	// mediaSignCacheSize is the per-instance count of signed URLs kept (about 1 KiB each). A cold feed page signs
	// 100-200 references, so 8192 keeps a few dozen viewers' worth of pages warm and saves the signBlob round trips.
	mediaSignCacheSize = 8192
	// mediaSignConcurrency bounds the signBlob calls one response makes at once. 16 (was 8, audit P2): a cold feed page of
	// 100-200 references took 13-25 rounds of one signBlob round trip each on a new instance; IAM's per-project quota
	// (60,000 a minute) leaves ample room. MediaDeliveryCold100 measures it.
	mediaSignConcurrency = 16
	// fieldMediaSignFailed is the request-log field counting references blanked because they could not be signed.
	fieldMediaSignFailed = "media_sign_failed"
)

func newMediaDelivery(base string, sign func(context.Context, string, time.Duration) (string, error), logs ...*slog.Logger) *mediaDelivery {
	var log *slog.Logger
	if len(logs) > 0 {
		log = logs[0]
	}
	if log == nil {
		log = slog.Default()
	}
	return &mediaDelivery{prefix: strings.TrimRight(base, "/") + "/", sign: sign, cache: cache.New[string, string](mediaSignCacheSize, mediaSignedCacheTTL), log: log}
}

func walkMedia(m protoreflect.Message, visit func(protoreflect.Message, protoreflect.FieldDescriptor, string)) {
	m.Range(func(f protoreflect.FieldDescriptor, v protoreflect.Value) bool {
		switch {
		case mediaFields[f.FullName()]:
			visit(m, f, v.String())
		case f.Message() != nil && !f.IsMap():
			if f.IsList() {
				for i := 0; i < v.List().Len(); i++ {
					walkMedia(v.List().Get(i).Message(), visit)
				}
			} else {
				walkMedia(v.Message(), visit)
			}
		}
		return true
	})
}

// Preserve Connect metadata and hand the wire encoder a detached protobuf.
type signedMediaResponse struct {
	connect.AnyResponse
	message proto.Message
}

func (r *signedMediaResponse) Any() any { return r.message }

func (d *mediaDelivery) interceptor() connect.UnaryInterceptorFunc {
	return func(next connect.UnaryFunc) connect.UnaryFunc {
		return func(ctx context.Context, req connect.AnyRequest) (connect.AnyResponse, error) {
			resp, err := next(ctx, req)
			if err != nil || resp == nil {
				return resp, err
			}
			msg, ok := resp.Any().(proto.Message)
			if !ok {
				return nil, errors.New("invalid media response")
			}
			urls := map[string]string{}
			walkMedia(msg.ProtoReflect(), func(_ protoreflect.Message, _ protoreflect.FieldDescriptor, raw string) {
				if name, found := strings.CutPrefix(raw, d.prefix); found && servingName.MatchString(name) {
					urls[raw] = ""
				}
			})
			if len(urls) == 0 {
				return resp, nil
			}
			// Each reference is signed on its own: one that cannot be signed (an IAM signBlob error or timeout) is
			// blanked, and the rest of the response still goes out. Failing the whole RPC turned one bad avatar into an
			// empty feed; a blank field is what clients already render as a placeholder.
			var (
				mu     sync.Mutex
				wg     sync.WaitGroup
				failed int
			)
			refs := make([]string, 0, len(urls))
			for raw := range urls {
				refs = append(refs, raw)
			}
			sem := make(chan struct{}, mediaSignConcurrency)
			for _, raw := range refs {
				raw := raw
				wg.Add(1)
				sem <- struct{}{}
				go func() {
					defer func() { <-sem; wg.Done() }()
					signErr := mw.RecoverGo(ctx, d.log, "media_delivery/sign", func() error {
						name := strings.TrimPrefix(raw, d.prefix)
						signed, ok := d.cache.Get(name)
						if !ok {
							v, err, _ := d.sf.Do(name, func() (any, error) {
								if cached, hit := d.cache.Get(name); hit {
									return cached, nil
								}
								signCtx, cancel := context.WithTimeout(context.WithoutCancel(ctx), 10*time.Second)
								defer cancel()
								s, serr := d.sign(signCtx, name, mediaSignedURLTTL)
								if serr != nil {
									return "", serr
								}
								d.cache.Set(name, s)
								return s, nil
							})
							if err != nil {
								d.log.WarnContext(ctx, "media_delivery_sign_failed", "error", logger.ScrubErr(err).Error())
								return err
							}
							signed = v.(string)
						}
						mu.Lock()
						urls[raw] = signed
						mu.Unlock()
						return nil
					})()
					if signErr != nil {
						mu.Lock()
						failed++
						mu.Unlock()
					}
				}()
			}
			wg.Wait()
			if failed > 0 {
				logger.SetRequestField(ctx, fieldMediaSignFailed, failed)
			}
			// Responses can reference cached submessages. Detach them before replacing stable object references.
			copy := proto.Clone(msg)
			walkMedia(copy.ProtoReflect(), func(m protoreflect.Message, f protoreflect.FieldDescriptor, raw string) {
				if signed, ok := urls[raw]; ok {
					m.Set(f, protoreflect.ValueOfString(signed)) // "" when signing failed: never the unsigned reference
				}
			})
			resp.Header().Set("Cache-Control", "private, no-store")
			return &signedMediaResponse{resp, copy}, nil
		}
	}
}
