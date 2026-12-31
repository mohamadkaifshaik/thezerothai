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
	"golang.org/x/sync/errgroup"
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
	budget time.Duration // mediaSignBudget; tests shorten it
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
	// mediaSignBudget is the most time one response waits for its signatures, all of them together. A cold page of 200
	// references needs well under a second; past the budget IAM is in trouble, and the page goes out with what is signed.
	mediaSignBudget = 5 * time.Second
	// mediaSignCallTimeout bounds one signBlob. It runs on past the response that started it, so the next one finds the
	// URL in the cache.
	mediaSignCallTimeout = 10 * time.Second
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
	return &mediaDelivery{prefix: strings.TrimRight(base, "/") + "/", sign: sign, cache: cache.New[string, string](mediaSignCacheSize, mediaSignedCacheTTL), log: log, budget: mediaSignBudget}
}

// signed returns the signed URL of a serving object: from the cache, or from one signBlob that concurrent callers share.
// It waits no longer than ctx.
func (d *mediaDelivery) signed(ctx context.Context, name string) (string, error) {
	if u, ok := d.cache.Get(name); ok {
		return u, nil
	}
	if err := ctx.Err(); err != nil {
		return "", err
	}
	res := d.sf.DoChan(name, func() (any, error) {
		if u, ok := d.cache.Get(name); ok {
			return u, nil
		}
		// Detached: the callers that share this signature must not lose it when the first of them gives up.
		sctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), mediaSignCallTimeout)
		defer cancel()
		var u string
		err := mw.RecoverGo(sctx, d.log, "media_delivery/sign", func() (err error) {
			u, err = d.sign(sctx, name, mediaSignedURLTTL)
			return err
		})()
		if err != nil {
			d.log.WarnContext(sctx, "media_delivery_sign_failed", "error", logger.ScrubErr(err).Error())
			return "", err
		}
		d.cache.Set(name, u)
		return u, nil
	})
	select {
	case <-ctx.Done():
		return "", ctx.Err()
	case r := <-res:
		u, _ := r.Val.(string)
		return u, r.Err
	}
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
			// Each reference is signed on its own: one that cannot be signed in time (an IAM signBlob error or timeout) is
			// blanked, and the rest of the response still goes out. Failing the whole RPC turned one bad avatar into an
			// empty feed; a blank field is what clients already render as a placeholder.
			signCtx, cancel := context.WithTimeout(ctx, d.budget)
			defer cancel()
			var (
				mu     sync.Mutex
				failed int
				g      errgroup.Group
			)
			g.SetLimit(mediaSignConcurrency)
			refs := make([]string, 0, len(urls))
			for raw := range urls {
				refs = append(refs, raw)
			}
			for _, raw := range refs {
				g.Go(func() error {
					signed, err := d.signed(signCtx, strings.TrimPrefix(raw, d.prefix))
					mu.Lock()
					defer mu.Unlock()
					if err != nil {
						failed++
						return nil
					}
					urls[raw] = signed
					return nil
				})
			}
			_ = g.Wait()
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
