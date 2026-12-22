package main

import (
	"encoding/json"
	"fmt"
	"regexp"
	"strings"
)

type articleTextRun struct {
	Text  string   `json:"text"`
	Marks []string `json:"marks"`
	Link  string   `json:"link,omitempty"`
}

type articleBlock struct {
	Kind    string           `json:"kind"`
	Runs    []articleTextRun `json:"runs"`
	MediaID string           `json:"mediaId,omitempty"`
	AltText string           `json:"altText,omitempty"`
	Caption string           `json:"caption,omitempty"`
}

var (
	reOrderedList = regexp.MustCompile(`^\d+\.\s+(.*)$`)
	reImageLine   = regexp.MustCompile(`^!\[([^\]]*)\]\(([^)\s]+)(?:\s+"([^"]*)")?\)$`)
	reInlineToken = regexp.MustCompile(`(\[([^\]]+)\]\((https?://[^)\s]+)\)|\*\*([^*]+)\*\*|\*([^*]+)\*|~~([^~]+)~~|` + "`([^`]+)`" + `)`)
)

// ImageUploadFunc uploads a local image path (or returns an already-valid media ID) for an article inline image.
type ImageUploadFunc func(localPath string) (mediaID string, err error)

// MarkdownToArticleBodyJSON converts Markdown into Dzeroth's validated article body_json format
// (matching backend/internal/articles/content.go).
func MarkdownToArticleBodyJSON(md string, uploadImage ImageUploadFunc) (string, error) {
	md = strings.ReplaceAll(md, "\r\n", "\n")
	md = strings.ReplaceAll(md, "\r", "\n")
	lines := strings.Split(md, "\n")

	var blocks []articleBlock
	var paraLines []string
	inCode := false
	var codeLines []string

	flushPara := func() {
		if len(paraLines) == 0 {
			return
		}
		joined := strings.TrimSpace(strings.Join(paraLines, " "))
		paraLines = nil
		if joined == "" {
			return
		}
		blocks = append(blocks, articleBlock{
			Kind: "paragraph",
			Runs: parseInlineRuns(joined),
		})
	}

	for _, rawLine := range lines {
		line := strings.TrimRight(rawLine, " \t")
		trimmed := strings.TrimSpace(line)

		if strings.HasPrefix(trimmed, "```") {
			flushPara()
			if inCode {
				blocks = append(blocks, articleBlock{
					Kind: "code",
					Runs: []articleTextRun{{Text: strings.Join(codeLines, "\n"), Marks: []string{}}},
				})
				codeLines = nil
				inCode = false
			} else {
				inCode = true
			}
			continue
		}
		if inCode {
			codeLines = append(codeLines, line)
			continue
		}

		if trimmed == "" {
			flushPara()
			continue
		}

		if trimmed == "---" || trimmed == "***" || trimmed == "___" {
			flushPara()
			blocks = append(blocks, articleBlock{Kind: "divider"})
			continue
		}

		if m := reImageLine.FindStringSubmatch(trimmed); m != nil {
			flushPara()
			alt := strings.TrimSpace(m[1])
			src := strings.TrimSpace(m[2])
			caption := strings.TrimSpace(m[3])
			if uploadImage == nil {
				return "", fmt.Errorf("inline image %q requires media upload callback", src)
			}
			mediaID, err := uploadImage(src)
			if err != nil {
				return "", fmt.Errorf("upload inline image %q: %w", src, err)
			}
			if alt == "" {
				alt = "Article image"
			}
			blocks = append(blocks, articleBlock{
				Kind:    "image",
				MediaID: mediaID,
				AltText: alt,
				Caption: caption,
			})
			continue
		}

		if strings.HasPrefix(trimmed, "## ") {
			flushPara()
			blocks = append(blocks, articleBlock{
				Kind: "heading2",
				Runs: parseInlineRuns(strings.TrimSpace(strings.TrimPrefix(trimmed, "## "))),
			})
			continue
		}
		if strings.HasPrefix(trimmed, "# ") {
			flushPara()
			blocks = append(blocks, articleBlock{
				Kind: "heading1",
				Runs: parseInlineRuns(strings.TrimSpace(strings.TrimPrefix(trimmed, "# "))),
			})
			continue
		}
		if strings.HasPrefix(trimmed, "> ") {
			flushPara()
			blocks = append(blocks, articleBlock{
				Kind: "quote",
				Runs: parseInlineRuns(strings.TrimSpace(strings.TrimPrefix(trimmed, "> "))),
			})
			continue
		}
		if strings.HasPrefix(trimmed, "- ") || strings.HasPrefix(trimmed, "* ") {
			flushPara()
			blocks = append(blocks, articleBlock{
				Kind: "bulletedListItem",
				Runs: parseInlineRuns(strings.TrimSpace(trimmed[2:])),
			})
			continue
		}
		if m := reOrderedList.FindStringSubmatch(trimmed); m != nil {
			flushPara()
			blocks = append(blocks, articleBlock{
				Kind: "numberedListItem",
				Runs: parseInlineRuns(strings.TrimSpace(m[1])),
			})
			continue
		}

		paraLines = append(paraLines, trimmed)
	}
	flushPara()
	if inCode && len(codeLines) > 0 {
		blocks = append(blocks, articleBlock{
			Kind: "code",
			Runs: []articleTextRun{{Text: strings.Join(codeLines, "\n"), Marks: []string{}}},
		})
	}
	if len(blocks) == 0 {
		return "", fmt.Errorf("article body is empty")
	}
	raw, err := json.Marshal(blocks)
	if err != nil {
		return "", err
	}
	return string(raw), nil
}

func parseInlineRuns(text string) []articleTextRun {
	matches := reInlineToken.FindAllStringSubmatchIndex(text, -1)
	if len(matches) == 0 {
		return []articleTextRun{{Text: text, Marks: []string{}}}
	}
	var runs []articleTextRun
	pos := 0
	for _, idx := range matches {
		if idx[0] > pos {
			runs = append(runs, articleTextRun{Text: text[pos:idx[0]], Marks: []string{}})
		}
		switch {
		case idx[4] >= 0 && idx[6] >= 0: // [label](url)
			runs = append(runs, articleTextRun{
				Text:  text[idx[4]:idx[5]],
				Marks: []string{},
				Link:  text[idx[6]:idx[7]],
			})
		case idx[8] >= 0: // **bold**
			runs = append(runs, articleTextRun{Text: text[idx[8]:idx[9]], Marks: []string{"bold"}})
		case idx[10] >= 0: // *italic*
			runs = append(runs, articleTextRun{Text: text[idx[10]:idx[11]], Marks: []string{"italic"}})
		case idx[12] >= 0: // ~~strike~~
			runs = append(runs, articleTextRun{Text: text[idx[12]:idx[13]], Marks: []string{"strikethrough"}})
		case idx[14] >= 0: // `code`
			runs = append(runs, articleTextRun{Text: text[idx[14]:idx[15]], Marks: []string{"code"}})
		}
		pos = idx[1]
	}
	if pos < len(text) {
		runs = append(runs, articleTextRun{Text: text[pos:], Marks: []string{}})
	}
	return runs
}
