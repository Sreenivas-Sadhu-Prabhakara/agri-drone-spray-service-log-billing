# Agri-Drone Spray Service Log & Billing

An offline phone app for drone spray operators who work for hire. Walk a field's boundary with
the phone's GPS to measure the area. Log each sortie with the products in the tank, the water,
the batteries and the area sprayed. The app turns these into a **per-field, per-acre bill** and a
**running sortie-and-chemical logbook** that you can share as text and CSV.

Part of [Open MSME](https://sreenivas-sadhu-prabhakara.github.io/openmsme/) · explainer site:
<https://sreenivas-sadhu-prabhakara.github.io/agri-drone-spray-service-log-billing/>

## What it does

- **Jobs.** A job is one field for one farmer: the farmer's name and phone, village, field, crop,
  work date and your rate per acre. Every job also needs the drone's registration (UIN) and the
  remote pilot's name and Remote Pilot Certificate number. These figures are copied into the job,
  so changing your defaults later never re-prices a past bill or rewrites a log line.
- **GPS-walked boundary.** Mark each corner or bend while you walk round the sprayed area. The app
  projects the points onto a plane that touches the WGS84 ellipsoid at the field and applies the
  shoelace formula. It rounds the area once, half up, to whole milli-acres (about 4 m²). It shows
  a margin of ± perimeter × mean GPS accuracy, and it refuses an outline that crosses itself or
  has fewer than 3 distinct corners. Points from a mock-location app make the bill a draft. Every
  point and its accuracy is stored and printed on the bill, so a farmer can check them. If the
  field cannot be walked you can type the area, and the bill then says it was typed, not measured.
- **Sorties.** *Start sortie* stamps the take-off time and *End sortie* the landing time. Each
  sortie records the area sprayed (as the drone's controller reports it), batteries used, water
  in litres, and each product in the tank: trade name, CIB&RC registration number from the
  label, and quantity in ml or g. You also tick a statement that you read the label for drone
  use. The app works out dose, water and batteries per acre. Only one sortie per job can be open
  at a time.
- **Bill.** Rate × measured field area, in integer paise, rounded half up once. Payments are
  recorded against the bill, and a payment larger than the balance is refused. A job with no
  area has **no amount**, never ₹0. The bill is a **DRAFT** while a sortie is open, the area is
  missing, a point was mocked, the log holds two different corrections of one record, or the
  payments add up to more than the bill (it then says "overpaid", and the home screen keeps that
  apart from what other farmers owe). It also
  notes when the sorties add up to more or less than the field (beyond the GPS margin, or 2% when
  there is no margin). The bill is shared as plain text.
- **Logbook.** Every ended sortie across all jobs, oldest first. Each chemical gets a total, with
  ml and g never added together. A name typed two ways is matched with case, spaces and
  punctuation ignored, and both spellings are shown. A missing registration number or more than
  one registration number per name is flagged. Two CSVs are shared: sorties (one line per
  product per sortie) and chemicals. Cells starting with `= + - @` are escaped so a spreadsheet
  cannot run them.
- **Append-only log.** Nothing is edited or deleted. A correction is a new entry that names the
  entry it supersedes, with a reason, and a void works the same way. A job that still has
  sorties or payments cannot be voided, and the app names what is left. Every figure is worked
  out by replaying the log, and the result does not depend on the order the entries are in. The
  recording time is set by the app, separate from the work and payment dates you state.
- **Backup & sync, without a server.** Export the whole log as text through the share sheet, then
  import it on another phone. Import only **adds** entries the phone has not seen. It refuses the
  whole file if it is cut off, empty, miscounted, from another app, holds an entry it cannot read,
  or holds an id whose content differs from the same id on this phone. If two phones corrected the same record, the job shows
  it and stays a draft until it is settled.

Worked example (made up, also on the explainer page and in the tests): a field near Mandya,
walked as four corners 0.0006° × 0.0007° apart, measures 5,050.05 m² = **1.248 acres**. That
matches the closed-form ellipsoid area to within 0.1 m². At ₹650 per acre the bill is
**₹811.20**. After ₹500 paid, ₹311.20 is due. One sortie of 1.25 ac with 2 batteries, 10 L
water and 60 ml of Product A works out to 1.60 batteries, 8 L and 48 ml per acre.

## Who it's for

Independent kisan-drone spray operators, drone entrepreneurs and Namo Drone Didi women's
self-help groups who spray farmers' fields on hire in India. It is built for a phone in the
field: large type, big buttons, no account.

## The named rules it implements

| Rule | What the app does with it | Source (checked) |
| --- | --- | --- |
| **Drone Rules, 2021** (amended 2022 and 2023; these replaced the UAS Rules, 2021): the drone is registered with DGCA on Digital Sky, and the pilot holds a Remote Pilot Certificate | Requires the drone UIN and the RPC number on every job, copies them into the job and the logbook. It does not verify either one | Open MSME law check, 22 Dec 2026: <https://static.pib.gov.in/WriteReadData/specificdocs/documents/2026/feb/doc2026217793801.pdf>, <https://www.aaptaxlaw.com/criminal-law/drone-rules-india-penalties-no-fly-zones.html>. A draft Civil Drone (Promotion and Regulation) Bill, 2025 would replace these rules. The Ministry of Civil Aviation invited comments on it on 16 Sep 2025 ([draft](https://www.civilaviation.gov.in/sites/default/files/2025-09/Draft%20Civil%20Drone%20%28Promotion%20and%20Regulation%29%20Bill%202025.pdf)). No enactment was found in a review search on 29 Dec 2026, so check current rules |
| **Insecticides Act, 1968**: products registered by CIB&RC. **CIB&RC standard operating procedure for drone application of pesticides** | Records each product's registration number as printed on the label and the operator's statement that the label was read for drone use. It holds **no list** of products or doses approved for drone use | Draft SOP copy seen 28 Dec 2026: <https://www.acfiindia.com/home/central-notice/92.pdf> (scanned; its record-keeping clauses could not be read). The current CIB&RC approved list was **not checked**; check current rules |
| **SMAM** (Sub-Mission on Agricultural Mechanization): drone subsidy 40% for individuals (50% SC/ST, small and marginal farmers, North-East), up to 75% for FPOs, Rs 2,000/ha aid to small and marginal farmers for hired drone services | The logbook gives the sortie, area and chemical record. The app computes **no subsidy**, and these figures appear only here | PIB, stated 9 Jul 2026: <https://static.pib.gov.in/WriteReadData/specificdocs/documents/2026/jul/doc202679916301.pdf> |
| **Namo Drone Didi**: 80% of the package cost, up to Rs 8 lakh, for women's SHGs | Not computed. Approved only up to 2025-26; **an extension for 2026-27 needs confirmation** | <https://www.policybazaar.com/corporate-insurance/articles/agricultural-drone-subsidy-namo-drone-didi/> (law check, 22 Dec 2026) |

**The bill and logbook use this tool's own working layout** (all columns are defined in
`lib/domain/logbook.dart`). It is not a form prescribed by DGCA, CIB&RC or any subsidy scheme.
The app says so on the logbook screen and at the top of every CSV it shares. Check what your
auditor asks for before you submit it.

## Install and run

Flutter 3.44 or newer with Dart 3.12.

```sh
flutter pub get
flutter run                 # on a connected Android phone (GPS needs real hardware)

flutter test                # area, billing, replay, logbook, import, widget flow
flutter analyze

flutter build apk --release
```

```
lib/domain/   pure Dart, no Flutter: the rules
  fixed.dart     exact decimals, paise, acres/hectares
  geo.dart       boundary area, crossing check, GPS margin
  log.dart       entries, payloads, replay
  ops.dart       every change the app can make, and its refusals
  billing.dart   per-acre bill and its text
  logbook.dart   sortie and chemical logbook, CSV layout (the only place it lives)
  sync.dart      export and add-only import
lib/data/     shared_preferences store, GPS (geolocator)
lib/ui/       screens
test/         unit tests per rule + widget tests of the whole flow at 390×844 and text ×1.3
docs/         explainer site (GitHub Pages)
```

Dependencies: `shared_preferences` keeps the log on the phone, `geolocator` reads the GPS, and
`share_plus` hands the bill, CSV or export to your own apps. Nothing else is used at runtime.
The Android app asks for location only and has no internet permission in its release manifest.

## Privacy

The log holds farmers' names and phone numbers. It stays in this app's private storage on the
phone, where only this app can read it (and anyone who can use the unlocked phone, or a device
backup the phone makes). An export holds the same data in plain text, so anyone you send it to
can read it. The app makes no network calls.

## Scope and accuracy: what it does NOT do

- **No verification.** UIN, RPC and product registration numbers are recorded exactly as
  typed. The app does not check that a product or dose is approved for drone use. The "label
  read" tick is your statement, and it shows as `NO` in the logbook when not ticked.
- **The GPS area is only as good as the phone.** The margin (perimeter × mean accuracy) is a
  rough guide, not a survey. Mark points in order around the field. A concave field needs its
  bends marked. Points are marked by tapping; there is no continuous track recording.
- **The sortie area is the figure you type.** The app does not read the drone's flight log or
  controller. The bill always uses the walked (or typed) field area, and the sorties' sum is
  only a cross-check.
- **No GST, no subsidy calculation, no flight planning or no-fly-zone check.**
- **No automatic sync.** Phones exchange the log only when you export and import it. Import
  never overwrites, so an edited export is refused.
- **Not tamper-proof.** The app offers no edit path, but the stored file is not protected
  against someone with access to the phone's storage. There is no hash chain.
- **An unreadable saved log** is copied aside under its own key and recording stops. The app
  never starts again from an empty log over the only copy.
- **Times print in IST** (UTC+05:30) whatever the phone's time zone. The end of a sortie is the
  moment *End sortie and save* is tapped.
- Acres and hectares only (no guntha, bigha or cent). English only. Tested by automated tests
  of the real screens; not yet run on a phone in a field, and not built for iOS.

MIT licensed.
