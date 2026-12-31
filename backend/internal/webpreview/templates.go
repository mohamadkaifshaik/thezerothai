package webpreview

import (
	"embed"
	"html/template"
)

//go:embed templates/*.html
var templateFS embed.FS

type pageData struct {
	Kind        string // "plan", "post", "community", "rankings", "creator_rank", "article", "profile", "not_found"
	Meta        PageMeta
	Plan        *PlanPreview
	Post        *PostPreview
	Leaderboard *LeaderboardPreview
	CreatorRank *CreatorRankPreview
	Community   *CommunityPreview
	Article     *ArticlePreview
	Profile     *ProfilePreview
	RetryPath   string // set with Kind "not_found" when the page exists for all we know but could not be read
}

var pageTemplates = template.Must(template.New("layout").Funcs(template.FuncMap{
	"activityLabel":      activityLabel,
	"activityEmoji":      activityEmoji,
	"statusLabel":        statusLabel,
	"costLabel":          costLabel,
	"chatPrefLabel":      chatPrefLabel,
	"scopeLabel":         scopeLabel,
	"windowLabel":        windowLabel,
	"categoryTitle":      categoryTitle,
	"formatISTTime":      formatISTTime,
	"formatISTDateShort": formatISTDateShort,
	"formatISTMonth":     formatISTMonth,
	"compact":            formatCompactCount,
	"countOf":            formatCountOf,
	"deref": func(p *int64) int64 {
		if p == nil {
			return 0
		}
		return *p
	},
	"abs32": func(n int32) int32 {
		if n < 0 {
			return -n
		}
		return n
	},
}).ParseFS(templateFS, "templates/*.html"))
