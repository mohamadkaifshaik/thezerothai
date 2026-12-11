# Loading, empty, error states and forms audit (2026-12-10)

Roadmap item P2-5. Scope: optimistic follows and replies, the loading, empty and error state of each top screen, and
form validation. Checked on the web build at 1440 px against the local emulators, signed in as an account with no data,
then again with every API request aborted.

## Optimistic actions

- **Follow / unfollow:** `RelationshipCubit` flips the button at once and rolls back with a notice when the call fails.
- **Replies:** the reply shows as a pending row straight away; `ReplySender` retries and marks the row failed with a
  Retry action if it still fails.
- **Likes, reposts, bookmarks:** `EngagementCubit` and `BookmarksCubit` apply the change at once and revert it on failure.

## Empty states (no data)

Home, Explore, Plans, Notifications, Messages, Lists, Communities, Saved, Profile, Blocked accounts and Rankings each
show an icon, a one-line title and, where there is a next step, a call to action (Find people, Write a post, New plan,
New message). No screen is blank.

## Error states (API unreachable)

Explore, Communities, Lists, Saved, Profile, Blocked accounts, Messages and Plans show the network error with a Retry
action. Every Retry was tapped and asked the server again.

Home, Notifications and Rankings showed their *empty* state in this run, because they had loaded a moment earlier and
show what they hold (cache first). Each has its own blocking error view when nothing is cached
(`TimelineFeedView`, `AppErrorView` in Notifications, "Unable to load rankings"), covered by widget tests.

## Forms

| Form | Checks before sending |
|---|---|
| Sign in / sign up | email and password required, 8-character minimum and matching confirmation on sign up |
| Create profile, change handle | handle characters and length, lower case, availability, inline error |
| Edit profile | length caps with counters on name, bio, status, location and website; errors per server code |
| New plan / edit plan | title, time in the future, venue, details length; server rules mirrored, inline errors |
| New community | name and description length with inline errors, rule count cap |
| List editor | name required, name and description length counters |
| New group | name required, at least one member, name length cap |
| Report | Submit enables only with a reason and a note within its limit |

## Findings

No screen is missing a loading, empty or error state, and no form sends without its checks. Two small polish notes,
both fixed on 2026-12-11 (roadmap P3-1):

- Plans used a "Try again" text button where most screens use a "Retry" pill. Plans now uses the "Retry" pill.
- When the API was down, Messages showed the error twice: once in the Groups strip and once for the chat list. The
  Groups strip now stays quiet while the chat list shows its error.
