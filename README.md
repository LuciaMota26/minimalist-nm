# NutriMate Minimalist

Personal Android diary built with Flutter and Dart. The interface and project documentation are in English.

## Development

Run `flutter pub get`, start an Android emulator and use `flutter run` from the repository root.
Run `flutter analyze` and `flutter test` at feature boundaries.

## Project documents

- [Constitution](docs/constitution.md)
- [Onyx design and prototype](docs/design.md)
- [Specification](specs/001-nutrimate-mvp/spec.md)
- [Technical plan](specs/001-nutrimate-mvp/plan.md)
- [Implementation checklist](specs/001-nutrimate-mvp/tasks.md)

## Firebase development setup

The Android app uses the independent minimalist-nm-onyx project and the default Firestore database in eur3. Use a Firebase CLI session with project access. Restore the ignored Android configuration after cloning with:

```powershell
firebase apps:sdkconfig ANDROID 1:734466380825:android:a9c5fcd9bcefa04d244688 --project minimalist-nm-onyx --out android/app/google-services.json
```

Debug builds use App Check's debug provider. Register each development device privately in App Check. Never commit a debug token. Release builds select Play Integrity and require a properly signed and registered app before enabling enforcement. Anonymous Auth retains the identity across normal restarts. Clearing app storage or reinstalling may make the diary inaccessible.

Run the owner-isolation checks with Node, Java and the Firebase CLI:

```powershell
firebase emulators:exec --project demo-onyx --only "auth,firestore" "node tool/check_rules.mjs"
```

The test uses only local emulators. Deploy rules explicitly to minimalist-nm-onyx after tests pass. Rules cover the owner's creation marker, typed water events and immutable daily dishes. Swipe left on a dish title to delete it. Undo restores that same dish on its original date. Extend schemas and tests as new features land.

## Android emulator troubleshooting

If Pixel_10 shows a black screen after installation, close that virtual device and cold boot it with software graphics. This worked on the Android 37.2 emulator without changing Flutter rendering or clearing device data.

```powershell
& "$env:LOCALAPPDATA\Android\Sdk\emulator\emulator.exe" -avd Pixel_10 -no-snapshot-load -gpu software
```

Wait for the launcher before running Flutter. The first Firebase connection may show a loading indicator.

## Meal estimates

Firebase AI Logic uses the Gemini Developer API with App Check. The default model is gemini-3.5-flash-lite. To test another compatible multimodal model, use flutter run --dart-define=GEMINI_MODEL=MODEL_ID. It must support structured JSON and minimal thinking.

Opening a captured or selected image for estimation sends a normalized copy to Gemini. A correction sends the image again with the current draft and correction history. The app does not store photos in the diary. Estimates are approximate. Requests time out after 45 seconds. Retry keeps the last successful draft.
