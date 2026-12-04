# Store submission pack — Gevurah Boxing

Everything the two stores ask for, written from what the app actually does. Items marked **HOLY** need you. Nothing here is submitted by Claude.

## 1. Names and limits

| Field | Text | Chars (limit) |
|---|---|---|
| Play title | Gevurah Boxing: Faith Fight | 27 (30) |
| Apple name | Gevurah Boxing | 14 (30) |
| Apple subtitle | Tap, block, win | 15 (30) |
| Play short description | Tap to punch, hold to block. Knock down Fear, Doubt and Pride, verse by verse. | 78 (80) |
| Apple promotional text | Tap to punch, hold to block, and knock down the struggles in your way. Free to play. | 84 (170) |
| Apple keywords | boxing,fight,bible,verse,faith,scripture,christian,knockout,punch,devotional,gloves,ring | 88 (100) |
| Full description (both) | below | 1326 (4000) |

**HOLY — decision 001 says the store title is "Gevurah Boxing: Faith Fight Game". That is 32 characters; both stores cap the name at 30.** Proposed: Play title "Gevurah Boxing: Faith Fight" (27) and Apple name "Gevurah Boxing" plus subtitle. Reply if you want a different 30-character title.

## 2. Full description

Gevurah Boxing is a boxing game about the struggles we all face.

Tap to punch. Watch your opponent wind up. Hold BLOCK at the right moment, build your power bar for a SUPER punch, and win by knockout or on the judges' scorecards.

STRUGGLES, NOT PEOPLE
Fear, Worry, Anger, Doubt, Pride and more appear as abstract shadow forms. Each one fights in its own way, and each one can be knocked down.

A VERSE FOR EVERY BOUT
Each bout opens with a verse. Earn verse cards as you overcome struggles and read them any time in your library. Verses appear only in the pauses, never over live action.

LEVEL UP
Earn XP, level up your boxer and choose his look. Open the daily chest, take on the Daily Bout, and face a boss at the end of a chapter.

CALM, STYLISED FIGHTING
No blood. Impact flashes and stars, and a defeated struggle lifts like a weight released.

FREE TO PLAY
The game is free. Ads appear on menu screens and at natural breaks, never during a fight. Optional rewarded ads give small bonuses, and you choose whether to watch. A one-time purchase removes ads. No purchase gives a gameplay advantage.

Available in English, Spanish, French, German, Portuguese, Arabic, Hindi, Chinese, Hebrew, Japanese and Korean.

For ages 13 and over. Gevurah Boxing is a game. It does not give medical, psychological or spiritual advice.

## 3. Category, audience, ratings

- Play category: Games > Sports (alternative: Games > Action). Apple primary: Games > Sports, secondary: Games > Action.
- Target audience: 13 and over (decision 001). Do not select the "children" audience or join the Families program.
- Content rating questionnaires: boxing is stylised fighting with no blood (cartoon / fantasy violence only), no gambling, no user-generated content, no chat, no location sharing, one in-app purchase (ad removal). Answer truthfully as above; the stores compute the rating.
- Price: free, with ads and one in-app purchase: `remove_ads` (non-consumable, one-time). **HOLY: create it with that exact product id in both Play Console and App Store Connect.**

## 4. Google Play — Data safety form

Google's AdMob page (developers.google.com/admob/android/play-data-disclosure, read 2026-12-04, describing Google Mobile Ads SDK 25.5.0) lists these as collected AND shared by the SDK, for advertising, analytics and fraud prevention: IP address; user product interactions (app launches, taps, video views); diagnostic information (crash logs, launch time, hang rate, energy usage); device and account identifiers (advertising ID, app set ID). The advertising ID is optional (the user can reset or delete it). Data is encrypted in transit.

| Question | Answer |
|---|---|
| Does the app collect or share user data? | Yes |
| Data collected by the app's own code | None. No accounts, no analytics, no crash service. Progress stays on the phone. |
| Data to declare (from the ad SDK) | The four items above, matched to the form's categories as the form words them (Google's page does not name the form categories). |
| Shared with third parties | Yes: Google (AdMob). Purposes: advertising or marketing, analytics, fraud prevention / security. |
| Encrypted in transit | Yes |
| Deletion | The app holds no account or server data; uninstalling deletes everything on the phone. |
| Privacy policy URL | https://gevurah.holydunamis1.workers.dev/privacy |

**HOLY: re-read Google's page when you fill the form. It says the SDK version matters and that features such as advanced reporting need extra disclosures.** The diagnostic report (Settings > Send a diagnostic report) only leaves the phone if the player sends the email, so it is not collected data.

Other Play Console answers: contains ads = Yes. App access = everything available without login. News app, government app, financial features, health = No/None. Manifest permissions: INTERNET, ACCESS_NETWORK_STATE, AD_ID (advertising ID declaration: Yes, used for advertising), POST_NOTIFICATIONS (optional daily reminder), VIBRATE, RECEIVE_BOOT_COMPLETED (re-schedules the reminder after a restart).

## 5. Apple — App Privacy and review

- Tracking: Identifiers > Device ID (advertising identifier), third-party advertising. The ATT prompt text is in Info.plist. This matches `app/ios/Runner/PrivacyInfo.xcprivacy` (NSPrivacyTracking true; DeviceID, not linked, tracking, third-party advertising).
- **HOLY: in the App Store Connect questionnaire also add what Google's iOS AdMob page lists for the SDK version in the build. Xcode's Product > Archive > Generate Privacy Report shows the combined result of all SDK manifests.**
- Age rating: "Infrequent/Mild Cartoon or Fantasy Violence"; everything else None.
- Encryption: standard HTTPS from the system only. If App Store Connect keeps asking, add `ITSAppUsesNonExemptEncryption` = false to Info.plist.
- Review notes: "No login needed. Ads are Google AdMob. The consent and tracking prompts appear on first launch where required. Remove Ads is a one-time non-consumable purchase."
- **HOLY: after the app record exists, send the numeric App Store ID (it goes in `AppConfig.appStoreId`; the Rate row on iOS stays hidden until then).**

## 6. Graphics

| Asset | File |
|---|---|
| Play icon 512x512 | store/play_icon_512.png |
| Play feature graphic 1024x500 | store/feature_graphic_1024x500.png |
| Phone screenshots (2 to 8), Apple 6.9-inch and 6.5-inch sets | **HOLY:** take real-phone screenshots on the test build (menu, ring, mid-fight, result, profile, cards) and run `tools/art/frame_shots.py`, or send them to Claude. |

## 7. Links

- Website: https://gevurah.holydunamis1.workers.dev
- Privacy policy: https://gevurah.holydunamis1.workers.dev/privacy
- Support: https://gevurah.holydunamis1.workers.dev/support (email stmakarios@gmail.com)
