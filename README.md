<div align="center">

# LahLah Card — iOS

[![iOS](https://img.shields.io/badge/iOS-18%2B-000000?logo=apple&logoColor=white)](https://developer.apple.com/ios/)
[![Swift](https://img.shields.io/badge/Swift-6.0-F05138?logo=swift&logoColor=white)](https://swift.org)
[![SwiftUI](https://img.shields.io/badge/SwiftUI-MVVM-0A84FF?logo=swift&logoColor=white)](https://developer.apple.com/xcode/swiftui/)
[![VisionKit](https://img.shields.io/badge/VisionKit-OCR-7C5CFF?logo=apple&logoColor=white)](https://developer.apple.com/documentation/visionkit)
[![XcodeGen](https://img.shields.io/badge/XcodeGen-project.yml-1389FD)](https://github.com/yonaskolb/XcodeGen)

**Scan a paper business card → get a shareable digital card in seconds.**

Point your camera at a business card. LahLah Card reads it on-device with VisionKit/Vision OCR,
sets up your account, and publishes a live digital card with a QR code — backed by the
[LahLah Card](https://tapcard.tertiaryinfotech.com) platform.

<a href="https://apps.apple.com/us/app/tertiary-tapcard/id6780261599">
  <img src="https://developer.apple.com/assets/elements/badges/download-on-the-app-store.svg" alt="Download on the App Store" height="48">
</a>

</div>

---

## Screenshots

![LahLah Card screens](screenshots/hero.png)

| Welcome | Your card | Designs | Share by QR |
|---|---|---|---|
| ![Welcome](screenshots/welcome.png) | ![Home](screenshots/home-cards.png) | ![Designs](screenshots/designs.png) | ![Result](screenshots/result.png) |

---

## What it does

1. **Scan** — a single-shot AVFoundation + Vision scanner: live edge detection, one auto-capture when the card is steady, perspective correction, and a Use photo / Retake confirm.
2. **Read** — Vision OCR extracts the text on-device; a heuristic parser sorts it into
   name, title, company, email, phone, website, address and socials.
3. **Confirm** — you review and correct the auto-filled fields (or enter them manually).
4. **Publish** — one tap creates your account and a published digital card via the LahLah Card
   backend; you get the public URL, a QR code, and login credentials saved to the Keychain.

Everything scanning/OCR is **on-device**; only the card you choose to publish is sent to
your account.

### Scan other people's cards into Contacts

The Cards tab's camera button asks **whose card it is**. Someone else's card is read the same
way (on-device OCR + Apple Intelligence) and opens a pre-filled contact to check and save —
synced with the web CRM. The Contacts tab's camera menu (beside the QR scan) has **Scan a
business card**, **Photo of an email signature**, **Latest screenshot**, **Screenshot from
Photos** and **Paste a screenshot**. A screenshot taken in the last few minutes is offered at
the top of the list ("You just took a screenshot — Add").
- **Saved to iPhone Contacts**: everyone you save in LahLah Card (and every existing contact) is added to
  your iPhone Contacts, so WhatsApp, Phone and Messages show their names. Tapping WhatsApp adds the person
  first. Someone already there only gets the missing details. Settings → Contacts turns it off or adds everyone again.
- **Crop before it's read** — after any camera shot (card, signature, "Update from a photo"),
  drag the frame's corners to keep just the contact details, **Crop** to zoom in, **Rotate** a
  photo taken with the phone sideways, **Undo**, or **Retake**; **Use photo** applies the frame.
- **Update a contact from a photo or screenshot** — on a contact, take a photo or pick a
  screenshot and what's new (an email from an email header, a new phone…) is filled in for
  you to check and Save; a short or partial number never replaces a saved one.

- **Photo of an email signature** — point the camera at a signature on a computer screen or on
  paper and press the shutter; the whole frame is read like a screenshot (no card crop).
- **From a screenshot** — reads an email signature on-device. The message around it, greetings,
  social-network labels and slogans are ignored; "Main … | DID …" becomes the person's direct
  line plus the office line. With no paper card, the contact's card photo is a business card
  drawn from the details, updating live as you edit.
- **The sender's email from the email header** — capture the header (Gmail's *from: Natalie Oh
  &lt;Natalie_Oh@kwsh.org.sg&gt;*) alone or with the signature and the sender's address goes on
  the contact. Your own To/Cc addresses are never used; a contact already saved is updated.
- **Card photo on the contact** — the scanned card is stored with your LahLah Card account
  (`/api/mobile/contacts/{id}/card-image`) and cached on the phone, so it shows on a new
  iPhone, on Android and on the website.
- **No duplicates** — a scan is matched against your contacts and leads by email, phone or
  full name; the match is updated and the replaced values are kept in its notes.
- **Categories** — Work, Personal, Business, Clients, Investors or your own; filter, rename
  and reorder them. The list syncs with the account (settings `contactTags`).
- **Company and Notes** — Company name, Office no. and Website; notes; Call, WhatsApp and
  Email buttons. WhatsApp defaults to the mobile number, never a landline.
- **Opportunities and Appointments per contact** — tap **Say an opportunity** or **Set an
  appointment** on a contact and speak; both are listed with the contact and in Planner.
  Swipe one left to delete it.

### Planner: Opportunities & Appointments, by voice

- **Opportunities** — what to pursue with whom: title, contact, priority (High / Medium /
  Low), tags and a due date; filter by tag, tick off when done.
- **Appointments** — linked to a contact, with one-tap durations and a status.
- **Speak instead of typing** — the big mic opens the form already listening. Say
  *"Explore Copilot training and projects with Natalie Oh, high priority"* or *"Meet Natalie
  next Tuesday at 3pm for an hour about Copilot training"*: on-device speech recognition and
  Apple Intelligence fill in the contact (from your Contacts), priority, tags, date, duration
  and topic. Everything else is a tap; ✕ clears a wrong dictation so you can say it again.
- **Siri** — *"Add an opportunity in LahLah Card"* or *"Set an appointment in LahLah Card"* opens
  Planner listening.

### Analytics & About

- **Analytics** — views, taps, leads (everyone in your Leads list) and contacts, all time and
  the last 30 days, per card too. Same numbers as the website (`/api/mobile/analytics`).
- **About** — version, links and a feedback form sent by WhatsApp or email. Settings is the
  gear at the top of every tab.

### Share & settings (mobile-first)

- **Smart QR** — switch between **WhatsApp** (scanning opens a chat with you, pre-filled with
  *"Hi Alfred, I have added your contact to my WhatsApp."*), **LinkedIn** (opens your profile on
  Connect) and your **card link**; the default lives in Settings.
- **Country code** — local numbers like `9698 3731` get your dialling code, so WhatsApp,
  `tel:` links and vCards connect internationally instead of failing as "invalid number".
- **Card design** — all 20 designs plus a colour scheme, with a live preview; a picked colour
  also restyles the icons and the card's button. Saves instantly to your web card.
- **Apple Intelligence images** — create the banner or profile photo with Image Playground
  (on-device), from your own prompt such as "Singapore skyline".
- **Synced with the web** — Settings read and write the same account preferences as
  [tapcard.tertiaryinfotech.com/settings](https://tapcard.tertiaryinfotech.com/settings)
  (`/api/mobile/settings`), and keep working offline.
- **Use my LinkedIn photo** — signs in to LinkedIn inside the app
  (`ASWebAuthenticationSession`, callback `tapcard://linkedin`) and puts the photo on your
  card. Shown only when the server has LinkedIn sign-in configured.
- **Stay signed in** — every launch, 3, 7 (default) or 30 days; Face ID unlocks when it lapses.
- **Appearance** — System, Light or Dark. The welcome and sign-in screens are light unless you pick Dark.

---

## Tech stack

| Category | Details |
|---|---|
| **Language / UI** | Swift 6 (strict concurrency), SwiftUI, MVVM, iOS 18+ |
| **Scanning / OCR** | AVFoundation + Vision (`VNDetectDocumentSegmentationRequest`, `VNRecognizeTextRequest`); Apple Intelligence (FoundationModels, iOS 26+) refines the parsed fields; email-signature screenshots via `SignatureReader` |
| **Voice** | Speech framework (on-device recognition, stops on a pause), FoundationModels to read the sentence, `NSDataDetector` for dates; App Intents / App Shortcuts for Siri |
| **State** | `@Observable` view models, `@MainActor` isolation |
| **Networking** | `URLSession` async/await → LahLah Card REST API |
| **Storage** | Your LahLah Card account (cards, contacts, card photos, settings); Keychain (session); Application Support (card photo cache) |
| **QR** | Core Image `CIQRCodeGenerator` |
| **Project gen** | XcodeGen (`project.yml`) |

---

## Architecture (MVVM)

```
App/          TapcardApp.swift — @main, injects AccountStore, PlannerStore;
              VoiceIntents (Siri shortcuts → VoiceLaunch)
Models/       BusinessCard (scanned/edited fields), CardTheme, PublishedCard,
              CRM (Contact, CRMTask = opportunity, Appointment)
Services/     CardScannerService (single-shot camera + crop/rotate confirm), OCRService (Vision), ContactParser, PhoneContacts (iPhone Contacts),
              AIContactExtractor (Apple Intelligence), SignatureReader (screenshots),
              SpeechRecognizer, VoiceCommandParser (+ ContactResolver, VoiceAI),
              TapcardAPI (backend onboarding), KeychainStore
ViewModels/   ScanViewModel (scan→review→publish, shared card reader), AccountStore,
              PlannerStore (opportunities + appointments)  (@MainActor @Observable)
Views/        Home, ScanFlow, ReviewCard, CardResult, SavedCardDetail, Settings (gear),
              Contacts + ContactScanFlow, Planner, Analytics, About;
              Components/ (ContactBanner, PhotoCropView, VoiceInput, …)
Utilities/    Constants (backend URL), QRGenerator (+ Color hex), DemoSupport
Resources/    Assets.xcassets (AppIcon, AccentColor), PrivacyInfo.xcprivacy
```

---

## Backend contract

The app talks to one endpoint on the [LahLah Card](https://tapcard.tertiaryinfotech.com) platform
(Next.js + Prisma + PostgreSQL on Coolify):

```
POST /api/mobile/onboard
  { fullName, email, jobTitle?, company?, mobile?, officePhone?, website?, address?, … }
→ { card: { slug, url }, isNewAccount, password? }
```

It finds-or-creates the account from the card's email and publishes the digital card in a
single round-trip, persisting to the same database the LahLah Card web app uses. After sign-in the
app uses the bearer-token `/api/mobile/*` routes (cards, contacts and card images, leads,
planner, settings, analytics, LinkedIn connect), the same data the website shows. Planner
opportunities are `/api/mobile/tasks` (with `priority`, `tags`, `contactId`) and appointments
`/api/mobile/appointments` (with `contactId`).

---

## Getting started

### Prerequisites
- Xcode 26+, iOS 18 SDK
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)

### Build & run

```bash
set -a; source .env; set +a   # Google client IDs are substituted at generate time
xcodegen generate
xcodebuild -project Tapcard.xcodeproj -scheme Tapcard \
  -destination 'platform=iOS Simulator,name=iPhone 17' build CODE_SIGNING_ALLOWED=NO
```

> The simulator has no camera, so the scan flow also offers **Enter details manually**.
> XcodeGen uses an explicit file list — run `xcodegen generate` after adding any `.swift` file.

---

## Privacy

- Scanning, OCR and parsing run **on-device** with Vision — no third-party SDKs. Signature
  photos and screenshots are read on the phone; only the contact you save (with its drawn
  card) is sent to your account.
- Voice: the microphone is used only while the mic button is on. Speech is recognised
  on-device where the iPhone supports it (otherwise by Apple's speech service), and the
  sentence is read by the on-device Apple Intelligence model; only the resulting opportunity
  or appointment is saved to your account.
- Only the card you publish (your name, contact details and email) — and the contacts you
  choose to save from other people's cards, with their card photos — are sent to your LahLah Card account; `PrivacyInfo.xcprivacy` declares this as app-functionality data, not tracking.
- Full policy: [tapcard.tertiaryinfotech.com/privacy](https://tapcard.tertiaryinfotech.com/privacy)
  — linked from the About tab and from the App Store listing, next to the
  [Terms of Service](https://www.tertiaryinfotech.com/terms).

---

## Developed by

**[Tertiary Infotech Academy Pte Ltd](https://www.tertiaryinfotech.com/)**

Companion iOS client for the [LahLah Card](https://tapcard.tertiaryinfotech.com) digital
business-card + CRM platform.

[Download LahLah Card on the App Store](https://apps.apple.com/us/app/tertiary-tapcard/id6780261599)
