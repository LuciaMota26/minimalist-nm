# T19 · MVP validation

The debug build passed the Android API 37 emulator walkthrough. No blocking failure remains in the tested scope. Physical camera quality, manufacturer-specific background restrictions and signed release attestation remain outside this run.

## Reproduce from the repository root

- `flutter analyze --no-pub` reported no issues.
- `flutter test --no-pub -r expanded` passed all 58 tests.
- `firebase emulators:exec --project demo-onyx --only "auth,firestore" "node tool/check_rules.mjs"` exited with code 0. These checks use local rules.
- Run the default entry point on an App Check registered debug device. Open Breakfast, select a photo, correct the portion, save, restart and swipe left. This uses live Firebase services.

## Evidence by requirement

Test names below refer to files under `test/` with the suffix `_test.dart`. Earlier Android checks are identified by task and detailed in [the plan](plan.md).

| Requirement | Evidence |
| --- | --- |
| RF-1 | Android opened the English diary with all five meals and zero totals. The calorie and macro summary changed after saving. See diary for date navigation. |
| RF-2 | Tapping Breakfast requested camera permission. The gallery icon opened Android's photo picker and the selected image appeared in preview. See capture for simulated capture paths. |
| RF-3 | Live Gemini returned Banana, 105 kcal, 1.3 g protein, 27 g carbs and 0.4 g fat. The first request failed with an unregistered emulator. Retry succeeded after temporary App Check registration. |
| RF-4 | Entering "Solo comi la mitad" produced Half a banana, 53 kcal, 0.7 g protein, 13.5 g carbs and 0.2 g fat. See estimate for repeatable response checks. |
| RF-5 | The corrected dish survived a process restart. The session and owner record were restored. No JPEG or PNG was found in the app cache after saving. See saved_dishes for multiple entries. |
| RF-6 | Swiping the saved row left removed the sample, restored zero totals and offered Undo. See saved_dishes for isolated deletion and recovery. |
| RF-7 | body covers dated weight records and profile changes. |
| RF-8 | fat_estimate covers the body fat calculation and measurement inputs. |
| RF-9 | base_targets and body cover target calculation and recalculation after input changes. |
| RF-10 | health_sync and T13 Android checks verified 1,234 steps and a single imported spinning session after repeated refreshes. |
| RF-11 | workouts exercises the ten sports and energy source selection. T13 imported 222 kcal for 30 minutes of spinning. |
| RF-12 | daily_budget covers partial workout credit, overlapping activities and recalculation on changes. |
| RF-13 | water covers quick logging, goal tracking and history. The follow-up test removes one of two identical entries on a past date and checks the remaining ID and total. |
| RF-14 | reminders and T15 Android checks verified suppression for logged weight and breakfast while brunch and lunch still fired. Delivery can lag by about a minute. |
| RF-15 | reminders and T16 verified nine water slots from 06:00 through 22:00, including after reaching the goal. |
| RF-16 | day_result and goal_charts cover closed days, thresholds, individual and overall results. T18 exercised both chart ranges on Android with fixture data. |

After mobile feedback (9502172), analysis remained clean and all 58 tests passed. The goal label changed to Lose fat without changing calculations. Visual acceptance on the personal device is pending.

The live input was [Evan-Amos's banana photograph](https://commons.wikimedia.org/wiki/File:Banana-Single.jpg). Values above describe one response. Future model outputs may vary. The temporary App Check registration was removed and its absence verified. The emulator was stopped.
