<p align="center">
  <img src="docs/brand.png" width="560" alt="Mileage — Every dollar, further.">
</p>

<h1 align="center">Mileage</h1>
<p align="center"><b>Every dollar, further.</b><br>A native macOS app for tracking spending, budgeting week to week, and working out whether you can afford a second car.</p>

<p align="center">
  <a href="docs/demo.mp4"><img src="docs/screenshots/overview.jpg" width="820" alt="Watch the demo video"></a><br>
  <a href="docs/demo.mp4"><b>▶ Watch the demo</b></a>
</p>

---

## Why I built it

I wanted a second car but couldn't answer a simple question: *what would it actually cost me each month, given how I really spend?* Most budgeting apps track the past; Mileage is built to answer what-if questions about the future using your real numbers.

## Features

- **Weekly spending money** — income minus bills and savings, turned into one number: what's left to spend this week, with a per-day pace.
- **Expense tracking** — add an expense in a couple of keystrokes, or pull everything in from your bank.
- **Bank sync (read-only)** — via [SimpleFIN](https://www.simplefin.org/protocol.html). Transactions are auto-categorized by merchant and category code, learn from your corrections, and bills/transfers are detected so nothing is double-counted.
- **Paycheck detection** — take-home pay and pay schedule worked out from deposits; gross pay read from pay stub PDFs (PDFKit).
- **Weekly budgets** — one click splits your weekly money across categories based on how you actually spend.
- **Second-car planner** — real monthly cost (loan + insurance, gas, upkeep), a live verdict, before/after comparison, and the most car you can comfortably afford.
- **Car fund goal** — progress ring with a "you'll get there by…" date.
- **Insights & alerts** — plain-English notes ("on pace for $1,055 this month") and notifications at 80% / 100% of the weekly budget.
- **Always within reach** — a menu bar item showing what's left, and a desktop widget with quick-add.
- **Responsive layout** — scales down for small windows (icon sidebar, stacked sections) and adds columns in fullscreen instead of blowing things up.

## Screenshots

| | |
|---|---|
| ![Expenses](docs/screenshots/expenses.jpg) | ![Weekly budget](docs/screenshots/weekly-budget.jpg) |
| ![Bank sync](docs/screenshots/bank.jpg) | ![Second car planner](docs/screenshots/second-car.jpg) |

*All screenshots and the demo video use fictional data.*

## Tech

- **Swift 5 / SwiftUI** (macOS 14+), **Swift Charts**, **PDFKit**, **UserNotifications**, **Security** (Keychain)
- No third-party dependencies and no Xcode project — it builds with the command line tools (`swiftc`)
- **SimpleFIN protocol client** — claims a one-time setup token, stores the resulting access URL in the Keychain, never sees bank credentials
- **Responsive design system** — a window-size-driven scale factor plus `compact` / `wide` layout flags, passed through the SwiftUI environment
- **Desktop widget** — a non-activating `NSPanel` pinned just above the desktop, sharing one `ObservableObject` store with the main window and menu bar
- **Demo pipeline** — the app runs a scripted tour of itself in slow motion and records its own window (no screen-recording permission needed), giving smooth 60 fps footage. A compositor frames it with captions, synthesized sound effects and an ambient music bed — all generated in code with AVFoundation + Core Graphics. Optional narration uses macOS text-to-speech (script in `tools/narration.json`)

## Build & run

Requires macOS 14+ and Xcode or the Command Line Tools (`xcode-select --install`).

```bash
./build.sh              # builds Mileage.app next to the script
./build.sh --install    # also copies it to /Applications and opens it
```

The app isn't notarized, so the first launch may need **right-click → Open**.

Data is stored locally in `~/Library/Application Support/BudgetPlanner/data.json`; the bank connection key lives in the Keychain.

### Regenerate the demo video

```bash
./tools/make_demo_video.sh                          # → docs/demo.mp4, fictional data from tools/demo_data.py
VOICE="Ava (Premium)" ./tools/make_demo_video.sh    # optional narration, any voice from `say -v '?'`
```

## Project layout

```
Sources/
  App.swift            app, window, sidebar, first-run sheet
  Models.swift         data model + loan math
  Store.swift          state, persistence, budgeting calculations
  SimpleFIN.swift      bank client, Keychain, categorizer, sync
  PayStubImport.swift  pay stub PDF parsing
  Insights.swift       insights, car fund, budget alerts
  *View.swift          pages
  QuickAccess.swift    menu bar item + desktop widget
  Theme.swift, Scale.swift, Logo.swift   design system, responsive sizing, logo
  DemoTour.swift, DemoCapture.swift      scripted tour + self-recording for the demo video
tools/                 icon, demo data, narration script, video compositor + soundtrack
```

## Privacy

Everything stays on your Mac. Bank access is read-only through SimpleFIN; Mileage never handles your bank username or password.
