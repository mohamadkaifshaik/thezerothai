package main

import (
	"bytes"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/xuri/excelize/v2"
)

const (
	sheetAccounts     = "Accounts"
	sheetCommunities  = "Communities"
	sheetPosts        = "Posts"
	sheetArticles     = "Articles"
	sheetLists        = "Lists"
	sheetInteractions = "Interactions"
)

var reHandle = regexp.MustCompile(`^[A-Za-z0-9_]{3,15}$`)

// GenerateTemplateWorkbook builds a ready-to-edit .xlsx workbook pre-populated with
// 20 openly operated Dzeroth topic accounts, 5 niche communities, 2 curated lists, sample posts
// (text, poll, community post, scheduled post), a sample long-form article, and sample interactions.
func GenerateTemplateWorkbook() ([]byte, error) {
	f := excelize.NewFile()
	defer f.Close()

	// Rename default Sheet1 to Accounts.
	if err := f.SetSheetName("Sheet1", sheetAccounts); err != nil {
		return nil, fmt.Errorf("rename template sheet: %w", err)
	}
	for _, name := range []string{sheetCommunities, sheetPosts, sheetArticles, sheetLists, sheetInteractions} {
		_, _ = f.NewSheet(name)
	}

	headerStyle, _ := f.NewStyle(&excelize.Style{
		Font:      &excelize.Font{Bold: true, Color: "#FFFFFF"},
		Fill:      excelize.Fill{Type: "pattern", Color: []string{"#1E293B"}, Pattern: 1},
		Alignment: &excelize.Alignment{Vertical: "center"},
	})

	writeSheet := func(sheet string, headers []string, rows [][]any) {
		for i, h := range headers {
			cell, _ := excelize.CoordinatesToCellName(i+1, 1)
			_ = f.SetCellValue(sheet, cell, h)
		}
		lastCol, _ := excelize.ColumnNumberToName(len(headers))
		_ = f.SetCellStyle(sheet, "A1", lastCol+"1", headerStyle)
		for rIdx, row := range rows {
			for cIdx, val := range row {
				cell, _ := excelize.CoordinatesToCellName(cIdx+1, rIdx+2)
				_ = f.SetCellValue(sheet, cell, val)
			}
		}
		_ = f.SetPanes(sheet, &excelize.Panes{Freeze: true, Split: false, YSplit: 1, TopLeftCell: "A2", ActivePane: "bottomLeft"})
	}

	// 1. Accounts (20 openly operated topic accounts run by the Dzeroth team)
	accountHeaders := []string{
		"account_key", "email", "handle", "display_name", "bio", "location",
		"website", "avatar_file", "niche", "enabled", "uid", "status", "last_error",
	}
	accountRows := [][]any{
		{"acc01", "ai.topic@seed.dzeroth.local", "topic_ai", "AI & Tech", "Run by the Dzeroth team. Practical notes on AI engineering, prompts, and shipping tools.", "", "https://dzeroth.com", "", "AI & Tech", "true", "", "", ""},
		{"acc02", "design.topic@seed.dzeroth.local", "topic_design", "Design Craft", "Run by the Dzeroth team. Typography, UI systems, micro-interactions, and calm interfaces.", "", "", "", "Design", "true", "", "", ""},
		{"acc03", "indie.topic@seed.dzeroth.local", "topic_indie", "Indie Builders", "Run by the Dzeroth team. Small web & mobile apps, shipping logs, and solo product lessons.", "", "", "", "Indie Dev", "true", "", "", ""},
		{"acc04", "books.topic@seed.dzeroth.local", "topic_books", "Books & Reading", "Run by the Dzeroth team. Non-fiction, sci-fi picks, and weekend reading threads.", "", "", "", "Books", "true", "", "", ""},
		{"acc05", "fitness.topic@seed.dzeroth.local", "topic_fitness", "Daily Fitness", "Run by the Dzeroth team. Running logs, strength training basics, and practical nutrition.", "", "", "", "Fitness", "true", "", "", ""},
		{"acc06", "cinema.topic@seed.dzeroth.local", "topic_cinema", "Cinema Notes", "Run by the Dzeroth team. World cinema, indie films, and cinematography breakdowns.", "", "", "", "Cinema", "true", "", "", ""},
		{"acc07", "finance.topic@seed.dzeroth.local", "topic_finance", "Finance & Macro", "Run by the Dzeroth team. Personal finance fundamentals, index investing, and unit economics.", "", "", "", "Finance", "true", "", "", ""},
		{"acc08", "photo.topic@seed.dzeroth.local", "topic_photo", "Street & Photo", "Run by the Dzeroth team. Street photography, framing notes, and golden hour light.", "", "", "", "Photography", "true", "", "", ""},
		{"acc09", "systems.topic@seed.dzeroth.local", "topic_systems", "Systems & Go", "Run by the Dzeroth team. Distributed systems, Go, databases, and reliability notes.", "", "", "", "Engineering", "true", "", "", ""},
		{"acc10", "food.topic@seed.dzeroth.local", "topic_food", "Home Kitchen", "Run by the Dzeroth team. Home cooking, filter coffee, and regional recipe notes.", "", "", "", "Food", "true", "", "", ""},
		{"acc11", "gaming.topic@seed.dzeroth.local", "topic_gaming", "Indie Gaming", "Run by the Dzeroth team. Indie games, roguelikes, and game design breakdowns.", "", "", "", "Gaming", "true", "", "", ""},
		{"acc12", "travel.topic@seed.dzeroth.local", "topic_travel", "Slow Travel", "Run by the Dzeroth team. Slow travel guides, mountain trails, and neighborhood cafes.", "", "", "", "Travel", "true", "", "", ""},
		{"acc13", "security.topic@seed.dzeroth.local", "topic_security", "AppSec & Privacy", "Run by the Dzeroth team. Practical application security, privacy tools, and hygiene.", "", "", "", "Security", "true", "", "", ""},
		{"acc14", "music.topic@seed.dzeroth.local", "topic_music", "Music Discovery", "Run by the Dzeroth team. Indie music discovery, synthwave, and live sessions.", "", "", "", "Music", "true", "", "", ""},
		{"acc15", "sports.topic@seed.dzeroth.local", "topic_sports", "Sports Tactics", "Run by the Dzeroth team. Cricket tactics, match threads, and sports analytics.", "", "", "", "Sports", "true", "", "", ""},
		{"acc16", "science.topic@seed.dzeroth.local", "topic_science", "Science & Space", "Run by the Dzeroth team. Spaceflight, astronomy, and clear science explainers.", "", "", "", "Science", "true", "", "", ""},
		{"acc17", "product.topic@seed.dzeroth.local", "topic_product", "Product Craft", "Run by the Dzeroth team. Product strategy, user research, and thoughtful roadmaps.", "", "", "", "Product", "true", "", "", ""},
		{"acc18", "art.topic@seed.dzeroth.local", "topic_art", "Art & Sketch", "Run by the Dzeroth team. Digital illustration, sketchbook prompts, and color palettes.", "", "", "", "Art", "true", "", "", ""},
		{"acc19", "mobility.topic@seed.dzeroth.local", "topic_mobility", "EVs & Mobility", "Run by the Dzeroth team. Electric vehicles, motorcycles, and road-trip routes.", "", "", "", "Mobility", "true", "", "", ""},
		{"acc20", "essays.topic@seed.dzeroth.local", "topic_essays", "Longform Essays", "Run by the Dzeroth team. Long-form essays on technology, culture, and calm communities.", "", "", "", "Essays", "true", "", "", ""},
	}
	writeSheet(sheetAccounts, accountHeaders, accountRows)

	// 2. Communities
	commHeaders := []string{
		"community_key", "name", "description", "rules", "avatar_file", "visibility",
		"owner_key", "moderator_keys", "member_keys", "community_id", "status", "last_error",
	}
	commRows := [][]any{
		{"comm_ai", "AI Builders", "Practical AI engineering, prompts, agents, and shipping real products.", "Be constructive | Share real takeaways, not hype.\nNo spam | Keep promos relevant.", "", "PUBLIC", "acc01", "acc03;acc09", "acc01;acc02;acc03;acc09;acc13;acc17;acc20", "", "", ""},
		{"comm_design", "Design Craft", "UI/UX, typography, visual systems, and critique.", "Kind critique | Critique the work, never the person.", "", "PUBLIC", "acc02", "acc18", "acc02;acc03;acc08;acc17;acc18", "", "", ""},
		{"comm_books", "Weekend Readers", "Book recommendations, highlights, and reading challenges.", "Tag spoilers | Always mark plot spoilers clearly.", "", "PUBLIC", "acc04", "acc20", "acc04;acc06;acc12;acc16;acc20", "", "", ""},
		{"comm_fitness", "Daily Movement", "Running logs, lifting tips, recovery, and consistency.", "Encourage everyone | All fitness levels welcome.", "", "PUBLIC", "acc05", "", "acc05;acc10;acc12;acc15;acc19", "", "", ""},
		{"comm_cinema", "Cinema Club", "Film reviews, cinematography notes, and weekend watchlists.", "Respect tastes | Debate films politely.", "", "PUBLIC", "acc06", "acc14", "acc04;acc06;acc08;acc11;acc14;acc18", "", "", ""},
	}
	writeSheet(sheetCommunities, commHeaders, commRows)

	// 3. Posts
	postHeaders := []string{
		"row_id", "account_key", "community_key", "post_type", "text", "media_files",
		"alt_texts", "poll_choices", "poll_duration_mins", "parent_row_id",
		"scheduled_at", "mode", "post_id", "scheduled_id", "status", "published_at", "last_error",
	}
	postRows := [][]any{
		{"post_001", "acc01", "comm_ai", "text", "Shipping small, testable AI workflows beats giant black-box prompts every single time. What is one workflow you simplified this week? #AI #Engineering", "", "", "", "", "", "", "now", "", "", "", "", ""},
		{"post_002", "acc02", "comm_design", "poll", "When designing a new feed card, what do you polish first?", "", "", "Typography|Spacing|Color contrast|Motion", 1440, "", "", "now", "", "", "", "", ""},
		{"post_003", "acc03", "", "reply", "Totally agree — breaking one huge prompt into 3 tiny steps cut our latency in half.", "", "", "", "", "post_001", "", "now", "", "", "", "", ""},
		{"post_004", "acc09", "", "text", "Reminder: idempotency keys save you from 90% of retry bugs in distributed backends. #GoLang #Backend", "", "", "", "", "", time.Now().Add(30 * time.Minute).UTC().Format(time.RFC3339), "auto_schedule", "", "", "", "", ""},
	}
	writeSheet(sheetPosts, postHeaders, postRows)

	// 4. Articles
	artHeaders := []string{
		"row_id", "account_key", "title", "cover_file", "body_markdown", "caption",
		"scheduled_at", "article_id", "post_id", "status", "published_at", "last_error",
	}
	artRows := [][]any{
		{
			"art_001", "acc20", "Why Calm Communities Win on the Modern Internet", "",
			"# Why Calm Communities Win\n\nMost feeds optimize for noise. The best communities optimize for **signal** and thoughtful replies.\n\n## Three habits that work\n\n- Share what you actually built or tested\n- Ask specific questions\n- Credit the people who helped you\n\n> Small, focused circles create the strongest conversations.",
			"Wrote a short essay on why small niche communities feel so much better than noisy algorithmic feeds.",
			"", "", "", "", "", "",
		},
	}
	writeSheet(sheetArticles, artHeaders, artRows)

	// 5. Lists
	listHeaders := []string{
		"list_key", "owner_key", "name", "description", "is_private", "member_keys",
		"list_id", "status", "last_error",
	}
	listRows := [][]any{
		{"list_builders", "acc01", "Builders & Makers", "Engineers, designers, and indie founders sharing work in progress.", "false", "acc01;acc02;acc03;acc09;acc13;acc17", "", "", ""},
		{"list_culture", "acc20", "Culture & Stories", "Books, cinema, photography, music, and essays.", "false", "acc04;acc06;acc08;acc12;acc14;acc18;acc20", "", "", ""},
	}
	writeSheet(sheetLists, listHeaders, listRows)

	// 6. Interactions
	intHeaders := []string{
		"row_id", "actor_key", "action", "target_key_or_row_id", "poll_choice_index",
		"delay_mins", "status", "executed_at", "last_error",
	}
	intRows := [][]any{
		{"int_001", "acc02", "follow", "acc01", "", 0, "", "", ""},
		{"int_002", "acc03", "follow", "acc01", "", 0, "", "", ""},
		{"int_003", "acc03", "like", "post_001", "", 0, "", "", ""},
		{"int_004", "acc01", "vote_poll", "post_002", 0, 0, "", "", ""},
	}
	writeSheet(sheetInteractions, intHeaders, intRows)

	var buf bytes.Buffer
	if err := f.Write(&buf); err != nil {
		return nil, err
	}
	return buf.Bytes(), nil
}

// ParseWorkbook reads an .xlsx stream into a typed Workbook.
func ParseWorkbook(r io.Reader) (*Workbook, error) {
	f, err := excelize.OpenReader(r)
	if err != nil {
		return nil, fmt.Errorf("open excel workbook: %w", err)
	}
	defer f.Close()

	wb := &Workbook{}

	// Helper to read rows by header name (case-insensitive).
	readSheet := func(name string, fn func(rowNum int, get func(col string) string)) error {
		idx, err := f.GetSheetIndex(name)
		if err != nil || idx < 0 {
			return nil // optional sheet
		}
		rows, err := f.GetRows(name)
		if err != nil {
			return fmt.Errorf("read sheet %s: %w", name, err)
		}
		if len(rows) < 2 {
			return nil
		}
		colMap := map[string]int{}
		for i, h := range rows[0] {
			colMap[strings.ToLower(strings.TrimSpace(h))] = i
		}
		for rIdx := 1; rIdx < len(rows); rIdx++ {
			row := rows[rIdx]
			if isEmptyRow(row) {
				continue
			}
			get := func(col string) string {
				i, ok := colMap[strings.ToLower(col)]
				if !ok || i >= len(row) {
					return ""
				}
				return strings.TrimSpace(row[i])
			}
			fn(rIdx+1, get)
		}
		return nil
	}

	if err := readSheet(sheetAccounts, func(rowNum int, get func(string) string) {
		en := get("enabled")
		enabled := en == "" || strings.EqualFold(en, "true") || en == "1" || strings.EqualFold(en, "yes")
		wb.Accounts = append(wb.Accounts, AccountRow{
			RowNum:      rowNum,
			AccountKey:  get("account_key"),
			Email:       get("email"),
			Handle:      strings.TrimPrefix(get("handle"), "@"),
			DisplayName: get("display_name"),
			Bio:         get("bio"),
			Location:    get("location"),
			Website:     get("website"),
			AvatarFile:  get("avatar_file"),
			Niche:       get("niche"),
			Enabled:     enabled,
			UID:         get("uid"),
			Status:      get("status"),
			LastError:   get("last_error"),
		})
	}); err != nil {
		return nil, err
	}

	if err := readSheet(sheetCommunities, func(rowNum int, get func(string) string) {
		vis := strings.ToUpper(get("visibility"))
		if vis == "" {
			vis = "PUBLIC"
		}
		wb.Communities = append(wb.Communities, CommunityRow{
			RowNum:        rowNum,
			CommunityKey:  get("community_key"),
			Name:          get("name"),
			Description:   get("description"),
			RulesRaw:      get("rules"),
			AvatarFile:    get("avatar_file"),
			Visibility:    vis,
			OwnerKey:      get("owner_key"),
			ModeratorKeys: splitList(get("moderator_keys")),
			MemberKeys:    splitList(get("member_keys")),
			CommunityID:   get("community_id"),
			Status:        get("status"),
			LastError:     get("last_error"),
		})
	}); err != nil {
		return nil, err
	}

	if err := readSheet(sheetPosts, func(rowNum int, get func(string) string) {
		dur, _ := strconv.Atoi(get("poll_duration_mins"))
		pt := strings.ToLower(get("post_type"))
		if pt == "" {
			pt = "text"
		}
		scheduledAt := get("scheduled_at")
		mode := strings.ToLower(get("mode"))
		if mode == "" {
			if scheduledAt != "" {
				mode = "auto_schedule"
			} else {
				mode = "now"
			}
		}
		wb.Posts = append(wb.Posts, PostRow{
			RowNum:           rowNum,
			RowID:            get("row_id"),
			AccountKey:       get("account_key"),
			CommunityKey:     get("community_key"),
			PostType:         pt,
			Text:             get("text"),
			MediaFiles:       splitList(get("media_files")),
			AltTexts:         splitPipe(get("alt_texts")),
			PollChoices:      splitPipe(get("poll_choices")),
			PollDurationMins: clampInt32(dur),
			ParentRowID:      get("parent_row_id"),
			ScheduledAt:      scheduledAt,
			Mode:             mode,
			PostID:           get("post_id"),
			ScheduledID:      get("scheduled_id"),
			Status:           get("status"),
			PublishedAt:      get("published_at"),
			LastError:        get("last_error"),
		})
	}); err != nil {
		return nil, err
	}

	if err := readSheet(sheetArticles, func(rowNum int, get func(string) string) {
		wb.Articles = append(wb.Articles, ArticleRow{
			RowNum:       rowNum,
			RowID:        get("row_id"),
			AccountKey:   get("account_key"),
			Title:        get("title"),
			CoverFile:    get("cover_file"),
			BodyMarkdown: get("body_markdown"),
			Caption:      get("caption"),
			ScheduledAt:  get("scheduled_at"),
			ArticleID:    get("article_id"),
			PostID:       get("post_id"),
			Status:       get("status"),
			PublishedAt:  get("published_at"),
			LastError:    get("last_error"),
		})
	}); err != nil {
		return nil, err
	}

	if err := readSheet(sheetLists, func(rowNum int, get func(string) string) {
		isPriv := strings.EqualFold(get("is_private"), "true") || get("is_private") == "1"
		wb.Lists = append(wb.Lists, ListRow{
			RowNum:      rowNum,
			ListKey:     get("list_key"),
			OwnerKey:    get("owner_key"),
			Name:        get("name"),
			Description: get("description"),
			IsPrivate:   isPriv,
			MemberKeys:  splitList(get("member_keys")),
			ListID:      get("list_id"),
			Status:      get("status"),
			LastError:   get("last_error"),
		})
	}); err != nil {
		return nil, err
	}

	if err := readSheet(sheetInteractions, func(rowNum int, get func(string) string) {
		choice, _ := strconv.Atoi(get("poll_choice_index"))
		delay, _ := strconv.Atoi(get("delay_mins"))
		wb.Interactions = append(wb.Interactions, InteractionRow{
			RowNum:          rowNum,
			RowID:           get("row_id"),
			ActorKey:        get("actor_key"),
			Action:          strings.ToLower(get("action")),
			TargetKeyOrID:   get("target_key_or_row_id"),
			PollChoiceIndex: clampInt32(choice),
			DelayMins:       delay,
			Status:          get("status"),
			ExecutedAt:      get("executed_at"),
			LastError:       get("last_error"),
		})
	}); err != nil {
		return nil, err
	}

	return wb, nil
}

// ValidateWorkbook runs strict pre-flight checks matching Dzeroth's proto rules.
func ValidateWorkbook(wb *Workbook, mediaRootDir string) []ValidationIssue {
	var issues []ValidationIssue
	add := func(sheet string, row int, field, severity, msg string) {
		issues = append(issues, ValidationIssue{Sheet: sheet, RowNum: row, Field: field, Severity: severity, Message: msg})
	}

	accountKeys := map[string]bool{}
	handles := map[string]bool{}
	emails := map[string]bool{}
	for _, a := range wb.Accounts {
		if a.AccountKey == "" {
			add(sheetAccounts, a.RowNum, "account_key", "error", "account_key is required")
		} else if accountKeys[a.AccountKey] {
			add(sheetAccounts, a.RowNum, "account_key", "error", "duplicate account_key "+a.AccountKey)
		} else {
			accountKeys[a.AccountKey] = true
		}
		if a.Email == "" || !strings.Contains(a.Email, "@") {
			add(sheetAccounts, a.RowNum, "email", "error", "valid email is required")
		} else {
			low := strings.ToLower(a.Email)
			if emails[low] {
				add(sheetAccounts, a.RowNum, "email", "error", "duplicate email "+a.Email)
			}
			emails[low] = true
		}
		if !reHandle.MatchString(a.Handle) {
			add(sheetAccounts, a.RowNum, "handle", "error", "handle must be 3-15 chars of [A-Za-z0-9_]")
		} else {
			low := strings.ToLower(a.Handle)
			if handles[low] {
				add(sheetAccounts, a.RowNum, "handle", "error", "duplicate handle "+a.Handle)
			}
			handles[low] = true
		}
		if n := utf8.RuneCountInString(a.DisplayName); n < 1 || n > 50 {
			add(sheetAccounts, a.RowNum, "display_name", "error", "display_name must be 1-50 chars")
		}
		if utf8.RuneCountInString(a.Bio) > 160 {
			add(sheetAccounts, a.RowNum, "bio", "error", "bio exceeds 160 chars")
		}
		if a.AvatarFile != "" {
			if msg := checkMediaFile(mediaRootDir, a.AvatarFile); msg != "" {
				add(sheetAccounts, a.RowNum, "avatar_file", "error", "avatar: "+msg)
			}
		}
	}

	commKeys := map[string]bool{}
	for _, c := range wb.Communities {
		if c.CommunityKey == "" {
			add(sheetCommunities, c.RowNum, "community_key", "error", "community_key is required")
		} else {
			commKeys[c.CommunityKey] = true
		}
		if n := utf8.RuneCountInString(c.Name); n < 1 || n > 30 {
			add(sheetCommunities, c.RowNum, "name", "error", "community name must be 1-30 chars")
		}
		if utf8.RuneCountInString(c.Description) > 160 {
			add(sheetCommunities, c.RowNum, "description", "error", "description exceeds 160 chars")
		}
		if c.OwnerKey == "" || (len(accountKeys) > 0 && !accountKeys[c.OwnerKey]) {
			add(sheetCommunities, c.RowNum, "owner_key", "error", "unknown owner_key "+c.OwnerKey)
		}
		if c.AvatarFile != "" {
			if msg := checkMediaFile(mediaRootDir, c.AvatarFile); msg != "" {
				add(sheetCommunities, c.RowNum, "avatar_file", "error", "community avatar: "+msg)
			}
		}
	}

	postKeys := map[string]bool{}
	for _, p := range wb.Posts {
		// row_id seeds the idempotency keys, so a repeated row_id would silently get the first row's result.
		if p.RowID == "" {
			add(sheetPosts, p.RowNum, "row_id", "error", "row_id is required")
		} else if postKeys[p.RowID] {
			add(sheetPosts, p.RowNum, "row_id", "error", "duplicate row_id "+p.RowID)
		} else {
			postKeys[p.RowID] = true
		}
		if p.AccountKey == "" || (len(accountKeys) > 0 && !accountKeys[p.AccountKey]) {
			add(sheetPosts, p.RowNum, "account_key", "error", "unknown account_key "+p.AccountKey)
		}
		if p.CommunityKey != "" && len(commKeys) > 0 && !commKeys[p.CommunityKey] {
			add(sheetPosts, p.RowNum, "community_key", "warning", "community_key not in Communities tab (must already exist in vault)")
		}
		if utf8.RuneCountInString(p.Text) > 280 {
			add(sheetPosts, p.RowNum, "text", "error", fmt.Sprintf("post text is %d chars (max 280)", utf8.RuneCountInString(p.Text)))
		}
		if p.Text == "" && len(p.MediaFiles) == 0 {
			add(sheetPosts, p.RowNum, "text", "error", "post needs text or at least one media file")
		}
		if p.PostType == "poll" {
			if len(p.PollChoices) < 2 || len(p.PollChoices) > 4 {
				add(sheetPosts, p.RowNum, "poll_choices", "error", "poll requires 2-4 choices separated by |")
			}
			for _, ch := range p.PollChoices {
				if n := utf8.RuneCountInString(ch); n < 1 || n > 25 {
					add(sheetPosts, p.RowNum, "poll_choices", "error", "each poll choice must be 1-25 chars")
				}
			}
		}
		for _, mf := range p.MediaFiles {
			if msg := checkMediaFile(mediaRootDir, mf); msg != "" {
				add(sheetPosts, p.RowNum, "media_files", "error", "media file: "+msg)
			}
		}
		if p.ScheduledAt != "" {
			if _, err := parseScheduleTime(p.ScheduledAt); err != nil {
				add(sheetPosts, p.RowNum, "scheduled_at", "error", "invalid timestamp (use YYYY-MM-DD HH:MM or RFC3339)")
			}
		}
	}

	articleKeys := map[string]bool{}
	for _, a := range wb.Articles {
		if a.RowID == "" {
			add(sheetArticles, a.RowNum, "row_id", "error", "row_id is required")
		} else if articleKeys[a.RowID] || postKeys[a.RowID] {
			// Articles share the vault's post-ID map with Posts, so their row_ids must not collide either.
			add(sheetArticles, a.RowNum, "row_id", "error", "duplicate row_id "+a.RowID)
		} else {
			articleKeys[a.RowID] = true
		}
		if a.AccountKey == "" || (len(accountKeys) > 0 && !accountKeys[a.AccountKey]) {
			add(sheetArticles, a.RowNum, "account_key", "error", "unknown account_key "+a.AccountKey)
		}
		if n := utf8.RuneCountInString(a.Title); n < 1 || n > 100 {
			add(sheetArticles, a.RowNum, "title", "error", "article title must be 1-100 chars")
		}
		if strings.TrimSpace(a.BodyMarkdown) == "" {
			add(sheetArticles, a.RowNum, "body_markdown", "error", "body_markdown is required")
		}
		if a.CoverFile != "" {
			if msg := checkMediaFile(mediaRootDir, a.CoverFile); msg != "" {
				add(sheetArticles, a.RowNum, "cover_file", "error", "cover: "+msg)
			}
		}
	}

	for _, l := range wb.Lists {
		if l.ListKey == "" {
			add(sheetLists, l.RowNum, "list_key", "error", "list_key is required")
		}
		if n := utf8.RuneCountInString(l.Name); n < 1 || n > 25 {
			add(sheetLists, l.RowNum, "name", "error", "list name must be 1-25 chars")
		}
		if utf8.RuneCountInString(l.Description) > 100 {
			add(sheetLists, l.RowNum, "description", "error", "list description exceeds 100 chars")
		}
	}

	interactionKeys := map[string]bool{}
	for _, in := range wb.Interactions {
		if in.RowID == "" {
			add(sheetInteractions, in.RowNum, "row_id", "error", "row_id is required")
		} else if interactionKeys[in.RowID] {
			add(sheetInteractions, in.RowNum, "row_id", "error", "duplicate row_id "+in.RowID)
		} else {
			interactionKeys[in.RowID] = true
		}
		switch in.Action {
		case "follow", "like", "repost", "vote_poll", "join_community":
		default:
			add(sheetInteractions, in.RowNum, "action", "error", "unknown action "+in.Action)
		}
		if (in.Action == "like" || in.Action == "repost" || in.Action == "vote_poll") &&
			len(postKeys) > 0 && !postKeys[in.TargetKeyOrID] && len(in.TargetKeyOrID) != 19 {
			add(sheetInteractions, in.RowNum, "target_key_or_row_id", "warning", "target is not in Posts tab (must be an existing post_id)")
		}
	}

	return issues
}

// WriteBackWorkbook updates an existing .xlsx byte buffer with synced IDs, statuses, and errors.
func WriteBackWorkbook(origBytes []byte, wb *Workbook) ([]byte, error) {
	f, err := excelize.OpenReader(bytes.NewReader(origBytes))
	if err != nil {
		return nil, err
	}
	defer f.Close()

	setCols := func(sheet string, rowNum int, vals map[string]string) {
		rows, err := f.GetRows(sheet)
		if err != nil || len(rows) == 0 {
			return
		}
		colMap := map[string]int{}
		for i, h := range rows[0] {
			colMap[strings.ToLower(strings.TrimSpace(h))] = i + 1
		}
		for k, v := range vals {
			if col, ok := colMap[strings.ToLower(k)]; ok {
				cell, _ := excelize.CoordinatesToCellName(col, rowNum)
				_ = f.SetCellValue(sheet, cell, v)
			}
		}
	}

	for _, a := range wb.Accounts {
		setCols(sheetAccounts, a.RowNum, map[string]string{
			"uid": a.UID, "status": a.Status, "last_error": a.LastError,
		})
	}
	for _, c := range wb.Communities {
		setCols(sheetCommunities, c.RowNum, map[string]string{
			"community_id": c.CommunityID, "status": c.Status, "last_error": c.LastError,
		})
	}
	for _, p := range wb.Posts {
		setCols(sheetPosts, p.RowNum, map[string]string{
			"post_id": p.PostID, "scheduled_id": p.ScheduledID, "status": p.Status,
			"published_at": p.PublishedAt, "last_error": p.LastError,
		})
	}
	for _, a := range wb.Articles {
		setCols(sheetArticles, a.RowNum, map[string]string{
			"article_id": a.ArticleID, "post_id": a.PostID, "status": a.Status,
			"published_at": a.PublishedAt, "last_error": a.LastError,
		})
	}
	for _, l := range wb.Lists {
		setCols(sheetLists, l.RowNum, map[string]string{
			"list_id": l.ListID, "status": l.Status, "last_error": l.LastError,
		})
	}
	for _, in := range wb.Interactions {
		setCols(sheetInteractions, in.RowNum, map[string]string{
			"status": in.Status, "executed_at": in.ExecutedAt, "last_error": in.LastError,
		})
	}

	var out bytes.Buffer
	if err := f.Write(&out); err != nil {
		return nil, err
	}
	return out.Bytes(), nil
}

// resolveMediaPath is the local file a workbook cell names, inside the media folder root. A relative path is taken from
// root; an absolute one must already be inside it. A path that leaves root (".." or a symlink out of it) is refused, so a
// workbook from someone else cannot make Seed Studio read and upload any file on this machine. With no media folder set,
// no local file is read.
func resolveMediaPath(root, p string) (string, error) {
	p = strings.TrimSpace(p)
	root = strings.TrimSpace(root)
	if p == "" {
		return "", fmt.Errorf("empty file path")
	}
	if root == "" {
		return "", fmt.Errorf("set the media folder before using local file %q", p)
	}
	absRoot, err := filepath.Abs(root)
	if err != nil {
		return "", fmt.Errorf("media folder %q: %w", root, err)
	}
	full := p
	if !filepath.IsAbs(full) {
		// On Windows filepath.IsAbs("/etc/passwd") and filepath.IsAbs(`\foo`) are false because they lack a drive
		// letter; reject root-relative paths explicitly so traversal checks behave the same on every OS.
		if strings.HasPrefix(full, "/") || strings.HasPrefix(full, `\`) {
			return "", fmt.Errorf("%q is outside the media folder %s", p, root)
		}
		full = filepath.Join(absRoot, full)
	}
	full = filepath.Clean(full)
	if !withinDir(realPath(absRoot), realPath(full)) {
		return "", fmt.Errorf("%q is outside the media folder %s", p, root)
	}
	return full, nil
}

// realPath is p with its symlinks resolved, or p itself when it cannot be (a missing file is reported by the reader).
func realPath(p string) string {
	if r, err := filepath.EvalSymlinks(p); err == nil {
		return r
	}
	return p
}

// withinDir reports whether path is dir or inside it (both absolute and clean).
func withinDir(dir, path string) bool {
	rel, err := filepath.Rel(dir, path)
	return err == nil && !filepath.IsAbs(rel) && rel != ".." && !strings.HasPrefix(rel, ".."+string(filepath.Separator))
}

// checkMediaFile is the validation of one local file cell: "" when it resolves inside the media folder and exists,
// otherwise the reason.
func checkMediaFile(root, p string) string {
	full, err := resolveMediaPath(root, p)
	if err != nil {
		return err.Error()
	}
	if _, err := os.Stat(full); err != nil {
		return "file not found: " + p
	}
	return ""
}

func isEmptyRow(row []string) bool {
	for _, c := range row {
		if strings.TrimSpace(c) != "" {
			return false
		}
	}
	return true
}

func splitList(s string) []string {
	if strings.TrimSpace(s) == "" {
		return nil
	}
	parts := strings.FieldsFunc(s, func(r rune) bool { return r == ';' || r == ',' })
	var out []string
	for _, p := range parts {
		if t := strings.TrimSpace(p); t != "" {
			out = append(out, t)
		}
	}
	return out
}

func splitPipe(s string) []string {
	if strings.TrimSpace(s) == "" {
		return nil
	}
	parts := strings.Split(s, "|")
	var out []string
	for _, p := range parts {
		if t := strings.TrimSpace(p); t != "" {
			out = append(out, t)
		}
	}
	return out
}

// parseScheduleTime reads a schedule time from the workbook or the dashboard. RFC3339 carries its own zone; the
// zone-less layouts are what the founder types in Excel, so they are read in the machine's local time zone (time.Parse
// would read them as UTC and shift every post by the local offset).
func parseScheduleTime(s string) (time.Time, error) {
	s = strings.TrimSpace(s)
	if t, err := time.Parse(time.RFC3339, s); err == nil {
		return t.UTC(), nil
	}
	localLayouts := []string{
		"2006-01-02 15:04:05",
		"2006-01-02 15:04",
		"2006-01-02T15:04:05",
		"2006-01-02T15:04",
	}
	for _, layout := range localLayouts {
		if t, err := time.ParseInLocation(layout, s, time.Local); err == nil {
			return t.UTC(), nil
		}
	}
	return time.Time{}, fmt.Errorf("unrecognized time format %q", s)
}
