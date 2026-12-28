# Onyx design guide

Approved visual direction for NutriMate Minimalist · Android · English

[Interactive prototype](prototype/Onyx.html) · [Main screens](prototype/Onyx.png) · [Secondary screens](prototype/Onyx-Flows.png)

## Visual language

Start with a pure black canvas. Give the diary the most space. Keep the numbers legible, with units in secondary text. Reserve color for useful cues. Avoid streaks, motivational scores, gradients and persistent photos.

| Role | Value | Use |
| --- | --- | --- |
| Canvas | #000000 | Screen background |
| Surface | #161617 | Cards and bottom sheets |
| Input | #232325 | Local controls |
| Primary | #F4F4F4 | Headings, values and icons |
| Secondary | #999CA0 | Units, descriptions and dates |
| Lime | #D4FC80 | Energy dial, selected tab and primary actions |
| Ice | #91D5FF | Water wave and actions on the Water tab |
| Met / Not met | #BDEE9D / #EE9086 | Binary goal marks only |
| Unassessed | #343436 | Missing or incomplete data |

Use Android system sans with tabular figures. Screen title 32 sp semibold, key figure 34–46 sp medium, section 18 sp, row 16 sp, detail 13–14 sp, tracked uppercase captions 11 sp. Use 20 dp outer gutters, 10 dp between cards, 16–20 dp padding and 20 dp corners. Use 22–24 dp outline icons. Place the bottom navigation above the system inset. Keep it fixed while content scrolls. On small screens allow scrolling and keep focused inputs above the keyboard.

## Navigation and interactions

| Destination | Layout and behavior |
| --- | --- |
| Diary | Date arrows and date picker with Today shortcut. Segmented energy dial beside three neutral macro bars. Numeric remaining or over amount. Five fixed cards from Breakfast through Dinner. Use sunrise for Breakfast and a cup for Brunch. Tap anywhere to capture another dish. Swipe a dish left to remove it and offer Undo. |
| Water | Volume above a dotted wave. One wide quick-add action, editable quantity and newest-first history. Swipe left to remove one entry. Use the same rounded, translucent red background as dish deletion. Keep reminders active after the goal. |
| Activity | Hourly step bars above workouts. Show active kcal separately from the budget adjustment. Place the kcal value between the session details and the trailing icon, matching the icon size. Tap a manual workout to edit or delete. Add via sport, duration and intensity with optional distance when relevant. |
| Progress | Weekly and monthly selector, dots or narrow bars per metric and overall, with a legend. Expand Daily goals for individual results on the selected closed date (yesterday by default). Tap Weight or Body fat for history, target and dated entry. |
| Settings | Profile, nutrition, exercise adjustment, water amount and reminder rows. Separate cards by 10 logical pixels as in the diary. Each row opens one focused sheet. Show automatic or custom state and provide a per-field reset. |

Share the selected date across Diary, Water and Activity. Disable forward navigation at today. Keep the diary date when returning from capture.

## Secondary screens

Use a charcoal bottom sheet with rounded top corners, centered grip, title and close icon. Dismiss via Back or the scrim. Dismissal discards unsaved edits. Keep the primary action full-width at the bottom of the form. Label fields above their values and show units.

1. Open a live preview with framing guides. Use a gallery icon on the left and a centered circular shutter. Keep the right slot blank. No visible Gallery or Photo labels.
2. While estimating, show a pending state and prevent duplicate submissions. Display a short English title, kcal and three macro rows. Accept Spanish corrections. Update the same preview until Save dish.
3. On failure keep the current proposal and offer Retry or Cancel. On camera denial keep the gallery available. Never show an edit action on a saved dish.
4. Distinguish missing permissions from zero steps. Show the last successful sync when stale. Present permission recovery inside the affected screen.
5. Keep empty meal cards tappable with an em dash. Leave unknown progress unassessed. Do not mark missing records as failures.

## Prototype boundary

The HTML demonstrates layout and interactions using temporary sample data. The camera, AI responses, goal calculations, charts, sync and notification delivery are illustrative. Never use sample values as production defaults or test oracles. The functional specification governs behavior.
