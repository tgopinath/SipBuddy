# SipBuddy 💧

A friendly macOS menu bar companion that reminds you to drink water. It talks like a friend, not an alarm.

When it's time for a sip, the reminder covers every connected screen. **It stays there until the camera sees you drinking.** It counts your sips and closes after 5. The screen with the camera (the built-in display when the built-in camera is in use) shows the live camera view; other screens show the message and point you to it. A smaller corner card is available in Settings.

## Features

- **Menu bar popover:** a time-of-day greeting, a water drop that fills as you drink, a progress ring, automatic logging (each sip the camera counts adds about 25 ml), quick "+ glass" buttons for logging by hand, today's plant and badge count, today's entries with edit and delete, and the next reminder with pause and snooze.
- **Log by hand:** pick a drink, then tap a size (150, 250, 330 or 500 ml, plus your default glass). Any day can be edited in Statistics.
- **Drink types:** water, sparkling water, tea, coffee, milk, juice, sports drink and soft drink. Each counts towards the goal at a rough hydration factor: water and sparkling 100%, sports drink 95%, tea, coffee and milk 90%, juice and soft drink 85%. These are approximate, conservative figures, not medical advice. The camera always logs water.
- **Goal from weight and activity:** optional. About 33 ml per kg of body weight, plus 250–1,000 ml for activity, plus 500 ml when you turn on the hot-weather boost. Rounded to 50 ml and kept between 1 and 6 L. No network or weather service: heat is a manual toggle.
- **Badges and a growing plant:** 12 badges (first sip, first goal, 3, 7 and 30-day streaks, 10 and 50 goal days, 10 and 100 L in total, 150% of your goal, a drink before 8 am, 4 kinds of drink). They're worked out from your history, so they survive edits and restores. Today's plant grows from a seed to a flower as you reach your goal.
- **Closes when you drink:** Apple's Vision framework tracks your face, hands and posture on-device. Taking 5 sips from a bottle or cup closes the reminder (each lift to your mouth of at least 0.6 s is a sip, and steady gulping counts one sip every 1.5 s; a bottle, cup, mug, glass, jug, thermos or straw must be seen near your face, so resting your chin on your hand doesn't count), and so does clicking the ✕ in the top-right corner; the face is remembered while the glass covers it. Only the person closest to the camera counts, so people in the background are ignored. The camera runs only while a reminder is showing and turns off after 10 minutes, but the reminder stays. If the camera is unavailable or access is denied, a ✕ button appears so you're never stuck. You can also switch to standard macOS notifications, which have Log 250 ml and Snooze 15/30 min actions.
- **70 conversational messages** in 7 categories: friendly, funny, motivational, caring, work-break, goal, and minimal. The same message never appears twice in a row.
- **4 personalities:** Friendly Friend, Funny Buddy, Motivational Coach, Minimal Assistant.
- **Smart scheduling:** interval presets (30/45/60/90/120 min) or a custom interval, start and end times, working days, separate weekend hours, lunch break, sleep hours, stop-at-goal, and pause or snooze. Logging water pushes the next reminder out.
- **Statistics:** today, goal %, glasses, streak, 30-day average, best day, a weekly or monthly chart (click a bar to open that day), a month heatmap, and browsing and editing any past day.
- **Settings:** goal (default 2 L) or the goal calculator, default drink, glass size, units (ml / L / oz), sounds, daily summary notification, light, dark or system appearance, 6 accent colours, launch at login, hide the menu bar icon, reset today, export to CSV, and backup and restore.
- **Backup and restore:** save all history to a JSON file and restore it later or on another Mac. Restoring can add to your history (entries you already have are skipped) or replace it; either way a copy of your current history is kept first.
- **Backup folder:** optionally pick a folder, for example in iCloud Drive. SipBuddy keeps `SipBuddy Backup.json` there up to date after every change, and can restore from it. It's a backup, not live sync between Macs.
- **Desktop widget:** a small widget with today's ring and amount, and a medium one that adds glasses, your streak and a **Log a glass** button (it logs your default glass). It updates after every change and empties at midnight. The widget reads a small summary file in a shared App Group folder, so it needs a build signed with an Apple Development identity (a free Apple ID is enough, no provisioning profile); `./scripts/package.sh` uses one automatically when your keychain has it. An ad-hoc build has no widget.
- **Private:** everything is stored locally. There's no account and no network access. Backups go only where you put them.

### Not included

- **Apple Health:** HealthKit has no Health store on the Mac (`HKHealthStore.isHealthDataAvailable()` returns false on macOS), so SipBuddy can't write water to Apple Health. The JSON and CSV exports are the export path.
- **Google Fit / Health Connect:** those are Android services, and Google Fit's APIs need a Google Cloud OAuth client. SipBuddy has no account or network access, so it doesn't connect to them.

## Requirements

- macOS 14 Sonoma or later (Apple Silicon or Intel)
- Xcode 16+ to build. Developed with Xcode 26.1.

## Build & run

```bash
open SipBuddy.xcodeproj        # then press ⌘R
```

Or from the terminal:

```bash
xcodebuild -project SipBuddy.xcodeproj -scheme SipBuddy -configuration Debug -derivedDataPath build build
open build/Build/Products/Debug/SipBuddy.app
```

Run the tests (covering scheduling, messages, stats, persistence, drinking detection, drink types, the goal calculator, badges, the plant and backups):

```bash
xcodebuild -project SipBuddy.xcodeproj -scheme SipBuddy -derivedDataPath build test
```

On first launch, macOS asks for notification permission. The first reminder card asks for camera permission.

## Packaging

```bash
./scripts/package.sh
```

This creates `dist/SipBuddy.app`, `dist/SipBuddy.zip` and a drag-to-Applications `dist/SipBuddy.dmg` (universal binary, ad-hoc signed). Install by dragging SipBuddy into `/Applications`. Launch at login works most reliably from there.

To share with other Macs, sign with a Developer ID and notarize:

```bash
SIGN_ID="Developer ID Application: Your Name (TEAMID)" ./scripts/package.sh
xcrun notarytool submit dist/SipBuddy.dmg --keychain-profile <profile> --wait
xcrun stapler staple dist/SipBuddy.dmg
```

## Architecture (MVVM)

| Component | Role |
|---|---|
| `SipBuddyApp`, `AppModel` | Entry point and composition root that wires the managers together |
| `MenuBarManager` | Status item, popover, Settings and Statistics windows |
| `HydrationManager` | Adding, undoing, editing, deleting and restoring entries, today's totals, goal celebration, new-badge toasts |
| `GoalCalculator` | Goal from weight, activity and the hot-weather boost |
| `Achievements`, `PlantStage` | Badge rules and plant stages, worked out from the log |
| `Backup`, `SyncFolderManager` | JSON backup, merge and restore; the optional backup folder (security-scoped bookmark) |
| `ReminderPlanner` | Pure scheduling rules (quiet hours, weekdays, snooze, pause, catch-up) |
| `ReminderScheduler` | Keeps exactly one reminder pending; handles sleep, wake and day changes |
| `NotificationManager` | Permission, categories and actions, the pending request, daily summary |
| `ReminderCardController`, `DrinkingDetector` | Full-screen or corner reminder plus camera and Vision drinking detection |
| `MessageLibrary` | Messages, personality weighting, greetings |
| `StatisticsManager`, `StatisticsViewModel` | Totals, streak, averages, best day, chart data |
| `SettingsManager` | All preferences (UserDefaults) |
| `PersistenceManager` | JSON history in Application Support, CSV export |
| `LaunchAtLoginManager` | `SMAppService` login item |

**No reminder pile-up after sleep.** Only one reminder is ever pending. It's cancelled when the Mac goes to sleep. On wake, the planner schedules a single catch-up reminder 5 minutes later instead of replaying the ones it missed. This also stays well under macOS's 64-pending-notification limit.

**History survives midnight.** "Today" is just a date filter, so nothing is deleted when the day changes.

Data lives at `~/Library/Containers/com.gopinath.SipBuddy/Data/Library/Application Support/SipBuddy/entries.json`. Each entry stores the amount drunk and the drink; older files without a drink load as water.

## Debug helpers (Debug builds only)

`-debugOpen popover|stats|settings|card` opens a screen at launch, and `-debugSnapshot name.png` saves it into the app's sandbox `tmp` folder.

---

SipBuddy is a friendly reminder, not medical advice.
