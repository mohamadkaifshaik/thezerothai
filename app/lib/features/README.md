# Features

One folder per capability, named like its [backend module](../../../backend/internal/README.md) where there is one. Each has its
own README.

## Signing in and the account

| Feature | What it is |
|---|---|
| [auth](auth/README.md) | Signing in and out |
| [onboarding](onboarding/README.md) | `GetMe`, creating a profile, the first steps. **Every feature flag comes from here.** |
| [account](account/README.md) | Deleting the account, downloading the data |
| [profile](profile/README.md) | Profile pages, editing, the handle |
| [settings](settings/README.md) | All settings pages |
| [premium](premium/README.md) | The Plus subscription |

## Posts and feeds

| Feature | What it is |
|---|---|
| [posts](posts/README.md) | The composer, threads, drafts, scheduled posts, photo and video viewers |
| [media](media/README.md) | Picking, editing and uploading photos and videos |
| [timeline](timeline/README.md) | The feed that Home, profiles, lists and communities use |
| [home](home/README.md) | The Home screen and its tabs |
| [engagement](engagement/README.md) | Likes, reposts, bookmarks, polls, shares, views |
| [articles](articles/README.md) | The article library, editor and reader |
| [stories](stories/README.md) | Full Story: context on a post (off everywhere) |

## People and messages

| Feature | What it is |
|---|---|
| [graph](graph/README.md) | Follow, block, mute, requests, suggestions |
| [messages](messages/README.md) | Encrypted messages and group chats |
| [keys](keys/README.md) | This device's encryption keys (no screens) |
| [notifications](notifications/README.md) | The list, push, the badge, settings |

## Places and discovery

| Feature | What it is |
|---|---|
| [communities](communities/README.md) | Communities and their moderation |
| [lists](lists/README.md) | Curated lists, and the pinned Home tabs |
| [beacons](beacons/README.md) | Plans |
| [location](location/README.md) | The chosen area and its consent |
| [search](search/README.md) | Search and Explore |
| [rankings](rankings/README.md) | Top creators by region |

## Safety and creators

| Feature | What it is |
|---|---|
| [moderation](moderation/README.md) | Reports, account status, appeals, the staff console |
| [creator_studio](creator_studio/README.md) | The Creator Studio page |
| [creator_insights](creator_insights/README.md) | The numbers it shows |

## How a feature is laid out

| Folder | Holds | May use |
|---|---|---|
| `domain/` | Models, rules and flag names. Pure Dart where possible. | nothing above it |
| `data/` | Repositories (the server) and stores (the device) | `domain/`, `core/network`, `core/storage` |
| `presentation/` | Screens, and texts for errors (`*_error_messages.dart`) | everything in the feature |
| `presentation/bloc/` | Cubits and their states | repositories, never `ApiClient` |
| `presentation/widgets/` | Parts of those screens | |

Two features differ, because they are large: `posts` keeps each cubit beside its screen, in a folder per screen; `messages`
has a second set of the same folders under `groups/`.

A widget that two features need goes to [lib/shared](../shared/README.md).

## The pattern of a call

1. A widget calls its cubit.
2. The cubit makes one idempotency key for the person's intent, and calls the repository.
3. The repository asks its feature gate. If the flag is off, nothing is sent and `FeatureDisabledException` is thrown.
4. `guardApiCall` turns any failure into a typed `AppException`.
5. The cubit shows the result. If it had already shown the change, it takes it back on failure.
6. A retry of the same intent sends the same key.

Adding a feature step by step: [app/README.md](../../README.md#add-a-screen-or-feature).
