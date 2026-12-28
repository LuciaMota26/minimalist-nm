# Spec 001 — NutriMate Minimalist

Functional baseline · Onyx design approved

## Context and goal
Log meals from photos and check daily goals in a few taps. Encourage a consistent water-drinking habit.

## Users and actors
Lucía is the sole user. External services include an image analysis service and Health Connect.

## User stories
- H1. I want to log multiple dishes and correct estimates in Spanish so I can skip manual ingredient entry.
- H2. I want to track body composition and adjust my targets for activity so I can see what remains for the day.
- H3. I want to log water in one tap and receive reminders so I can build a habit.
- H4. I want to review individual metrics and an overall daily assessment so I can see whether I met my goals.

## Functional requirements (EARS acceptance criteria)
- RF-1. The system shall give most of the main screen to the diary, with a compact calorie and macronutrient chart and five button-free cards in this order — Breakfast, Brunch, Lunch, Snack and Dinner.
- RF-2. WHEN the user taps a meal card, the system shall open the camera even if the meal already contains dishes and offer gallery selection for the selected date.
- RF-3. WHEN the system analyzes a photo, it shall suggest a short English title and estimate total calories (kcal), protein, carbohydrates and fat (g) for the entire dish.
- RF-4. WHEN the user submits an optional correction in Spanish, the system shall revise the estimate and allow further corrections before confirmation.
- RF-5. WHEN the user confirms a new dish, the system shall append it to the meal without replacing other dishes or storing the photo in the diary. Saved dishes shall be read-only. To replace a dish on any date, delete it and submit a photo for a new estimate.
- RF-6. WHEN the user swipes left on a saved dish, the system shall delete only that dish, update totals for its date (including past dates) and offer Undo. WHEN the user selects Undo, the system shall restore the dish and its contribution to the totals.
- RF-7. The system shall support dated weight entries, weight history, a target weight and three goals — lose fat, maintain weight or gain muscle.
- RF-8. The system shall let the user set a body fat percentage target alongside the target weight and track progress toward each goal independently. The user shall be able to log weight without entering new circumference measurements. WHEN the required measurements are available, the system shall estimate body fat percentage. The [Fit Generation calculator](https://fitgeneration.es/calculadora/porcentaje-grasa-corporal/) uses sex, age, weight, height and neck, waist and hip measurements depending on the method.
- RF-9. WHEN profile data, activity level or fitness goal changes or the user logs weight, the system shall recalculate only automatic calorie, macronutrient and water targets. WHEN the user customizes a target in Settings, the system shall keep that base value until the user edits it or selects Reset to automatic for that target. On reset, the system shall recalculate that target using the current profile. These changes shall preserve targets for previous days.
- RF-10. The system shall integrate with Health Connect, count steps automatically and record date, type, duration and active kcal for Walking, Running, Cycling, Spinning, Strength Training, HIIT, Jump Rope, Swimming, Yoga and CrossFit.
- RF-11. WHEN an in-app calculator exists for a sport, the system shall use it. IF none exists, THEN the system shall use calories from Health Connect.
- RF-12. WHEN a workout is added, edited or deleted, the system shall recalculate the daily calorie and macronutrient adjustment without changing base targets, recorded intake or the water target. By default, the system shall automatically credit part of the additional active energy based on the fitness goal, usual activity and workout. It shall exclude activity already covered by the baseline and avoid counting overlapping steps and workouts twice. No manual configuration shall be required. Settings shall allow the user to override the compensation percentage or select Reset to automatic.
- RF-13. WHEN the user taps the single quick-add button, the system shall log the configured volume of water (250 ml by default). The user shall be able to change this volume and review past entries. Only water counts. WHEN the user swipes left on a water entry, the system shall remove only that entry and update the total for its date, even if another entry has the same time and volume.
- RF-14. The system shall offer configurable daily reminders for Weight (06:20), Breakfast (06:40), Brunch (07:20), Lunch (15:00) and Dinner (21:00). IF a matching entry already exists for that day, THEN the system shall skip that reminder.
- RF-15. WHILE water reminders are enabled, the system shall send them every two hours, by default from 06:00 through 22:00 inclusive, even after the user meets the water target.
- RF-16. The system shall show weekly and monthly charts with a binary result (Met or Not met) for each tracked goal and for the day overall. It shall show no scores, percentages or intermediate ratings for goal attainment. The system shall assess the day overall only after local day end and only if at least one dish was logged. Overall Met requires calories, protein and water all to be Met. Carbohydrate and fat results remain independent. Days without entries shall remain unassessed.

## Non-functional requirements
Android only, built with Flutter and Dart. The interface and documentation use English. Internet access is assumed. The system shall persist diary entries in a dedicated Firebase project without a visible sign-in flow.

## Edge cases
- Canceling capture or failing to analyze a photo must leave existing dishes intact.
- Repeated synchronization must not duplicate sessions or double-count workout steps.
- Check date changes, reminders for completed entries and days without data.

## Out of scope
User-facing accounts, social features, recipes, food catalogs, barcodes, pantry, diet types, language and font selectors, offline mode, editing saved dishes, manual editing of dish nutrients, manual entry of calories burned, live workout tracking, Snack reminders, averages and streaks.

## Definition of done
Write tests alongside implementation. At the end of each feature, run the relevant tests, check the covered RFs and record the results. Fix failures and rerun affected tests before marking the feature complete. For final validation, account for every RF and demonstrate the diary, corrections, synchronization, targets, reminders and statistics on Android. Verify that diary entries retain no photos.

## Technical validation
- [OPEN DESIGN DECISION] Review evidence for water targets, exercise compensation and macro allocation. Define how to handle missing or overlapping activity data and verify the rules against representative days.
- RF-16 tolerances approved in T17. Use the inclusive thresholds in [the plan](plan.md).
