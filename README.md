# Cal Lookahead

An ultra-minimal macOS menu bar calendar inspired by [Itsycal](https://mowglii.com/itsycal/), built purely for glancing ahead across dates — no Google Calendar, iCloud, or Apple Calendar integration.

![Cal Lookahead in Light and Dark Mode](docs/preview.png)

## Why

Most menu bar calendars want to sync your accounts, show agendas, join video calls, and manage reminders. Sometimes all you need is a fast, zero-setup way to see today's day and date in the menu bar, click once, and look ahead across the next few months to see what falls on a weekday versus Saturday or Sunday.

## Features

- **Menu bar day & date badge**: Crisp Retina template badge (`Sat Dec 5` by default) that automatically adapts to light and dark menu bars. Configurable formats (`Sat Dec 5`, `Sat 5`, `Sat, Dec 5`, `5`) and styles (Solid Badge, Outlined Badge, Plain Text).
- **3-month lookahead**: Opens instantaneously on mouse-down to the current month plus two additional months — in either a seamless **Continuous 3-Month Flow** (default, unbroken week rows) or **Stacked 3 Months**.
- **Single-line shared month outlines**: Clean orthogonal stepped borders where consecutive months share a single dividing line, with only the actual current month highlighted in bold ink.
- **Clear weekday vs. weekend rhythm**: Monday-first by default (`M T W T F` on the left, unified `S S` weekend block on the right), with optional Sunday-first layout and week numbers.
- **Quick date offset readout**: Click any date to see its day of week and exact offset from today (e.g. `Thu, Jan 14 · +40d (5w 5d)`). Double-click any day to promote its month to the top.
- **Pin & keyboard navigation**: Pin the calendar open while working in other apps, and navigate with arrow keys, Vim keys (`h`/`j`/`k`/`l`), `[`/`]` or `Shift+←/→` for months, `Space`/`t` for Today, and `Esc` to close.

## Requirements

- macOS 14 (Sonoma) or later (Apple Silicon or Intel)
- Xcode Command Line Tools (`xcode-select --install`) or Xcode

## Build and install

```bash
git clone https://github.com/toddsherman/cal-lookahead.git
cd cal-lookahead
./scripts/build-app.sh install
```

This builds `build/Cal Lookahead.app`, copies it to `/Applications`, and launches it. To build without installing, run `./scripts/build-app.sh`. You can enable **Launch at Login** from the gear menu (or right-click the menu bar badge).

> `build-app.sh` signs the app ad hoc so a build runs on the Mac that built it. Distributing a prebuilt copy would require Developer ID signing and notarization.

## Uninstall

```bash
pkill -x CalLookahead 2>/dev/null || true
rm -rf "/Applications/Cal Lookahead.app"
```

## Project layout

| Path | What it is |
| --- | --- |
| `Sources/CalLookaheadCore/` | Calendar grid builder, `YearMonth` math, shared stepped month outline geometry, and `AppSettings` |
| `Sources/CalLookahead/` | Menu bar badge renderer, pre-warmed arrowed `NSPanel`, SwiftUI popover UI, and `AppDelegate` |
| `Tests/CalLookaheadTests/` | Unit tests covering continuous 3-month grids, shared outlines, DST transitions, and leap years |
| `scripts/build-app.sh` | Builds the release binary, generates `AppIcon.icns`, packages `Cal Lookahead.app`, and signs ad hoc |

## Tests

```bash
swift test
```

## License

[MIT](LICENSE)
