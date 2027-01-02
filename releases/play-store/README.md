# Google Play store listing

What to paste and upload in Play Console under **Grow users → Store presence → Main store listing**. The order of the whole
launch is in [play-store-launch.md](../../docs/runbooks/play-store-launch.md). The answers to Play's forms are in
[console-answers.md](console-answers.md).

Everything here describes features that prod may have on at launch. If one is off in prod, take its line and its picture out:
Google can reject a listing that shows what the app does not do.

## Text

**App name** (30 characters at most)

```text
Dzeroth: Plans & People Nearby
```

**Short description** (80 at most)

```text
See what your city is up to. Join a plan, or post one and choose who comes.
```

**Full description** (4,000 at most)

```text
Dzeroth shows you what people near you want to do: a coffee, a run, a study hour, a game of badminton. Pick a plan and ask to join, or post your own and choose who comes.

PLANS
- See plans by area, day and kind: coffee, meals, study, sports, walks and shopping
- Ask to join with a short note. The host reads it and decides
- Every plan has a named place, a time and a number of spots
- Leave whenever you like

POSTS
- Share text, photos, videos, GIFs and polls
- Choose who can reply
- Save posts to find them later
- Repost, or quote with your own words

PEOPLE
- Join communities with their own rules and moderators
- Make lists of people and pin them to Home
- Protect your account and approve your followers

MESSAGES
- One-to-one chats are end-to-end encrypted. Only your devices and theirs hold the keys
- Compare a security code in person to be sure
- Choose who can message you

TOP 10
- Join the weekly and monthly boards for your city, your state and India
- You earn points when other people respond to you, not for posting
- It is off until you opt in

YOU ARE IN CONTROL
- No GPS. You pick an area from a list, and only if you want to
- No ads, and we don't sell your data
- Report a post, a message, a plan or a person, and block anyone
- Download your data or delete your account from Settings

Meet in a public place, and keep it small the first time.

You must be 13 or older to use Dzeroth, and 18 or older to see plans near your area. Made in India.

Questions: privacy@dzeroth.com
Privacy: https://dzeroth.com/privacy.html
Rules: https://dzeroth.com/rules.html
```

**Add this block above "YOU ARE IN CONTROL" once Plus is on sale to everyone:**

```text
PLUS
- Publish articles, with their own reader
- Write posts of up to 15,000 characters
- ₹99 a month in India. It renews each month until you cancel in Google Play
```

If scheduled posts are on in prod by then, add "- Schedule posts for later". If the teal tick is on, add "- A teal subscriber
tick. It does not mean that we checked who someone is".

## Pictures

| File | Where | Rule it meets |
|---|---|---|
| `icon-512.png` | App icon | 512 × 512, PNG, under 1 MB. Google rounds the corners |
| `feature-graphic.png` | Feature graphic | 1024 × 500, no transparency |
| `screenshot-1` to `-8` | Phone screenshots | 1080 × 1920, two to eight of them |

- Leave out `screenshot-6-article.png` until Plus is on sale: nobody can publish an article before that.
- Leave out `screenshot-8-rankings.png` while `RANKINGS` is off in prod.
- The screens are drawn by the app's own code with made-up people and plans. They are not photos of a phone. Replace them with
  real ones from a phone when you have them, at the same size.

## Settings

| Field | Value |
|---|---|
| Category | Social |
| Contact email | `privacy@dzeroth.com` (shown to everyone) |
| Website | `https://dzeroth.com` |
| Default language | English (India) |
