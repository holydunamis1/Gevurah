# Release runbook — Gevurah Boxing

Everything is done from GitHub (Actions tab, Settings) and the store consoles; no computer toolchain is needed.

## One-time setup (Holy)

1. **Android signing key.** Create an upload keystore once (alias `Gevurah`), keep the file and passwords somewhere safe outside GitHub. Without it you can never update the app. Add repository secrets (Settings > Secrets and variables > Actions > Secrets): `ANDROID_KEYSTORE_BASE64` (the .jks file, base64), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. Enrol in Play App Signing when creating the app in Play Console.
2. **AdMob.** Create the app and 3 ad units (banner, interstitial, rewarded) per platform. Optional until the app is live: add repository **variables** `ADMOB_ANDROID_APP_ID`, `ADMOB_ANDROID_BANNER`, `ADMOB_ANDROID_INTERSTITIAL`, `ADMOB_ANDROID_REWARDED` (all four or none). With none set, release builds use Google's sample ids (test ads), which is fine for store submission. For iOS put the iOS values in Codemagic (see codemagic.yaml header).
3. **Play Console.** Create the app `com.zdmgold.gevurah`, the `remove_ads` product, fill the forms from `store/listing.md`. Optional: a service-account JSON as secret `PLAY_SERVICE_ACCOUNT_JSON` lets the workflow upload the bundle as a draft; otherwise download the .aab from the run and upload it by hand.
4. **App Store Connect / Codemagic.** Create the app record, the `remove_ads` product, an App Store Connect API key, add it in Codemagic as integration `gevurah_asc`, and connect this repository to Codemagic (`codemagic.yaml` is at the repo root).
5. **Website.** Already live at https://gevurah.holydunamis1.workers.dev (Cloudflare, deployed from branch `main`, directory `website`). After store approval replace "Coming soon" on `website/index.html` with the store links and push to `main`.

## Each release

1. Make sure `main` is green (check workflow) and decisions are written in `docs/decision.md`.
2. Raise the version in `app/pubspec.yaml` (`version: x.y.z+n`) and the same string in `AppConfig.appVersion` (a test fails if they differ). The Android build number is replaced by the run number automatically; iOS by a timestamp.
3. Run **release_android** (Actions > release_android > Run workflow, choose the track). Download `gevurah-release` (the .aab, a signed .apk, and `mapping.txt`; keep mapping.txt for reading crash stacks of that build).
4. Install the signed APK on a phone and play one bout, one chest, check ads are real ones (not "Test Ad"), then upload the .aab (or promote the draft) in Play Console: internal testing first, then production.
5. Run **ios_release** in Codemagic; the build goes to TestFlight. Test, then submit for review in App Store Connect.
6. Tag the commit (`git tag vX.Y.Z`) once both stores accept it.

## Checks before pressing submit

- Privacy page (`website/privacy.html`) still describes what the build does; change the effective date when it changes.
- Store forms match `store/listing.md`.
- Screenshots are from the current build.
- Play Console pre-launch report has no crash.

## Rollback

- Play: halt the staged rollout, or release the previous bundle with a higher version code. A bad build cannot be removed from phones that already have it, only superseded.
- iOS: remove the build from sale in App Store Connect and submit the previous version as a new build.
- Remote switch: if `AppConfig.flagsUrl` is set, a broken feature can be switched off by editing the small settings file on the website without a new build. (Empty today; set it and push the file before relying on this.)
- Website: revert the commit on `main`; Cloudflare redeploys.

## Debugging a phone problem

- Ask the player to use Settings > Send a diagnostic report (or Send a report on the error screen). The email holds app version, system, language, errors, and bout start/end lines.
- To reproduce without a phone: Actions > fight_shots runs the release APK on an emulator with a tap script (`tools/emulator/*.txt`) and publishes screenshots and crash lines to the `fight-shots` branch.
- Actions > smoke_apk does a quick start-and-tap run.

## What CI proves and does not

Proves: analysis, tests (core, providers, screens, ad map, all languages render), translation keys match, scripture data, R8 build starts and fights on an emulator. Does not prove: sound and music quality, feel, real store prompts and share sheet, real ad fill, native-speaker text quality. Those are checked by hand on the test build.
