# Smriti (Flutter)

The Smriti app for Android and iPhone, from one Flutter codebase: drill reminders, live meditation scenes with music, Smriti Bells, Journey, Master Off, and home-screen widgets, in English, Hindi, Kannada, Tamil and Telugu. Everything stays on the phone.

| | Android | iPhone |
|---|---|---|
| Needs | Android 8.0 (API 26) or newer | iOS 17 or newer |
| File | `Smriti-x.y.z-android.apk` | `Smriti-x.y.z-ios.ipa` (unsigned) |
| App id | `app.smriti.flutter` | `app.smriti.flutter` |

## Install

Both files are on the [Releases](../../releases) page.

### Android
1. Open the `.apk` on the phone.
2. Allow installs from that app if Android asks, then tap Install.
3. Follow the first-start steps. They turn on notifications, exact timing, and opening drills directly.

It installs beside the original Kotlin app (`app.smriti`). With both installed you get every reminder twice, so turn off Reminders in one of them.

### iPhone, with a free Apple ID
1. On a computer, install [Sideloadly](https://sideloadly.io) and connect the iPhone by cable.
2. Drag the `.ipa` into Sideloadly, enter your Apple ID, and press Start.
3. On the iPhone, open **Settings › General › VPN & Device Management** and trust your Apple ID.
4. Open **Settings › Privacy & Security › Developer Mode**, turn it on and restart.

A free Apple ID signs an app for 7 days. After that, repeat step 2 with the same Apple ID; your drills and Journey are kept. If the widgets show only the Murli point and a calm yogi, the signing tool did not pass on the app group; everything else still works.

## What differs on the iPhone

iOS does not let an app take over the screen or run code at a set time, so some things work differently there.

| | Android | iPhone |
|---|---|---|
| Drill time, phone in use or locked | The drill opens full screen | A notification with sound; tap it to open the drill |
| Drill time, Smriti open | The drill opens full screen | The same |
| Smriti Bells | Sound only, up to 10 rings | A quiet notification with the bell; as many whole rings as fit in 30 seconds |
| How far ahead reminders are set | No limit | The next 64, topped up each time Smriti opens or iOS allows it in the background. If they run out, a notification asks you to open Smriti |
| Ring when silent | Yes | Not possible |
| Leaving a drill | Pauses, but locking the screen does not | Leaving or locking pauses it |
| Share & inspire | WhatsApp, Status, Instagram, more | The iPhone share sheet |

## Builds (CI/CD)

GitHub Actions does everything; no computer setup is needed.

| Workflow | When | What |
|---|---|---|
| **CI** | every push to `main` | Analyses the code, runs the tests, draws every screen (branch `ci-output`), builds the APK and the IPA |
| **CI › Run workflow** with *Publish* ticked, or a tag `v*` | when you choose | All of that, then a new release with both files |
| **Smoke test on devices** | when you choose | Runs the app on Android 8, 10 and 15 emulators and an iPhone simulator, with a real drill alarm; pictures go to `ci-smoke-android` and `ci-smoke-ios` |

To release a new version, change `version:` in `pubspec.yaml`, push, then run **CI** with *Publish* ticked.

### Signing
- The APK is signed with `android/app/test-only.keystore`. That key is public, so it is for testing only and must not be used on Google Play.
- For your own key, add these repository secrets: `SMRITI_KEYSTORE_BASE64`, `SMRITI_KEYSTORE_PASSWORD`, `SMRITI_KEY_ALIAS`, `SMRITI_KEY_PASSWORD`. A phone with the test version must uninstall it first.
- The App Store or TestFlight needs a paid Apple Developer account.

## Code

```
lib/data/      the data model and rules: schedules, modes, bells, Journey, Master Off, the iPhone reminder plan
lib/core/      saved state, translations, the bridge to the phone
lib/ui/        every screen
android/…/kotlin/app/smriti/   alarms, bells, widgets (from the Kotlin app) and the bridge
ios/Runner/Native/             reminders, sounds, live scenes and the bridge
ios/SmritiWidgets/             the three iPhone widgets
assets/live/   the scenes (HTML), their still pictures, texts, header pictures
test/          rules, and a picture of every screen
```

There are no third-party Flutter plugins. Run it locally with Flutter 3.47.9: `flutter run`.

## Still to replace
- **Bapdada Drills** in Discover are samples (`bd-…` in `assets/discover/drills.json`): the lines, steps and pictures are placeholders, and *Swadarshan Chakra* and *Light and might house* are names made up to fill the set of eight.
- The translations in `assets/i18n/extra.json` are new and need a native reader.
