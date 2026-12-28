# Rankings: fair scoring

How a creator earns a place, and what stops a small group from buying one. The feature is behind `FEATURE_RANKINGS`;
running and releasing it is in [the runbook](../runbooks/rankings-release.md).

## Intent

A place should show how many different people respond to a creator, not how much they post or how often the same few
friends respond. Posting never earned points. But before 2026-12-28 ten friends could give one creator 1,400 points a week
on posts and 5,250 on plans, more than a post that 300 people liked (600).

Not a goal: finding fake accounts, or proving that someone was at a plan. A smaller audience climbing more slowly is an
accepted cost.

## The rules

| Rule | Value | Where |
|---|---|---|
| One person's points to one creator in any 7 days, plans included | 40 | `MaxPointsPerActorPerCreatorPerWeek` |
| The same in one day, plans not included | 20 | `MaxPointsPerActorPerCreatorPerDay` |
| Posts, videos and articles of a creator that count in a day: the ones that earned the most | 3 | `MaxItemsPerDay` |
| How many of a creator's posts, videos and articles one person can give points to in a day | 3 | `MaxItemsPerDay` |
| Different people who must have responded in the board's 7 or 30 days before a creator gets a place | 10 | `MinPeopleForRank` |

- Days are India days, and a day is the day of the response, not of the post. Older posts can count too.
- The 3 a day are across posts, videos and articles together. Plans have their own limits (3 plans a day, 10 people a plan).
- A check-in is 25 points, so one person's second check-in with the same creator within 7 days earns nothing.
- The per-person limit of 3 is there so that a fan who likes everything does not use up their 40 points on posts that do
  not count. Without it, posting more would lower an honest creator's score.
- An undone like gives its points back but not the room under the limits, so like and unlike loops earn nothing.
- A creator with fewer than 10 people keeps their points and sees them, has no place, and does not count toward the 3
  creators a board needs.

## Approaches considered

1. **Limits when a response is scored (chosen).** The day's document already holds the total the boards add up, so the
   nightly run and every read stay as they were.
2. Working everything out in the nightly run from the award ledger. It could choose better, but it would read every award
   of 30 days each night.
3. Lower points for each further post (diminishing returns). Harder to explain, and friends still add up day after day.

## Storage

- `rankingsDaily.tally`: the day's points per post (at most 200, the lowest makes room) and up to 30 of the people who
  responded, with how many awards each has. `breakdown` is worked out from it, so readers of `breakdown` did not change.
  The tally names people who saved, watched or read something, so it is never in a data export or an API answer.
- `rankingsEvents/cap_pair_{actor}_{creator}`: one person's last 7 days with one creator. It replaces the per-day document.
- Both new map fields are exempt from indexing (`firebase/firestore.indexes.json`).
- Days scored before the tally existed count as they were, and pass the 10-person rule (`tally.partial`), so no board goes
  empty on release. They leave the week board after 7 days and the month board after 30.
