//go:build integration

package articles

import (
	"context"
	"fmt"
	"os"
	"slices"
	"testing"
	"time"

	"cloud.google.com/go/firestore"
	"connectrpc.com/connect"
	"google.golang.org/api/option"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/media"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/snowflake"
)

// TestFirestoreArticleUpdateRefreshesPreview: an update of a published article rewrites the article and its post's
// preview in one transaction, attaches a newly added inline image to the post, marks a captionless post textIsTitle when
// the title changes, and leaves both documents untouched on a stale revision or for another author.
func TestFirestoreArticleUpdateRefreshesPreview(t *testing.T) {
	if os.Getenv("FIRESTORE_EMULATOR_HOST") == "" {
		t.Skip("requires Firestore emulator")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	client, err := firestore.NewClient(ctx, "demo-articles-integration", option.WithoutAuthentication())
	if err != nil {
		t.Fatal(err)
	}
	defer client.Close()
	node, err := snowflake.NewNode()
	if err != nil {
		t.Fatal(err)
	}
	id := fmt.Sprintf("update-%d", time.Now().UnixNano())
	uid := id + "-owner"
	if _, err = client.Collection("users").Doc(uid).Set(ctx, map[string]any{"postsCount": int64(0)}); err != nil {
		t.Fatal(err)
	}
	imageID := node.Generate()
	checkAt := time.Now().Add(media.OrphanAfter).UTC()
	imageDoc := &media.Doc{OwnerID: uid, Purpose: string(media.PurposePost), Status: string(media.StatusReady), ContentType: media.ContentTypeJPEG, PublicPath: "u.jpg", ThumbPath: "u-thumb.jpg", Width: 800, Height: 600, OrphanCheckAt: &checkAt}
	if _, err = client.Collection("media").Doc(imageID).Set(ctx, imageDoc); err != nil {
		t.Fatal(err)
	}
	lib := media.NewLibrary(media.NewFirestoreRepo(client, media.WriteDeps{}), "https://media.example")
	pr := posts.NewFirestoreRepo(client)
	pr.SetWriters(posts.WriteDeps{Idempotency: idempotency.New(client), Counters: identity.NewFirestoreRepo(client, nil), IDs: node})
	r := &firestoreRepo{client}
	defer func() {
		docs, _ := client.Collection("posts").Where("authorId", "==", uid).Documents(context.Background()).GetAll()
		for _, d := range docs {
			_, _ = d.Ref.Delete(context.Background())
		}
		for _, ref := range []*firestore.DocumentRef{client.Collection("articles").Doc(id), client.Collection("users").Doc(uid), client.Collection("media").Doc(imageID)} {
			_, _ = ref.Delete(context.Background())
		}
	}()

	// Publish a captionless article (the post's text is the title).
	body := `[{"kind":"paragraph","runs":[{"text":"First version."}]}]`
	article := &record{ID: id, AuthorID: uid, Revision: 1, Title: "Old title", Body: body, PendingKey: "update-key-1", PendingAt: time.Now(), UpdatedAt: time.Now()}
	if _, err = r.change(ctx, id, func(*record) (*record, error) { return article, nil }); err != nil {
		t.Fatal(err)
	}
	in := posts.CreateParams{AuthorID: uid, IdemKey: idempotency.Key(uid, "CreatePost", "update-key-1"), RequestHash: "update-hash", ArticlePublication: &publicationIntent{repo: r, expected: article, now: time.Now(), uid: uid}, Draft: posts.Post{AuthorID: uid, Kind: posts.KindPost, Text: "Old title", Article: &posts.ArticlePreview{ArticleID: id, Title: "Old title", Excerpt: "First version.", ReadMinutes: 1}}}
	created, err := pr.Create(ctx, in)
	if err != nil {
		t.Fatal(err)
	}
	postID := created.Post.ID
	published, err := r.get(ctx, id)
	if err != nil || !published.Published {
		t.Fatalf("not published: %v", err)
	}

	newBody := `[{"kind":"paragraph","runs":[{"text":"Second version, longer."},{"text":" More.","link":"https://added.example/page"}]},{"kind":"image","runs":[],"mediaId":"` + imageID + `","altText":"alt","caption":""}]`
	info, err := inspectContent("New title", newBody, true)
	if err != nil {
		t.Fatal(err)
	}
	intent := func(expected *record) *editIntent {
		return &editIntent{repo: r, expected: expected, title: "New title", body: newBody, info: info, now: time.Now().UTC(), uid: uid, images: testImageAttacher{lib}}
	}

	// A stale revision changes nothing.
	stale := *published
	stale.Revision--
	if _, err = pr.EditArticle(ctx, uid, postID, id, intent(&stale)); connect.CodeOf(err) != connect.CodeAborted {
		t.Fatalf("stale revision: err = %v, want ABORTED", err)
	}
	// Another author cannot edit the post.
	if _, err = pr.EditArticle(ctx, uid+"-other", postID, id, intent(published)); connect.CodeOf(err) != connect.CodeNotFound {
		t.Fatalf("other author: err = %v, want NOT_FOUND", err)
	}
	if got, _ := r.get(ctx, id); got.Revision != published.Revision || got.Title != "Old title" {
		t.Fatalf("refused edit wrote the article: %#v", got)
	}

	edit := intent(published)
	p, err := pr.EditArticle(ctx, uid, postID, id, edit)
	if err != nil {
		t.Fatal(err)
	}
	if p.Article == nil || p.Article.Title != "New title" || p.Article.Excerpt != info.Excerpt || !p.Article.TextIsTitle || p.Text != "Old title" {
		t.Fatalf("post after edit = %+v (text %q)", p.Article, p.Text)
	}
	stored, err := client.Collection("posts").Doc(postID).Get(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if title, _ := stored.DataAt("article.title"); title != "New title" {
		t.Fatalf("stored preview title = %v", title)
	}
	got, err := r.get(ctx, id)
	if err != nil || got.Revision != published.Revision+1 || got.Title != "New title" || got.Body != newBody || got.EditedAt == nil || !got.UpdatedAt.Equal(published.UpdatedAt) {
		t.Fatalf("article after edit = %#v, %v", got, err)
	}
	// The article's own excerpt is what the author's list and the public web page show.
	if got.Excerpt != info.Excerpt {
		t.Errorf("article excerpt after edit = %q, want %q", got.Excerpt, info.Excerpt)
	}
	// A link added by an edit is found like one the article was published with, when its site is flagged later.
	if keyed, err := pr.PostIDsWithLinkKeys(ctx, []string{"host:added.example"}, "", 10); err != nil || !slices.Contains(keyed, postID) {
		t.Errorf("posts linking to the added site = %v, %v; want the article's post", keyed, err)
	}
	if len(got.ImageMediaIDs) != 1 || got.ImageMediaIDs[0] != imageID {
		t.Fatalf("image ids after edit = %v", got.ImageMediaIDs)
	}
	attached, err := lib.ResolveArticleImages(ctx, uid, postID, []string{imageID})
	if err != nil || attached[imageID].ID == "" {
		t.Fatalf("added image not attached to the post: %v %v", attached, err)
	}
}
