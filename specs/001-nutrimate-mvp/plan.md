# 001 · Technical plan

Planning draft · [Specification](spec.md) · [Onyx](../../docs/design.md) · [Constitution](../../docs/constitution.md)

## Architecture and decisions

Build one Android Flutter app. Start with an IndexedStack shell, shared selected local date, Material 3 theme and modal sheets. Use a small ChangeNotifier per feature, injected repositories and pure Dart calculators. Avoid a second navigation or state framework for five destinations. Keep SDK calls out of widgets. Adapt the original read-only reference at NutriMate main 3bf308b, especially nutrition_calculator.dart and physical_activity_calculator.dart. Verify the actual Android SDK, Flutter and package constraints before pinning dependencies.

| Area | Decision | Reason and trade-off | Requirements |
| --- | --- | --- | --- |
| Diary | Date-keyed records and derived rollups | One source of truth makes swipe, undo and backdating consistent | RF-1–6 |
| Capture | camera with image_picker gallery and an ephemeral draft | Custom shutter layout and no permanent photo store | RF-2–5 |
| AI | Firebase AI Logic with a stable multimodal Gemini Flash model available in the chosen project, configurable model ID and App Check | Reuses the existing integration without embedding a provider secret. Requires a separate project configuration and quota check | RF-3–5 |
| Body and targets | Separate time series, versioned pure functions and daily snapshots | Preserves prior days when a profile changes | RF-7–9 |
| Activity | health plugin plus a narrow Android bridge if aggregation or interval data is unavailable | Prefer platform aggregates over raw step sums | RF-10–12 |
| Water and reminders | Timestamped water events, Android AlarmManager, a local receiver and local time zone scheduling | No push server. Android may delay inexact alarms | RF-13–15 |
| Progress | Derive binary results from events and target snapshots, draw dots and lines with CustomPainter | No analytics backend or chart dependency | RF-16 |

## Data contracts

Use stable IDs for writes, local YYYY-MM-DD keys for diaries, UTC instants and original zone offsets for timed sessions. Use kg, cm, g, ml and kcal. Retain precision until display. Reject non-finite values and invalid dates. Support a single weight and circumference set per day, with explicit replacement on duplicate.

- Profile stores birth date, sex coefficient, height, usual non-workout activity, fitness goal, weight and body fat goals, quick volume, per-target overrides and optional exercise percentage.
- Day stores profile revision, formula version, resolved base targets and applicable adjustment policy. Recalculate today and future dates on edits. Resolve backdated entries from the effective revision for that date. Flag missing baselines as unknown. Recompute the exercise delta for the affected day only.
- Dish stores ID, day, category, English title, energy and three macros. Water stores ID, day, timestamp and actual volume. Changing quick add leaves old volumes intact.
- Weight and measurements have independent dates. Store raw circumferences, height at measurement, method version and estimated percentage. A weight-only entry never invents new circumference readings.
- Workout stores source, external ID, start/end, sport, intensity, distance if present, active energy, method and sync status. Store daily step aggregates separately. Keep deletion markers for ignored imports.
- Reminder stores kind, enabled flag, local time and optional end time. Use deterministic IDs per date and slot.

## Capture and data flow

Keep the original image, current estimate and correction context only during the draft. Send image bytes to the configured AI provider for analysis. Explicitly request an English title and numeric kcal, proteinG, carbsG and fatG for the entire dish, with a non-food response. Validate schema and nonnegative values. Treat corrections as edits to the current proposal. Reject stale replies. On failure allow retry. Commit once by draft ID. Release temporary app-owned files on save, cancel and failed-session cleanup. Never delete a gallery original. Exclude images from logs and diary storage. Provider processing is separate from local retention.

## Integration checks

Request only the Health Connect read permissions needed for supported sessions, steps, active energy and optional distance. Sync on foreground and refresh. Read steps using the aggregate API. Match source and record ID first, then reconcile overlapping equivalent imports against manual sessions. Never sum two sources for the same workout. Split overnight durations at local midnight. Mark missing energy pending instead of treating it as zero. Keep manual logs usable if permission is denied.

Schedule local occurrences for Weight 06:20, Breakfast 06:40, Brunch 07:20, Lunch 15:00 and Dinner 21:00. Cancel matching remaining alerts after a save. Restore future alerts on deletion of the last matching entry. Water runs from 06:00 through 22:00 every two hours, nine slots, independently of consumption. Refresh on preference changes, reboot, time zone changes and app resume. Use ongoing daily schedules with date-specific exceptions so reminders continue without reopening the app. Request notification permission where required. Document delivery delays on the test device.

## Verification

Write tests during each feature and execute the relevant group once the feature is complete. Use a fixed clock, fake AI, deterministic activity fixtures and a test repository. Run flutter analyze and flutter test at integration. Validate camera, gallery, permissions, background alerts and Health Connect on Android. Record RF-by-RF outcomes and unresolved failures before release.

## References

- [Structured AI output](https://firebase.google.com/docs/ai-logic/generate-structured-output) and [App Check](https://firebase.google.com/docs/ai-logic/security-checklist)
- [Health Connect aggregation](https://developer.android.com/health-and-fitness/health-connect/aggregate-data)
- [Android alarms](https://developer.android.com/develop/background-work/services/alarms) and [notification permission](https://developer.android.com/develop/ui/views/notifications/notification-permission)

## Persistence · RF-1–16

Use Cloud Firestore with [anonymous Firebase Auth](https://firebase.google.com/docs/auth/flutter/anonymous-auth). On launch reuse the current UID or establish it once without login UI. Use users/{uid} with day, event, profile revision and preference subcollections. Restrict reads and writes to the authenticated owner, deny anonymous access to other paths, validate types and test with two UIDs in the emulator. Never use public rules. Use only the dedicated [NutriMate Minimalist](https://console.firebase.google.com/project/minimalist-nm-onyx/overview) project (minimalist-nm-onyx). Never target NutriMateHCI. Batch related writes. Show pending or failed saves and retry with the same ID.

Anonymous access persists across normal restarts. Clearing app data, losing the device or reinstalling can lose access to the original UID. Cloud storage alone does not provide account recovery. Do not silently interpret a new empty account as a successful restore. Establish a recovery or export option before relying on long-term history.

## Calculation decisions and validation gates

These are product estimates for an adult profile. The numerical policies below are proposals pending validation, not clinical targets. Keep all policy constants together. Do not infer defaults from the prototype.

1. Estimate resting kcal/day using [Mifflin–St Jeor](https://pubmed.ncbi.nlm.nih.gov/2305711/) with kg, cm and completed years. Use 10 × kg + 6.25 × cm − 5 × age + coefficient (+5 or −161). Multiply by the original activity factor mapped to ordinary activity excluding recorded workouts. Reference goal multipliers are 0.85, 1 and 1.10 for loss, maintenance and muscle gain. Version 1 uses the factors from NutriMate 3bf308b (low 1.2, light 1.375, moderate 1.55, high 1.725) for adults. Save dated snapshots on startup and atomically with profile and weight changes. Use the latest prior baseline for intervening days and leave dates before the first baseline unknown. Original macro energy shares are 25/45/30 with 4/4/9 kcal per gram. Resolve custom base kcal first, then individual overrides. Warn about conflicting totals without overwriting manual choices.
2. Follow the [Fit Generation circumference method](https://fitgeneration.es/calculadora/porcentaje-grasa-corporal/) using neck, waist, height and hips for the female equation. Verify units, measurement sites and two known results against the [published equation](https://fitgeneration.es/wp-content/uploads/2023/06/Imagen22.png) before shipping. Reject impossible inputs and never substitute the demo percentage.
3. [EFSA water references](https://doi.org/10.2903/j.efsa.2010.1459) cover water in food and all beverages. They cannot directly determine an individual plain-water target. For adults, multiply the female or male reference (2,000 or 2,500 ml respectively) by the plain water share explicitly selected in Settings. Keep it editable and constant across workouts. Do not invent a height or weight correction. Confirm the share during setup before scoring water.
4. Calculate net active kcal as (MET − 1) × 3.5 × kg × minutes / 200 for supported calculators. Verify sport-specific inputs in the reference code. Use Health Connect active kcal only as fallback for unsupported calculators. Steps remain informational because routine movement is in the baseline. Exclude duplicated sessions and subtract only overlapping usual activity above rest. If the overlap cannot be determined, flag the estimate for review.
5. Apply one partial credit to eligible active kcal. [Compensation research](https://pubmed.ncbi.nlm.nih.gov/34453886/) does not establish a personal percentage per workout. The editable app heuristic is 25%, 40% or 50% for loss, maintenance or gain, respectively, with activity level reflected in the baseline and session intensity reflected in eligible energy. The percentages are estimates. Spread the above-rest baseline evenly over 1,440 minutes as a proxy for usual movement. Split workouts at every start and end, keep the highest active kcal rate in each segment and subtract the usual rate with a floor of zero. Flag overlapping sessions for review. Without a usable profile, weight or calorie target, show pending and leave the base unchanged. A dated manual adjustment (0–100%) replaces the fraction. Derive the daily result from the dated base and reconciled sessions whenever they change. Support reset. Scale daily macro budgets by adjusted kcal divided by base kcal. Preserve saved base overrides. Never subtract exercise from intake or adjust water.
6. Score at local day end only if at least one dish exists. Overall Met requires calories, protein and water all Met. Carbs and fat are independent. With a valid target and no water entries, recorded water is zero. Missing targets stay unassessed. Recalculate after historical edits. Approved inclusive display tolerances are ±10% for calories, at least 90% for protein, ±20% for carbs and fat, and the full water goal. Test inclusive boundaries. These are UI tolerances only.

### Acceptance fixtures

| Scenario | Expected behavior |
| --- | --- |
| 2,000 base kcal, 500 eligible active kcal, explicit 40% override | 2,200 kcal, macro budgets ×1.10, water unchanged |
| Same workout imported twice, steps overlap | Same adjustment as a single session |
| Weight changes while protein is manual | Automatic targets refresh, manual base protein persists, yesterday stays unchanged |
| Lunch only, before midnight | No overall result |
| Closed day with food, calories/protein/water met, fat missed | Overall Met and fat Not met |
| Water only, no meals | No global result |
| New profile without measurements | No invented body fat estimate |

## T13 Android verification

Use a disposable emulator with Health Connect and synthetic data. Run `flutter run -t tool/health_smoke.dart` for the in-memory diary. This entry point reads actual Health Connect permissions and records on the device, so use a test device only.

- Check Activity before granting access. Manual workouts remain available.
- Connect and grant the four read permissions. Compare daily and hourly steps and active energy with the test source. Refresh twice and confirm stable totals.
- Revoke Distance and reopen Activity. Other granted metrics must remain available.
- Use the normal entry point for Firebase. Health Connect data is cached per selected local date, including ignored record IDs. Foreground refresh and manual refresh read that day. No background permission is requested.

On an isolated Android 37 emulator, the fixture supplied 1,234 steps and one 30-minute stationary cycling session with 222 active kcal. Both refreshes preserved these totals. Revoking Distance left the other metrics visible. Firestore access was tested separately with the rules emulator.

## T15 Android reminders

Settings → Daily reminders → Enable reminders opts in to local weight and meal alerts. Each time and switch is independent. The Android receiver schedules one inexact alarm per enabled slot, with a date-tagged notification. It schedules the next local occurrence after delivery, on boot, after an app update and when the system clock or zone changes. This keeps date exceptions available without a running Flutter engine. Device preferences and completion flags stay local. No exact alarm permission, push service or Firebase rules change is needed.

On a disposable Android emulator, run `flutter run -t tool/reminder_smoke.dart` and tap the test button. Grant permission and background the app. Avoid the last two minutes of the day. The test schedules the five slots two minutes ahead, disables dinner, logs weight, leaves one of two breakfast dishes, deletes the last brunch dish and records a snack. Only brunch and lunch should arrive. Inspect the next occurrences and notification times with `adb shell dumpsys alarm` and `adb shell dumpsys notification`. This test changes the emulator's local settings and uses an in-memory diary.

Android 37 emulator result: both expected notifications appeared in the background around 20:09:02 for the 20:08 test slot, about 62 seconds late. Android muted the second simultaneous sound. Weight and breakfast were skipped, dinner stayed disabled and all four enabled occurrences moved to the following day. Delivery time varies with device power management.

## T16 water reminders

Settings → Daily reminders → Water opens the local schedule. Pick the first time and the last occurrence in two-hour increments on the same day. Reset restores 06:00 through 22:00 without changing the switch. The global notification opt-in also applies to water. Its switch defaults to on. The receiver uses a separate identity for each local minute and ignores weight, food and hydration completion. Changing the window cancels obsolete alarms. No daily consumption, target or Firebase connection is needed to deliver an alert.

For a disposable Android emulator, run `flutter run -t tool/water_reminder_smoke.dart`. Tap Meet water goal, allow notifications and check all nine water alarms. Then tap Schedule test in two minutes and background the app. Inspect Android alarms and notifications for one delivery, rescheduling on the next day and unchanged meal and weight schedules. This changes local reminder preferences. The test uses an in-memory diary.

Android 37 emulator result: the nine default slots remained scheduled after logging 250 ml against a 250 ml goal. Changing the window to 20:14–22:14 removed obsolete alarms. The 20:14 notification was posted at 20:14:58 in the background. The 22:14 alarm remained scheduled and the first slot advanced to tomorrow.

## T17 closed days

Progress reads the selected past day or yesterday when Today is selected. Use local calendar dates, without a midnight job. Derive results from the saved dishes, water, manual workouts and previously synced Health Connect sessions for that day. Historical reads never request health permissions, reschedule notifications or write a result to Firebase.

Compare full precision totals with the dated exercise-adjusted targets. A missing core target leaves the overall result unassessed. A missing carbohydrate or fat target affects only that metric. A day without dishes stays unassessed even with water entries. With food and a water target, no drinks means zero recorded water. A read failure offers a retry.

RF-16 tests in test/day_result_test.dart cover inclusive and just-outside boundaries, local midnight, partial and empty days, missing targets, the independent overall rule, historical corrections and the expandable summary. Weekly and monthly rendering belongs to T18.

## T18 progress charts

Weekly shows Monday through Sunday. Monthly shows 30 days ending on the selected date, initially yesterday. Tap or drag across a column to inspect a closed day. Each chart shares results with the daily detail and caches reads only while Progress is open. The 320-pixel widget fixture checks all six rows, navigation, retry and date selection. Run flutter run -t tool/goal_charts_smoke.dart on a disposable Android emulator to preview both ranges with synthetic data.
