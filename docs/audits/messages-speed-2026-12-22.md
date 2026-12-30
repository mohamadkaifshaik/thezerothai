# Messages: reads and speed before and after P0.5

What an encrypted thread and the inbox decrypt and how long they take to show, measured with one script before any product change and again after P0.5 (audit R4, R6, U5, U6, U7).

## How it is measured

`scripts/bench-messages.sh LABEL OUT.json` runs `app/test/benchmark/messages_benchmark_test.dart`: the real screens, cubits, pipeline and vault files, with a fake server, MLS engine and vault cipher. Every server call takes 80 ms. A chat has 50, 500 or 5,000 messages and a reaction for every fifth; the inbox has 50 chats of 200 messages.

- **Counts** (messages decrypted from the vault) are exact. They were the same in every run and are the same on any computer.
- **Times** are of a debug build on a shared 4-CPU cloud machine (Xeon 2.1 GHz). Compare them only with each other. They are not phone times, and the frame times leave out the GPU.
- Each run opens a thread 5 times (the median counts) and scrolls 720 frames.
- Before: 4 runs of the harness commit, two at the start and two right after the last "after" run. After: 2 runs. The tables give the lowest and highest run. The raw files are in [`data/`](data/).

## Messages decrypted

| | Before | After |
|---|---:|---:|
| One-to-one, 50 messages: on open | 60 | 60 |
| One-to-one, 500 messages: on open | 151 | 151 |
| One-to-one, 5,000 messages: on open | 551 | 551 |
| Group, 50 messages: on open | 60 | 60 |
| Group, 500 messages: on open | 150 | 150 |
| Group, 5,000 messages: on open | 550 | 550 |
| One-to-one, 50: one new message | 61 | 1 |
| One-to-one, 500: one new message | 151 | 1 |
| One-to-one, 5,000: one new message | 551 | 1 |
| Group, 50: one new message | 11 | 1 |
| Group, 500: one new message | 101 | 1 |
| Group, 5,000: one new message | 501 | 1 |
| One-to-one, 50: one new message, everything scrolled in | 62 | 1 |
| One-to-one, 500: one new message, everything scrolled in | 602 | 1 |
| One-to-one, 5,000: one new message, everything scrolled in | 5,502 | 1 |
| Group, 50: one new message, everything scrolled in | 11 | 1 |
| Group, 500: one new message, everything scrolled in | 101 | 1 |
| Group, 5,000: one new message, everything scrolled in | 501 | 1 |
| One-to-one, 50: scrolling everything in | 61 | 0 |
| One-to-one, 500: scrolling everything in | 4,210 | 450 |
| One-to-one, 5,000: scrolling everything in | 318,552 | 4,950 |
| Group, 50: scrolling everything in | 0 | 0 |
| Group, 500: scrolling everything in | 1,451 | 450 |
| Group, 5,000: scrolling everything in | 54,951 | 4,950 |
| Inbox of 50 chats: on open | 5,000 | 100 |
| Inbox of 50 chats: one pass of previews | 2,500 | 50 |

A quiet poll of an open group decrypts nothing. The second preview pass of the inbox comes from the screen asking twice when it opens; it did so before.

## Time to show, in ms

| | Before | After |
|---|---:|---:|
| One-to-one, 50 messages | 107–136 | 139–146 |
| One-to-one, 500 messages | 99–121 | 122–137 |
| One-to-one, 5,000 messages | 132–146 | 138–150 |
| Group, 50 messages | 392–403 | 70–79 |
| Group, 500 messages | 400–414 | 72–85 |
| Group, 5,000 messages | 436–467 | 113–129 |
| Inbox of 50 chats drawn | 344–447 | 180–215 |
| One-to-one, 500: scrolling everything in | 667–795 | 488–586 |
| One-to-one, 5,000: scrolling everything in | 36,677–41,661 | 10,110–11,428 |
| Group, 500: scrolling everything in | 493–578 | 355–365 |
| Group, 5,000: scrolling everything in | 6,293–8,514 | 2,787–3,506 |

- **Groups** drew nothing before 4 server answers; now they need none. On a slow network the difference is larger than here.
- **One-to-one first paint did not improve.** It never waited for the server. In these runs it is 0 to 20 ms slower. In a separate test of only this step at 500 messages (old and new code in turn, 5 rounds of 21 openings) the medians are 138 and 140 ms. Compiled in profile mode the two are level: see `messages-p0-exit-2026-12-22.md`.

## Frame build times while scrolling, in ms

| | avg before | avg after | p90 before | p90 after | p99 before | p99 after |
|---|---:|---:|---:|---:|---:|---:|
| One-to-one, 50 | 3–3.2 | 2.4–2.8 | 4.8–5.2 | 4.2–4.8 | 7–9.1 | 6.2–7.1 |
| One-to-one, 500 | 2.6–2.7 | 2.3–2.6 | 4.2–4.4 | 4–4.4 | 6–7.2 | 6.9 |
| One-to-one, 5,000 | 2.5–2.8 | 2.1–2.2 | 4–4.4 | 3.6–3.8 | 5.9–7.9 | 5–5.2 |
| Group, 50 | 2.5–2.9 | 2.8–3 | 4.3–5.2 | 4.7–5.1 | 9.7–11.2 | 9.1–11.5 |
| Group, 500 | 2.1–2.6 | 2.1–2.4 | 3.7–4.7 | 3.8–4.5 | 6.1–7.5 | 6.4–8.1 |
| Group, 5,000 | 1.9–2.5 | 2.2–2.3 | 3.2–4.5 | 3.9–4.2 | 5.7–6.7 | 7.1–8.1 |

All are far below the 16.7 ms of a 60 Hz frame. Removing `shrinkWrap` made one-to-one scrolling slightly cheaper. Groups never used it, and their numbers did not change beyond the spread.

## What holds it

Tests fail when these change: `encrypted_messaging_decrypts_test.dart` and `group_live_test.dart` (decrypt counts, one call for each poll, a first look with no call), `group_poll_screen_test.dart` (when a group is polled), `encrypted_thread_scroll_test.dart` and `sliver_top_when_short_test.dart` (scrolling without `shrinkWrap`). Seven planted regressions were each caught.

## Not measured

A real phone in profile mode, and real AES on it.
