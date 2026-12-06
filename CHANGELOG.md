# Changelog

Notable changes to Streak (Focus Desktop Edition). Versions match the release tags on GitHub.

## [2.8.0] - 2026-12-06

### Added

- **10-minute pause reminders**: paused focus sessions now nudge you every 10 minutes, with an optional reminder sound in Settings, and an auto-end banner that explains when the pause limit ended the session.
- **Sub-label color inheritance**: child labels fall back to their parent's color, and the label picker renders sub-labels in an indented tree panel.

### Changed

- **Focus time split across labels**: a session tagged with multiple labels now divides its focus time equally between them, while habit progress stays isolated to the session.
- **Everything follows your logical day**: slices, history sorting, the weekly timeline, and live day refresh now align to the configured day cutoff instead of the midnight boundary.
- **Legible tag bubbles**: tag bubble sizing and activity heatmap tooltips are polished, including outlier handling.

### Fixed

- Sessions that cross the logical day cutoff now roll over correctly instead of crediting the previous day.
- Weekday averages are computed from completed days only, and the time-of-day breakdown follows the 4A layout.
- Tapping the screen no longer pauses a running session, and the completion banner stays on screen for its intended duration.
- Editing a label keeps the dialog's original selection, and label edits are guarded against archived parent ids.

## [2.6.0] - 2026-11-01

- 30-minute pause auto-save for long-paused focus sessions.
- Prominent mini timer chip with tabular figures and a progress ring.
- Session start time and pause editing within the first 12 hours.
- Unified desktop timeframe engine (Last 30 Days, Week, Month, Year, All Time).
- Focus labels prioritized by deep work time with parent/child metrics.
- Weekly timeline navigation with efficiency-based pill intensity.
- Full-screen completion celebration and redesigned two-line session cards.

> `v2.7.0` re-cut the same commit as `v2.6.0` and contained no code changes.
