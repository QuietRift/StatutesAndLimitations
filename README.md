# Sal (Statute & Limitations) — SwiftUI / iOS

Sal is an iPhone app that explains traffic stops, traffic laws, and drivers' rights for the state you choose. Answers come from Apple's on-device language model, so questions and replies never leave the phone. Michigan is the only state enabled so far.

Open **SALWelcome.xcodeproj** in full Xcode. The shared scheme is **SAL**.
There are no third-party packages and no network AI services.

## What's in the app

- **Welcome and state selection** (`WelcomeView`, `StateLocationManager`, `StateSelectionView`, `USState`): finds your state from one approximate location, or lets you pick it yourself.
- **Chat** (`ChatView`, `ChatModel`, `LocalAssistant`): ask Sal by typing or by voice. Replies stream in and are read aloud. Turn on the ear button for hands-free "Hey Sal".
- **Official law text** (`LawLibrary`, `LawLibrary.json`): each question is matched against bundled official law text, and the best passages are handed to the model so answers cite real sections. Sources appear as links under each answer. See "Official sources" below.
- **Rights at a stop** (`StopBriefing`): saying "I'm being pulled over" (or tapping that button in Chat), asking "what are my rights?", or asking about filming police gets a ready-made, sourced answer right away, without waiting for the model. Michigan only, English only.
- **Laws** (`LawsAtAGlanceView`, content in `LawTopics.swift`): a grid of Michigan topics. Each opens plain-language summaries, and each summary has a "Read the law" link that shows the official text from `LawLibrary.json` in a sheet. Topics and laws can be starred into Favorites (saved on the device). Each topic also has an "Ask Sal" button that sends a ready-made question to Chat.
- **History** (`HistoryView`, `ChatHistoryStore`): past conversations, saved as JSON on this device only.
- **Voice** (`SpeechServices`, `SpeechLanguage`): on-device speech recognition (`SpeechAnalyzer`) and speech output (`AVSpeechSynthesizer`) in a dozen languages.
- **Siri** (`AskSALIntent`): "Hey Siri, ask Sal" answers through Siri and saves to History.
- **CarPlay** (`CarPlaySceneDelegate`): a voice-first CarPlay screen with quick questions.

## Requirements

- The project's deployment target is iOS 17, so onboarding runs there.
- Chat, voice input, Siri and CarPlay answers need **iOS 26** and an Apple Intelligence-capable device with Apple Intelligence turned on. On anything else, Chat shows why it is unavailable instead of answering.
- CarPlay needs a CarPlay entitlement from Apple added to the target. The project does not include an entitlements file yet, so the CarPlay screen will not appear until one is added.

## Run it

1. Open the project, choose an iPhone simulator or connected iPhone, and select your signing team under **Signing & Capabilities**.
2. The bundle identifier is `com.tusken.sal`. Change it if you sign with a different team.
3. Run. The welcome screen follows the device's light/dark appearance. The Light, Dark and Large text previews are in `WelcomeView.swift`.

After a state is confirmed, `SALApp.swift` opens `MainTabView` (Chat, Laws, History). The welcome screen is not shown again.

## Privacy

See [PRIVACY.md](PRIVACY.md). This is the privacy policy URL to give App Store Connect.

## Add the onboarding to an existing app instead

This section covers only the welcome and state-selection flow. Copy these files into your app target:

- `WelcomeView.swift`
- `StateLocationManager.swift`
- `StateSelectionView.swift`
- `USState.swift`
- `Assets.xcassets/WelcomeRoad.imageset`

Keep your existing `@main` App; **do not also add SALApp.swift**. In its root view, route into the welcome screen:

```swift
@AppStorage("sal.onboardingCompleted.v1") private var completed = false
@AppStorage("sal.selectedState") private var stateCode = "MI"

// Inside body:
if completed {
    YourHomeView() // Replace with your actual next screen.
} else {
    WelcomeView { state in
        stateCode = state.rawValue
        completed = true
    }
}
```

Add the following keys to your target's Info settings (the included project already has them):

| Key | Type | Value |
|---|---|---|
| NSLocationWhenInUseUsageDescription | String | Sal uses your approximate location to identify your state so you can choose the traffic-law information you want to view. You can also choose a state manually. |
| NSLocationDefaultAccuracyReduced | Boolean | YES |

The full app also uses these keys, which are already in `SAL/Info.plist`:

| Key | Purpose |
|---|---|
| NSMicrophoneUsageDescription | Asking Sal questions out loud |
| NSSpeechRecognitionUsageDescription | Turning spoken questions into text on the device |
| UIApplicationSceneManifest (CarPlay scene) | Connects `CarPlaySceneDelegate` |

Merge the included `PrivacyInfo.xcprivacy` UserDefaults declaration into your existing privacy manifest if you already have one. Its `CA92.1` reason covers settings readable only by this app. Reassess the full app's privacy details when adding features or SDKs.

## Official sources

Sal doesn't rely on the model's memory of the law. `SAL/LawLibrary.json` holds official text, and `LawLibrary` picks the passages that fit each question (on the device, with no network). The model is told to answer from those passages and to say when they don't cover the question.

| Source | What Sal uses | How it's pulled |
| --- | --- | --- |
| [Michigan Legislature](https://legislature.mi.gov/documents/mcl/) | Michigan Vehicle Code (MCL 257), Penal Code, Code of Criminal Procedure, search warrants, concealed pistol licenses, marijuana act, no-fault insurance, Michigan Constitution art. I §§ 11, 17, 20 | Official XML files the Legislature publishes for automated use |
| [National Archives](https://www.archives.gov/founding-docs/bill-of-rights-transcript) | U.S. Constitution, 4th, 5th, 6th and 14th (§ 1) Amendments | Official transcription pages |
| [Michigan State Police](https://www.michigan.gov/msp/services/safetytips/what-to-expect-during-a-traffic-stop) | What to expect during a traffic stop, and the Traffic Laws FAQ | Official pages |

None of these offers a live API for statute text. The Legislature's LITWebServices API only covers bills, legislators and meetings, so the app bundles the text and it's refreshed with a script instead of fetched at run time. That keeps answers fast, private and working offline.

To refresh the text, run this on a Mac from the repository folder, then rebuild:

```
python3 Tools/update_laws.py
```

It downloads the sources in `Tools/law_sources.json` (a few large XML files, one request per second as the Legislature asks, so it takes a minute or two) and rewrites `SAL/LawLibrary.json`. Check the diff before shipping: it shows exactly which statute text changed. To cover another section, add it to `Tools/law_sources.json` with a few plain-language keywords people would use when asking about it.

## What happens after Get Started

1. On the first request, iOS presents its real **Allow Once / Allow While Using App / Don't Allow** location dialog. iOS controls the exact button wording and presentation. The app controls the reason text through the Info key above.
2. After authorization, the app requests one approximate location and uses Apple's reverse geocoder to identify the U.S. state.
3. A sheet lets the user confirm or change the state. Approximate location can be ambiguous near state borders, so confirmation is intentional.
4. Denied/restricted permissions, unavailable location, a failed geocode, offline use or a 20-second lookup timeout lead to manual state selection. Manual selection is also available directly on the welcome screen.
5. Michigan is the only enabled content region. If another state is detected, the app explicitly says it is unsupported and lets the user deliberately choose Michigan instead. It never silently claims Michigan laws apply elsewhere.
6. Only the confirmed state code, the onboarding-completed flag and the listening language are persisted in UserDefaults. Chat history is a JSON file in Application Support with complete file protection. The app does not retain coordinates, continuously track the user, request background location, or send coordinates to a developer-owned server. Apple's geocoding service processes the location lookup.

The OS does not repeat its permission dialog after a decision. On later requests the app uses the existing permission or provides the manual route. The welcome screen itself is shown only until a state is confirmed.

## Test on an iPhone before TestFlight

- Fresh install: tap Get Started and check that the permission dialog names Sal and explains state selection.
- Allow Once and Allow While Using App: confirm the detected state, then relaunch and verify the welcome screen is skipped.
- Precise Location off: confirm the approximate result and check state selection still works.
- Don't Allow / global Location Services off: verify manual selection remains available.
- Airplane mode / failed lookup: verify the timeout or error provides manual selection without trapping the user.
- Outside Michigan or outside the U.S.: verify the support message and deliberate Michigan selection.
- Cancel the state sheet, retry, or choose manually while a lookup is pending: stale results must not change the selected state.
- Small iPhone, large Dynamic Type, VoiceOver, light and dark mode: all text must remain reachable and buttons operable.
- Chat on an Apple Intelligence device: typed and spoken questions answer, replies are read aloud, mute works, and tapping the orb stops speech.
- Chat on an older device or with Apple Intelligence off: the unavailable message shows and nothing crashes.
- Hands-free: "Hey Sal" followed by a question sends after a short pause, and listening resumes after the answer.
- Follow-ups: after an answer, a question asked within about 5 seconds needs no "Hey Sal". Silence, or "no thanks", returns to waiting for "Hey Sal".
- Intro: "Hi, I'm Sal" plays on the first launch only.
- Rights at a stop: "Hey Sal, I'm being pulled over" speaks the rights briefing at once, with sources under it. "Can I film the police?" gives the recording answer.
- Voice: with only the basic voice installed, Chat shows a tip to download an Enhanced or Premium voice. After downloading one, Sal uses it.
- Laws: tap a tile, tap "Read the law" on a summary (the sheet opens on the right passage and closes with the X), star a topic or law and find it under Favorites, and tap "Ask Sal" to switch to Chat.
- History: conversations appear, open, swipe to delete, and Clear All works.
- Siri: "Ask Sal" answers and the conversation appears in History.
- Grounding: ask about phones while driving, breath test refusals, car searches, and carrying a pistol. Each answer should name a real section, and the "Official sources" links under it should open the official text. An off-topic question should get no source links.
- For a fresh permission prompt during development, reset Location & Privacy in the device's Settings. Deleting an app alone should not be relied on to reset every permission in every testing setup.

For TestFlight you still need your Apple Developer team, registered bundle identifier, App Store Connect app record and signing. Archive a Release build for an iOS device, validate and upload it from Xcode, then install and test that build through TestFlight. This package has not been signed, archived, uploaded, or approved for distribution.

## Compatibility and verification

The source uses Swift 5 language mode. Features that need iOS 26 (`FoundationModels`, `SpeechAnalyzer`, `MKReverseGeocodingRequest`) are guarded with `#available` checks. The project has no automated tests yet, and this README has not been checked against a fresh Xcode build.

To find the state, the app uses MapKit's `MKReverseGeocodingRequest` on iOS 26 and later, and `CLGeocoder` (structured `administrativeArea`) on earlier versions, where it is not deprecated. MapKit has no structured state field, so on iOS 26 the state is read from the "City, ST" context. A country-level `region` is never treated as a U.S. state.

## Artwork

The shield/scales are native SF Symbols, so no logo bitmap is required. `WelcomeRoad.png` is a generated static photograph inspired by the supplied mockup, not a crop of the mockup and not generated inside the app. Light/dark overlays share the same asset. Replace it with your final licensed photo if preferred. The exact built-in image-generation prompt is in `Artwork.txt`.

## Apple references

- [When-in-use authorization](https://developer.apple.com/documentation/corelocation/cllocationmanager/requestwheninuseauthorization())
- [Required location purpose string](https://developer.apple.com/documentation/bundleresources/information-property-list/nslocationwheninuseusagedescription)
- [Privacy manifest required-reason APIs](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitypereasons)
- [CLGeocoder deprecation and replacement](https://developer.apple.com/documentation/corelocation/clgeocoder/reversegeocodelocation(_:completionhandler:))
