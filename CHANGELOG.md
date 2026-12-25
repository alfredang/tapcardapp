# Changelog

All notable changes to LahLah Card (iOS, called Tapcard before 1.9.0) are documented here.
Format: [Keep a Changelog](https://keepachangelog.com).

## [1.9.1] — 2026-12-26 · build 27

### What's new
- A new welcome screen: a banner that shows a personal business card and what the app does.
- The welcome and sign-in screens are now light by default. Choose Dark in Settings > Appearance to keep them dark.
- About now links to the Terms of Service.

### Changed
- `HeroBanner` (LahLah family style, as in LahLah Passport Photo) replaces the sparkles tile and headline on `WelcomeView`; the page scrolls on small iPhones and is a 680 pt column on iPad.
- `AppAppearance.shown(signedOut:)`: "System" shows light while signed out and follows the iPhone once signed in.

## [1.9.0] — 2026-12-24 · build 26

### What's new
- Tapcard is now LahLah Card, with a new name and a new icon.
- Your cards, contacts, links and sign-in stay the same. QR codes you have already shared or printed keep working.
- For Siri, say the new name: "Add an opportunity in LahLah Card".

### Changed
- App name, icon and all in-app text. Bundle ID, domain, URL scheme and storage keys are unchanged.
- `scripts/icon/make_icon.swift` generates the iOS, Android, Google Play and website icons.

## [1.8.3] — 2026-12-23 · build 25

### What's new
- People you save in Tapcard are added to your iPhone Contacts, so WhatsApp, Phone and Messages show their names.
- Tapping WhatsApp on a contact adds them first. Your existing Tapcard contacts are added too, and anyone already in your Contacts only gets the missing details.
- Turn it off, or add everyone again, in Settings > Contacts.
- Crop a photo before it's read: drag the frame's corners to keep just the contact details, then Crop to zoom in. Rotate a sideways photo, Undo, or Retake.

### App Store submission
- 1.8.2 (24) never reached users: its review was cancelled and the version renamed 1.8.3 with build 25, so this release carries both.

### Added
- `PhoneContacts` (Contacts framework): on save (`AccountStore.saveContact`), on WhatsApp taps, at launch and after the contacts list loads (`saveAll`, skips contacts copied before). Matches by the stored Tapcard id → contact identifier, then phone, then email; `NSContactsUsageDescription`.

## [1.8.2] — 2026-12-23 · build 24

### What's new
- Crop a photo before it's read: drag the frame's corners to keep just the contact details, then Crop to zoom in or Use photo.
- Rotate a photo taken with the phone sideways, Undo to go back, or Retake.
- Works when scanning a business card, photographing an email signature, and updating a contact from a photo.

### Added
- **Crop and rotate a photo before it's read**: after the shot, drag the frame's
  corners or edges to keep just the contact details (e.g. the billing block of an
  order page), then Crop to zoom in, or Use photo straight away. Rotate turns a photo
  taken with the phone sideways; Undo goes back to the photo as taken. On every
  camera capture: business cards, email signatures, and "Update from a photo".

### Fixed
- A captured photo is no longer redrawn at the screen's 3× scale (a 12 MP photo
  became a ~110 MP bitmap in memory).

## [1.8.0] — 2026-12-08 · build 23

### Added
- **Photo of an email signature**: point the camera at a signature on a computer
  screen or on paper and press the shutter; it's read like a screenshot (no card crop)
  and saved with a drawn business card. In the Contacts "Add from a signature or
  screenshot" row, the Contacts camera menu, and the Cards tab ("Someone else's —
  photo of an email signature").
- **The sender's email from the email itself**: capture the email's header (e.g.
  Gmail's "from: Natalie Oh <Natalie_Oh@kwsh.org.sg>") on its own or with the
  signature, and the sender's address is added to the contact. Your own To/Cc
  addresses are never used, and a contact already saved is updated, not duplicated.
- **Fix a wrong dictation**: ✕ clears the opportunity (or appointment topic) so you can
  say it again; swipe left on a contact's opportunity or appointment to delete it.
- **Update a contact from a photo or screenshot**: on a contact, "Update from a photo
  or screenshot" (camera, latest screenshot, Photos or paste) reads the picture and fills
  in what's new, e.g. the email from an email header or a new phone number, for you to
  check and Save. Replaced values are kept in the notes.
- **Signatures and screenshots live in the Contacts camera menu** (Photo of an email
  signature / Latest screenshot / Screenshot from Photos / Paste). The list only shows
  "You just took a screenshot — Add" for a screenshot from the last 15 minutes, once
  Photos access is allowed.
- **Contacts from a screenshot**: Contacts → camera menu → "From a screenshot" (or
  "Paste a screenshot") reads an email signature on-device, ignoring the message
  around it, and fills the contact. The card photo is a business card drawn from the
  details, which updates as you edit.
- **Opportunities** replace Tasks in Planner: title, contact, priority (High /
  Medium / Low), tags and a due date, filtered by tag. Each contact has an
  Opportunities section ("Say an opportunity") and an Appointments section
  ("Set an appointment").
- **Voice first**: the opportunity and appointment forms open listening, and what
  you say fills them in (contact from your Contacts, priority, tags, dates such as
  "next Tuesday at 3pm", duration, topic) using on-device speech and Apple
  Intelligence, with rule-based fallback. Siri: "Add an opportunity in Tapcard",
  "Set an appointment in Tapcard".
- Appointments are linked to a contact (backend `Appointment.contactId`); tasks
  carry `priority` and `tags` (backend migration 20261208090000).

### Fixed
- A misread or made-up short number ("21300") no longer replaces a saved phone
  ("6422 1300"): a number needs 7+ digits and must be in the picture.
- Card scanning: "Main: … | DID: …" is a main line and a direct line, not a
  mobile; websites keep every part ("www.kwsh.org.sg"); a landline never becomes the
  WhatsApp number.
- A card from another Tapcard account used on this phone (or one deleted on the
  website) no longer shows as a second card: when signed in, only the account's
  own cards and never-published local cards are listed.

## [1.7.0] — 2026-12-04 · build 21

### Added
- **Feedback form in About**: a Title and a Message, then Send via WhatsApp
  (+65 8866 6375) or Send via Email (enquiry@tertiaryinfotech.com); the app
  version is added to the note.
- **WhatsApp fills itself in from the mobile.** Your card's empty WhatsApp
  field is set to your mobile once (the number the WhatsApp QR already chats
  with), so the card shows a WhatsApp row that matches the QR; clearing it
  afterwards is respected. Scanned cards, new contacts and contacts opened
  for editing get the same default. Nothing can check whether a number is on
  WhatsApp (WhatsApp has no lookup API), so the mobile is the default.
- **The scanned business card is shown on the contact.** The card photo sits
  at the top of the contact's form (tap for full screen, pinch to zoom) and as
  a thumbnail in the Contacts list. It is stored with your Tapcard account, so
  it is there on a new iPhone, on Android and on the website; this phone keeps
  a copy for offline use. Photos kept only on the phone by earlier builds are
  uploaded on the next Contacts refresh.
- **Everything follows your account.** Your contact categories (names and
  order) now sync with the account too, so a new iPhone or Android phone and
  the website show the same list. Cards, contacts, leads, notes, planner and
  settings already did.
- **Settings gear on every tab** (Cards, Contacts, Planner, Analytics, About).
- **Stay signed in** (Settings → Security): every time you open the app, or
  3, 7 (default) or 30 days. When it runs out you unlock with Face ID, or sign
  in again with an email code, Apple, Google or your password. With Face ID on,
  the app no longer asks on every switch, only when the time is up; people
  who already used Face ID unlock start on "Every time" until they choose.

- **Categories for contacts.** File contacts under Work, Personal, Business,
  Clients and Investors, or your own. Tap categories on a contact's form, filter
  the Contacts list with the category bar, and add, rename, reorder or delete
  categories (the slider button). Renaming or deleting updates every contact
  in it. Categories are the contact's tags, so they show and sync on the web.

- **Company section on a contact:** Company name, Office no. and Website
  (with a button to open it). LinkedIn has its own field under Reach them.
- **Notes are now Opportunities**: follow-ups such as "Follow up to discuss
  training opportunities". When a re-scan replaces details, the old ones are
  listed under it.

- **Call, WhatsApp and Email buttons** at the top of a contact (long-press a
  contact in the list for the same). Call asks mobile or office when both are
  set; WhatsApp opens a chat with the WhatsApp number, or the mobile.
- A scanned card's mobile fills an empty WhatsApp number, and the form offers
  "Same as mobile". (iOS gives apps no way to check that a number is on
  WhatsApp; WhatsApp says so when you open the chat.)

- **Profile photo button on the Cards tab:** Use my LinkedIn photo, Choose
  from Photos, Create with Apple Intelligence, Paste image URL or Remove,
  saved straight to the card. "Use my LinkedIn photo" signs in to LinkedIn
  right in the app (one tap when Safari is already signed in to LinkedIn) and
  puts the photo on your card; no trip to the website. It shows once the
  Tapcard server has LinkedIn sign-in switched on. A card with no photo tries
  the LinkedIn photo quietly, at most once a day, once LinkedIn is connected.
- **Changes made on the website show when you come back to the app** (cards
  and settings reload on return, at most every 30 seconds), not only after a
  restart.

- **About tab** in place of the Settings tab (Settings stays on the gear at
  the top of the Cards tab): what Tapcard is, its version, links, and a
  feedback form (Title and Message) that sends by WhatsApp or email with the
  app version.
  About and Feedback are no longer in Settings.

- **Custom designs are shown as Custom.** A card whose banner is your own
  photo or made with Apple Intelligence reads "Custom" (with its thumbnail)
  in Settings → Card design, and leads the design grid as the selected
  "Custom" tile. Picking a template switches back to its artwork.

### Fixed
- **Analytics shows the right numbers.** Leads counts everyone in your Leads
  list (it counted only web-form submissions, so it showed 0), and a new
  Contacts tile counts your saved contacts. "Last 30 days" shows views, taps,
  leads and contacts. Events read "QR scans", "WhatsApp clicks", "Contact
  downloads". The numbers match the website's Analytics page.
- A degree or abbreviation on a card ("Grad.Dip", "B.Sc", "Pte.Ltd") is no
  longer read as the website: a website now needs http, www. or a real domain
  ending.
- Removing a contact's last tag now clears it on the server (an empty tag
  list used to be left out of the save).

### Changed
- **Scanning someone you already have updates them instead of adding a
  duplicate.** A scan is matched against your contacts and leads by email,
  phone or full name. The match opens with the card's new details filled in
  (a new email, phone, title, company or address) and the new card photo;
  the values it replaced are kept in the notes. "Save as a new contact
  instead" is there when the match is wrong. A matched lead moves into
  Contacts. QR scans and "Save as contact" on a lead check for duplicates too.

## [1.6.9] — 2026-11-26 · build 19

### Fixed
- **A card save no longer blanks fields it did not touch.** Every save sent
  the whole card from the copy on the device, empty fields included, so a
  copy missing the profile photo or LinkedIn link erased them on the server.
  A save now sends only the fields that were edited, and two saves in a row
  (a new photo, then a new banner) keep each other's result.

## [1.6.8] — 2026-11-19 · build 18

### Fixed
- **Saving a scanned card no longer fails with "Unauthorized".** The sign-in
  token lasts 30 days and the app never noticed when it lapsed, so every save
  was refused. Now an expired session returns to sign-in with the reason
  ("Your session has expired. Please sign in again."), and a contact you were
  saving, scanned or typed, reopens after you sign in so nothing is lost.
- Opening the app renews the session (`POST /api/mobile/token/refresh`, at most
  once a day), so people who use the app stay signed in.
- The contact form after a card scan no longer comes up dark in a light app:
  the camera screen's dark setting was leaking into the form.
- Adding or editing a contact by hand keeps the form open when the save fails,
  instead of closing it and losing what was typed.

### Added
- Settings → **Appearance**: System (the default), Light or Dark. The app has
  a dark palette matching the website's dark theme. Card designs keep their
  own colours. Kept on the device.

### App Store
- 2026-11-19: 1.6.8 (18) submitted for review.

## [1.6.7] — 2026-11-02 · build 17

### Changed
- WhatsApp QR intro reads "I have added your contact to my WhatsApp".

## [1.6.6] — 2026-10-29 · build 16

### Fixed
- **WhatsApp QR now scans.** It encodes `wa.me/<number>` with a short intro
  ("Hi Alfred, I scanned your Tapcard.") instead of the card page with `?wa=1`.
  WhatsApp's own QR scanner rejected the card URL as not a WhatsApp code, and
  the iPhone Camera left people in Safari because iOS won't open WhatsApp from
  a scripted redirect. Both now open the chat directly.

### Added
- Settings → About → **Privacy Policy** opens tapcard.tertiaryinfotech.com/privacy
  (also the App Store listing's privacy URL from 1.6.5).

### Changed
- Privacy manifest declares Contacts (people you save, including scanned cards).

## [1.6.5] — 2026-10-21 · build 15

### Added
- Scan other people's business cards into Contacts. The Cards tab's camera
  button asks whose card it is: someone else's is read on-device (with Apple
  Intelligence where available) and opens a pre-filled contact to check and
  save, synced with the web CRM; yours still creates your digital card. The
  Contacts tab has its own "Scan a business card" button next to the QR scan.

### Changed
- Apple Intelligence banner and photo: Image Playground now opens with an empty
  prompt, so you describe the image yourself (e.g. "Singapore skyline"). It no
  longer pre-fills ideas from the job title and company, which were being drawn
  into the banner as text.
- Card design: the card's button (Share my card / Save Contact) now follows the
  colour scheme you pick, like the icons do. "Match design" keeps the design's
  own button.
- The WhatsApp row on the card uses the same tinted icon as the other rows
  instead of a green badge.

### App Store
- 2026-10-21: 1.6.5 (14) submitted, then pulled from review for build 15,
  which adds scanning cards into Contacts.

## [1.6.4] — 2026-10-19 · build 13

Includes everything in 1.6.3, which was withdrawn from review before release.

### Added
- Apple Intelligence images (Image Playground, on-device). Settings → Card design
  → **Create banner** / **Create photo**, and "Create with Apple Intelligence" in
  the card editor's photo and banner menus. Ideas start from the card's design,
  job title and company and can be edited; the photo can start from your current
  one to draw your likeness. Shown only on iPhones with Apple Intelligence.
- Card design: "Use the design's banner instead" removes a custom banner.

### App Store
- 2026-10-19: 1.6.4 (13) submitted for review.

## [1.6.3] — 2026-10-19 · build 12

### Added
- Settings → Sharing → WhatsApp QR: add your own WhatsApp QR (read from a
  screenshot of WhatsApp → QR code, or paste its wa.me/qr link). The WhatsApp QR
  on the Cards tab is then the same code WhatsApp shows, so scanning adds you as
  a WhatsApp contact. Without it, the QR still opens a chat with an intro message.
  Synced with your account and tapcard.tertiaryinfotech.com/settings.

### Changed
- The WhatsApp QR has WhatsApp's look: the WhatsApp mark in the middle of a
  rounded white tile, encoded at high error correction so it still scans. The
  shared QR image matches.

### App Store
- 2026-10-19: 1.6.3 (12) submitted for review, then withdrawn and replaced by 1.6.4.

## [1.6.2] — 2026-10-18 · build 11

### Changed
- Cards tab: the "Tapcard" title is gone and your card fills the screen. It runs
  edge to edge, and its banner reaches up under the status bar, with the scan and
  settings buttons floating on it.
- "My other cards": long-press a card to edit or delete it (this was swipe).

### App Store
- 2026-10-18: 1.6.2 (11) submitted for review.

## [1.6.1] — 2026-10-16 · build 10

### Fixed
- Settings → Card design: picking a design no longer snaps back. Cards published
  while signed in now go to the signed-in account (the publish call sends the
  session token), and a card that was filed under another account (e.g. its own
  email, after an Apple sign-in) is re-published to this account on the first
  design or detail save instead of failing with "Not found".
- A failed design save now shows an alert, not a note scrolled out of view.

### Changed
- Settings no longer shows the account header (initial avatar + Apple relay email).

### App Store
- 2026-10-16: 1.6.1 (10) submitted for review.

## [1.6] — 2026-10-15 · build 9

### Added
- Settings → Card design: 20 designs and an accent colour with a live preview,
  saved instantly to the web card.
- Settings → Sharing: default country code, what the QR opens (WhatsApp / LinkedIn /
  Card) and the WhatsApp number — synced with the web via `/api/mobile/settings`.
- QR panel switcher (WhatsApp / LinkedIn / Card link); a missing LinkedIn profile or
  number can be added inline.
- Cards tab leads with your digital card and WhatsApp QR once a card exists.
- Includes the 1.5 (build 8) work: card designs, profile photo, Google sign-in,
  Face ID lock.

### Fixed
- WhatsApp QR no longer fails with "phone number shared via url is invalid": local
  numbers get the account's country code ("96983731" → +65 9698 3731); `tel:` links
  and vCards are international.
- Custom accents render the same as on the web; the legacy default violets mean
  "match design".

### App Store
- 2026-10-15: 1.6 (9) submitted for review.

## [1.1] — 2026-07-21 · build 3

### Added
- Sign in / sign up with email (one-time code or password); session token in the Keychain.
- Five-tab navigation: Cards, Contacts, Planner, Analytics, Settings.
- Contacts hub: leads inbox (save as contact / dismiss) + full contact CRUD, synced to the web CRM.
- Planner: follow-up tasks (toggle done) and appointments, synced to the backend.
- Analytics: totals, last-30-day views, per-card and per-event breakdowns.
- QR scanning (AVFoundation): reads vCard / MECARD / URL codes into a prefilled contact.
- Share tools per card: email-signature copy and a 1920×1080 virtual meeting background with QR.
- Sign out and account name in Settings.

### Notes
- NFC card emulation (Android HCE) has no iOS equivalent — share via QR instead.
- Home-screen widget deferred (needs a WidgetKit extension + separate provisioning).

### App Store submission
- 2026-07-21: uploaded build 3, created version 1.1, set metadata + what's-new, review
  demo account playreview@tertiaryinfotech.com (app now requires sign-in), submitted for review.

## [1.0] — 2026-06 · build 2

### Added
- Initial release: scan a paper business card (VisionKit + Vision OCR), review the parsed
  fields, publish a shareable digital card with QR via /api/mobile/onboard.
