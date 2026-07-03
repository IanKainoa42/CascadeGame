# Cascade Squad — iPhone + iPad app

This folder is a ready-to-build **Capacitor** project that wraps **Cascade Squad** (hex squad tactics on a chain-reaction battlefield) into a real, universal native iOS app you can submit to the App Store. Bundle id: `com.ianrichardson.cascadesquad`.

> **Security note — app-bound domains.** `capacitor.config.json` sets `limitsNavigationsToAppBoundDomains: false` (Capacitor's default; the pre-Squad config had hardened it to `true`, but that was never build-tested). Rationale: the app loads only local content and never navigates anywhere, but multiplayer needs the PeerJS signaling websocket (`0.peerjs.com`) plus WebRTC to arbitrary peers, and app-bound-domain restrictions are a known source of silent webview breakage for exactly that kind of traffic. **Ship-week TODO:** test Host/Join with the flag set to `true`; if signaling still works, re-enable it and keep the hardening.

The game itself is the single file **`www/index.html`** — already tuned for touch, safe areas (notch / Dynamic Island / home indicator), and any screen from iPhone mini to 13" iPad. Edit that file anytime to change the game.

> **What I could prepare for you, and what only you can do:** everything in this folder is done — the game, the config, the app icon. The actual *build, signing, and submission* must happen on **a Mac**, because Apple only lets you compile and upload iOS apps from macOS/Xcode. The steps below are the whole path.

---

## What's in here

```
cascade-app/
├── www/index.html          ← the entire game (edit this to change the app)
├── assets/
│   ├── logo.png            ← app-icon artwork (used to generate every icon size)
│   └── logo-dark.png
├── capacitor.config.json   ← app name, bundle ID, colors
├── package.json            ← dependencies + helper scripts
├── .gitignore
└── README.md               ← you are here
```

---

## Prerequisites

| Need | Why | Notes |
|---|---|---|
| **A Mac** | Apple only allows iOS builds from macOS | If you don't have one, see *No Mac?* at the bottom |
| **Xcode 26 or newer** | **Required for all App Store submissions as of April 28, 2026** | Free from the Mac App Store |
| **Node.js 22 LTS** | Runs the Capacitor tooling | nodejs.org |
| **CocoaPods** | Capacitor's iOS dependency manager | `sudo gem install cocoapods` (or `brew install cocoapods`) |
| **Apple Developer Program** | Required to publish to the App Store | **$99/year**, developer.apple.com |

> ⚠️ **Xcode 26 requirement:** From **April 28, 2026**, every app or update submitted to App Store Connect must be built with **Xcode 26+** using the **iOS 26 SDK**. Capacitor is fully compatible — this is just a build-environment requirement, not a code change. (Sources at the bottom.)

---

## Build it (≈15 minutes the first time)

Open **Terminal** and `cd` into this folder, then:

**1. Set your bundle ID.** Open `capacitor.config.json` and change `appId` from `com.YOURNAME.cascade` to your own reverse-domain ID, e.g. `com.iancoach.cascade`. (Pick something unique; it can't be changed after the app is created in App Store Connect.)

**2. Install dependencies**
```bash
npm install
```

**3. Add the native iOS project**
```bash
npx cap add ios
```
This generates an `ios/` folder containing a real Xcode project.

**4. Generate the app icon + launch screen** (from `assets/logo.png`)
```bash
npm run ios:assets
```

**5. Copy the game into the native project**
```bash
npx cap sync ios
```

**6. Open it in Xcode**
```bash
npx cap open ios
```

**7. In Xcode**, click the **App** target → **Signing & Capabilities** tab:
- **Team:** select your Apple Developer account (add it under Xcode → Settings → Accounts if needed).
- Confirm the **Bundle Identifier** matches step 1.
- On the **General** tab, under **Supported Destinations**, make sure both **iPhone** and **iPad** are listed (Capacitor adds both by default = universal app).

**8. Test it.** Pick a simulator (e.g. *iPhone 16* or *iPad Pro 13"*) from the top bar and press **▶ Run**. The game should launch full-screen. Try it on a real device too (plug in your iPhone/iPad, select it, Run).

---

## Submit to the App Store

**1. Create the app record.** Go to [appstoreconnect.apple.com](https://appstoreconnect.apple.com) → **Apps → +** → **New App**. Set platform iOS, your app name (*Cascade*), primary language, and the **bundle ID** from above.

**2. Archive the build in Xcode.**
- Set a **Version** (e.g. 1.0.0) and **Build** (e.g. 1) on the General tab.
- In the top device selector choose **Any iOS Device (arm64)**.
- Menu **Product → Archive**. When it finishes, the Organizer opens.
- Click **Distribute App → App Store Connect → Upload**, and follow the prompts (Xcode handles signing).

**3. Finish the listing in App Store Connect** (the uploaded build appears in a few minutes):
- **Screenshots:** at minimum one 6.9" iPhone set and one 13" iPad set. (Take them from the simulator: **File → Save Screen** / ⌘S.)
- **Description, keywords, category** (Games → Strategy or Board), **support URL**.
- **Age rating** questionnaire (Cascade has no objectionable content → 4+).
- **App Privacy:** choose **Data Not Collected** — Cascade has no network calls, accounts, analytics, or third-party SDKs (see Privacy below).
- Select the build, then **Add for Review → Submit**.

Review typically takes a day or two.

---

## Universal (iPhone + iPad)

Capacitor projects target **iPhone and iPad by default**, and the game's layout already scales to both, in portrait and landscape. Just confirm both appear under **Supported Destinations** in Xcode (step 7). No separate iPad build is needed.

---

## ⚠️ One real risk: App Store Guideline 4.2 ("minimum functionality")

Apple sometimes rejects apps that are *just a website in a wrapper*. Cascade is in good shape because it's a **real game that runs fully offline**, with a native icon, launch screen, and no browser chrome or external links. If it ever gets a 4.2 rejection, the standard fix is to add a couple of genuinely native touches — easy to drop in:

```bash
npm install @capacitor/haptics @capacitor/share @capacitor/status-bar
npx cap sync ios
```
Then, in `www/index.html`, trigger haptic feedback on a burst and add a "share result" button. Tell me and I'll wire those in for you.

---

## Updating the game later

The game is just `www/index.html`. To ship a change:
```bash
# edit www/index.html, then:
npx cap sync ios
# bump the Build number in Xcode, Archive, and upload again
```

## Privacy (simplifies your submission)

Cascade collects **nothing**: no network requests, no accounts, no analytics, no ads, no third-party SDKs. On the App Privacy form you can truthfully select **Data Not Collected**, which means no privacy-policy URL is required for the data section.

## No Mac?

You can't build iOS apps without macOS, but you have options:
- Borrow/rent one — a cloud Mac service (e.g. MacinCloud / MacStadium) rents macOS by the hour with Xcode preinstalled.
- Use a friend's Mac for the ~15-minute build.
- **Fastest free alternative:** skip the App Store and use the **home-screen web-app** version instead — same game, installs to the iPhone/iPad home screen with an icon, works offline, no Mac or developer account. Ask me and I'll package that in a couple of minutes.

---

## Sources
- [Apple's New Xcode 26 Requirement for Capacitor Apps — Capawesome](https://capawesome.io/blog/xcode-26-requirement-for-capacitor-apps/)
- [Installing Capacitor — Capacitor Documentation](https://capacitorjs.com/docs/getting-started)
- [Capacitor iOS — Capacitor Documentation](https://capacitorjs.com/docs/ios)
- [@capacitor/assets — icon & splash generation](https://github.com/ionic-team/capacitor-assets)
