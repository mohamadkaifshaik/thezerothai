package apiserver

import (
	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/config"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ratelimit"
)

// sharedInterceptorCaps are the interceptor daily caps (by limit name) that RATE_LIMIT_SHARED_DAILY_CAPS also counts
// across instances: the ones an attacker gains from by spreading calls over instances or cycling them, because each
// call costs other users or money. messages_daily bounds DM spam, keys_claims_daily the one-time key packages a caller
// can drain from others, beacons_created_daily the plan invitations (notifications) an account can fan out.
//
// The service-side caps wired with sharedCapsCounter (Build, media_wiring.go) complete the set: the Vision-units cap
// (media_vision_units_daily, money), the new-account tier of messages_daily, keys_claims_per_target_daily, and
// community_posts_per_community_daily. Reports and new DM conversations were already shared (quotas/{uid}), and so is
// follow_churn (followChurn). The per-minute token buckets stay in memory: a shared bucket would cost a Firestore write
// on every RPC, and a daily cap is the bound that matters against a patient attacker.
var sharedInterceptorCaps = map[string]bool{
	"messages_daily":        true,
	keysClaimsDailyName:     true,
	"beacons_created_daily": true,
	// account_exports_daily: each export reads the caller's whole data set (accounts audit P2-9).
	accountExportsDailyName: true,
	// impressions_daily: one call reads and writes up to 50 posts, so per instance it lets one account cost six times
	// the cap. The counter adds about 3 operations to a call of up to 150.
	"impressions_daily": true,
	// video_captions_daily: each call is up to 55 seconds of paid speech recognition.
	videoCaptionsDailyName: true,
}

// videoCaptionsPerDay is how many caption segments (55 seconds at most each) an account may have recognised a day: about
// an hour of video. The minute bucket alone would allow a whole day of paid audio.
const (
	videoCaptionsDailyName = "video_captions_daily"
	videoCaptionsPerDay    = 60
)

// sharedCapsCounter is the shared daily counter when RATE_LIMIT_SHARED_DAILY_CAPS is on, else nil (every cap stays in
// memory, exactly as before). It returns the interface's nil, never a typed nil.
func sharedCapsCounter(cfg config.Config, fs *firestore.Client) ratelimit.SharedCounter {
	if !cfg.RateLimit.SharedDailyCaps || fs == nil {
		return nil
	}
	return ratelimit.NewFirestoreCounter(fs)
}

// shareInterceptorCaps backs the sharedInterceptorCaps entries of rl with c, under their limit names. A cap that several
// procedures share (one *DailyCap) is backed once. A nil c changes nothing.
func shareInterceptorCaps(rl ratelimit.Config, c ratelimit.SharedCounter) {
	if c == nil {
		return
	}
	for _, named := range rl.DailyCaps {
		if named.Cap != nil && sharedInterceptorCaps[named.Name] && !named.Cap.Shared() {
			named.Cap.WithShared(c, named.Name)
		}
	}
}
