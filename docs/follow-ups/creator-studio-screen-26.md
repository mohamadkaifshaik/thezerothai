# Creator Studio screen 26 follow-ups

Screen 26 in Social Feed Screens is the 390 × 844 light-mode design reference. Creator Studio uses its dashboard layout when Creator Insights is enabled. The account overview remains the fallback while the analytics rollout is off.

| Gap | Work needed for parity |
| --- | --- |
| 90-day range | Extend the Creator Insights API beyond 28 days. Confirm retention and query cost for the 90-day window and its preceding comparison period before enabling the button. |
| Profile visits | Add profile-visit collection and return window totals and change from the previous window. Wire the tile to those values. It currently displays Unavailable. |
| Rollout coverage | Verify the dashboard with an enabled account in the app and follow the existing Creator Insights rollout gates. The current production configuration defaults to off. |
| Visual baseline | Capture the app and mockup with equivalent fixture values, two ranked posts, matching weekday labels, and the app icon font. Compare the header, range selector, card spacing, chart, and footer at 390 × 844. The current widget preview uses live-data-shaped fixtures and renders the back glyph as a placeholder. |
| Ranked posts | Verify whether the mockup should show lifetime views or views for the selected range. The current API ranks posts by lifetime views and can return up to five. |
