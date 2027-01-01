# Kharcha

An offline-first personal expense tracker for Android, built in Flutter.
Everything lives in a SQLite file on the handset — there is no backend, no
account, and no `INTERNET` permission in the release manifest.

No google/apple sign in

<!-- Screens: Home, Spending, Plan, Udhaar, Settings -->

## Running it

The toolchain is the stock Flutter one; no extra setup beyond the Android SDK.

```bash
flutter pub get
flutter run                     # debug, on a connected device or emulator
flutter test                    # unit + widget tests
flutter build apk --release     # signed with the debug key — see Shipping
```

Requires Flutter 3.38+ (Dart 3.10) and JDK 17. `minSdk` is 24, `targetSdsk` 36.

## What is in it

**Home** — a dial with one tick per day of the month, longer where more was
spent, around what is safe to spend today: an even share of what is left of the
all-spending budget, less what has gone already today, with unpaid bills kept out. Under it, what each
account holds and the selected day's entries.

**Can I afford it?** — type a price and it answers from the same arithmetic
(`MonthOutlook`): easily, if you slow down, or not this month.

**Spending** — a month's running total against the month before, where it went
by category, and everything that happened in it. Tapping a category filters the
list; search looks through every month. The chart is hand-drawn with
`CustomPainter`, and dragging across it reads out any day.

**Plan** — what the month has left once bills are covered, then goals, budgets
and bills. Money put into a goal comes out of an account, and can be taken back.
A budget says in words how it is going, not only in colour. Bills repeat every
1, 3, 6 or 12 months; paying one records an ordinary transaction.

**Udhaar** — who owes whom and since when, with part payments. Lending and
borrowing move an account's balance but never count as spending or income.

**Settings** — opened from the avatar on Home: backup, restore and CSV export,
a global "hide amounts" mask, budget alerts, PIN and biometric app lock, and
category / account management.

Everything is offline. There is no `INTERNET` permission in the release
manifest, so the app cannot phone home even by accident — your ledger
never leaves the handset.

Money can be spent, received, or moved between two accounts, and every save
can be undone. Adding or editing uses a custom numeric keypad so the category
picker and the running total stay visible while you type.

## How it is put together

```
lib/
  core/        theme, money and date helpers, shared widgets
  data/        models, SQLite schema + seed, preference stores, repository
  providers/   Riverpod providers and the write-side actions
  features/    home · activity · spending · plan · udhaar · afford ·
               welcome · settings · transaction · lock · shell
```

- **State** is Riverpod 3. `sqflite` has no change stream, so every write bumps
  a revision counter that each derived provider watches — one place to
  invalidate, and no screen can go stale.
- **Money** is stored as an integer number of paisa, never a double, so no
  rounding error can reach a balance. It is rendered with Pakistani digit
  grouping (`2,95,776`) and the two-tone rupee/paisa treatment from the comps.
- **Icons** are persisted by name against a fixed table rather than by code
  point. Building `IconData` from a stored int would defeat Flutter's icon
  tree-shaking; keeping the table lets the release build drop 99% of the
  Material icon font.
- **Geist** is bundled as static 400–800 cuts, instanced from the variable font
  so `fontWeight` resolves without `fontVariations` (licence in
  `assets/fonts/Geist-OFL.txt`). It is an asset rather than a runtime fetch:
  this app declares no `INTERNET` permission, so `google_fonts` would silently
  fall back to Roboto. It has no `₨` glyph, which is why amounts read `Rs`.
- **Artwork** in `assets/art` is looked up from a category's stored icon name by
  `AppArt`; a name with no drawing falls back to its Material glyph.
- **Both appearances** follow the system setting. A `static const` cannot
  adapt, so every colour whose value depends on the surface behind it lives in
  an `AppPalette` theme extension read as `context.palette`; `AppColors` keeps
  only what does not change. Every dark foreground clears 4.5:1 against both
  the page and the card, and elevation reads through lightness rather than
  shadow.
- The data layer takes an injectable `DatabaseFactory`, which is how the
  repository tests run against an in-memory database.

## The data model

Ten tables in one SQLite file, `kharcha.db`, currently at schema version 5.

| Table | Holds |
| --- | --- |
| `accounts` | where money sits: name, glyph, colour, opening balance |
| `categories` | what money is for, each typed income or expense |
| `txns` | one amount, its type, its category and account, a date, a note and tags |
| `transfers` | money moved between two accounts; neither income nor spending |
| `budgets` | a monthly ceiling, optionally scoped to one category, with an alert threshold |
| `goals` | a savings target, what was put aside before it was made, an optional deadline, and whether it is pinned |
| `goal_moves` | money put into a goal from an account, or taken back out |
| `people` | someone you lend to or borrow from |
| `loans` | money given to a person (positive) or received from them (negative), with or without an account |
| `bills` | something due again and again: usual amount, next due date, how often |

Five things are worth knowing before changing any of it:

- **Amounts are integers of paisa**, never doubles. `Money` owns the
  conversion in both directions, so no rounding error can reach a balance.
- **A transaction's `amount` is always positive**; `type` carries the
  direction, and `Txn.signed` is the only place that applies the sign.
- **A category cannot be deleted while transactions point at it.** The
  foreign key is `ON DELETE RESTRICT` and the repository checks first, so the
  UI can say so rather than fail.
- **Rows are updated in place, never with `ConflictAlgorithm.replace`.** SQLite
  carries that out as a delete and an insert, and the delete cascades: renaming
  an account that way erased its transactions.
- **A payment remembers its bill and due date** (`txns.bill_id`, `bill_due`),
  so deleting the latest payment makes the bill due again on that date.

`txns` is indexed on date, category and account, which is what every screen
reads it by. Schema changes go in `_migrate`; version 2 added the goal
`pinned` column and pinned whichever goal already sorted first, so an
upgrade keeps a featured goal instead of suddenly having none, version 3
added `transfers`, version 4 added
`bills` and `goal_moves`, and version 5 added `people` and `loans`. A schema
change must also teach `Backup.decode` to read files made before it.

## Decisions worth knowing

- **Currency is PKR only.** The comps show dollars; the app shows `Rs`, per the
  brief. There is no conversion logic anywhere.
- **A new install opens on a welcome**, then asks what you have and mean to
  spend, or restores a backup. Anyone updating from before there was a welcome
  skips it. *Settings → Start fresh* goes back to it, and *Load sample data*
  fills the app with six months of made-up history from a fixed seed.
- **Settings and the add/edit screens had no comps**, so they are designed in
  the same language as the three that did.

## Accessibility

Contrast figures below are WCAG ratios computed from the tokens, not eyeballed
from a screenshot.

- **Contrast.** Every foreground clears its threshold in both appearances —
  4.5:1 for text up to 17pt, 3:1 for larger or bold. White on
  the brand blue is 6.6:1 and the near-black on lime is 16:1; lime is never
  used as text on a light surface. In dark, every foreground clears 4.5:1 against both the page and
  the card.
- **Targets.** Controls keep their drawn size but sit in a hit area of at
  least 48dp, which is Material's floor and above Apple's 44.
- **Never colour alone.** A tripped budget carries an icon and the words
  "Almost at your limit" or "Over the limit", not just a coloured bar. Money in and out are
  separated by sign as well as hue.
- **Labels.** Icon-only controls carry a tooltip or a semantic label, so
  TalkBack announces them.
- **Appearance** follows the system setting by default. Settings also offers
  System / Light / Dark for anyone who wants the app to differ from their
  phone; leaving it on System is what `dark-mode.md` asks for, and that is
  the default.

Two known gaps, both deliberate rather than overlooked:

- Text scaling is capped at 1.2x in `app.dart`. Lifting the cap is one line;
  making every layout survive 2x is the real work, and the transactions
  header is the first thing that collides.
- Screen-reader coverage is partial. Home's controls are named; the other
  screens have not been walked end to end.

## What it does not do

Worth knowing before you rely on it.

- **Backups are made by hand.** *Settings → Back up now* saves one file
  wherever you choose, and nothing does it for you. The file is not encrypted:
  anyone who has it can read it.
- **Bills are not paid for you.** One that is due waits on Home and Plan until
  it is marked as paid. Reminders come between 9 and 10 in the morning, the day before
  and on the day; a bill that is late is not chased any further.
- **One currency.** Amounts are Pakistani rupees throughout, with no
  conversion anywhere.

## Shipping

The release build is currently signed with the debug key so that
`flutter run --release` works out of the box. Before publishing, create a
keystore and a `key.properties`, then point `signingConfigs.release` at it;
`key.properties` and `*.jks` are already in `.gitignore`.

`flutter build apk --release` produces a universal APK carrying three ABIs.
`flutter build apk --split-per-abi` (or an app bundle) is much smaller per
device.

### Updating a build you have already installed

There is no way to push a change into an installed release build: Flutter
compiles Dart ahead of time for release, so every change means a new APK.
Installing it over the top keeps the database and the preferences, as long as
the application id and the signing key both match — `adb install -r <apk>`, or
`flutter install --release` with the phone plugged in.

The signing key is the part that bites. While the release build is signed with
the debug key, that key lives in `~/.android/debug.keystore` on one machine:
build from a different machine and the install is rejected. Swapping in a real
keystore later has the same effect on any phone already carrying a
debug-signed build — Android refuses the upgrade, and the uninstall it forces
takes the data with it. Create the keystore before the first build you install
somewhere you care about.

While developing there is no need to reinstall at all: `flutter run` over USB
or wireless debugging hot-reloads straight onto the phone.

Bump `version:` in `pubspec.yaml` for each build you hand out. Nothing here
enforces it, but a version that never changes makes two APKs impossible to
tell apart.

## Tests

```
test/money_test.dart              formatting, grouping, parsing, compact forms
test/repository_test.dart         balances, running totals, breakdowns, budget
                                  thresholds, goal pinning and contributions —
                                  on a real in-memory SQLite database
test/migration_test.dart          updating an older file keeps every row
test/spending_plan_test.dart      Spending, Plan, goals and paying bills
test/bill_reminders_test.dart     when reminders come, and turning them on
test/welcome_test.dart            first run, and that an update skips it
test/udhaar_backup_test.dart      udhaar, backup and restore, CSV, the lock
test/month_outlook_test.dart      safe to spend, affordability, tags in notes
test/home_screen_test.dart        Home, affordability and the add sheet, and
                                  that they fit a small phone with large text
test/text_prompt_dialog_test.dart a dialog that outlives its own controller
test/rolling_amount_test.dart     the odometer on the balance: which way the
                                  digits travel, and that a settled figure is
                                  one text node again
test/settings_store_test.dart     preferences, including the fallback when a
                                  stored theme name is not one we recognise
```

Widget tests load the bundled font: the default test font measures every glyph
as a square, which invents overflows the real app never has.
