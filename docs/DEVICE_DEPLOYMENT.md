# Device deployment & the 7-day signing problem

How Palabra gets onto the owner's iPhone, why that currently has to happen every week, and
the options for making it stop (evaluated 2026-09-10, all deferred for now — the weekly
manual refresh continues).

## Current state

The app is signed with a **free Apple account** (Personal Team `UJ222S5Q7Q`, "Dmitriy
Binskyi"). Free-account provisioning profiles are hard-capped by Apple at **7 days**; after
expiry the app refuses to launch. The data is safe — expiry only blocks launching — but the
app must be re-signed and re-installed weekly.

**The one safe refresh command**, from `app/`:

```sh
flutter build ios --release && xcrun devicectl device install app \
  --device 00008130-00124DAE3C0B803A build/ios/iphoneos/Runner.app
```

Rules that are load-bearing, each learned the hard way:

- **NEVER `flutter install`.** It always does "Uninstalling old version..." — a full
  uninstall that wipes the sandbox, and the on-device Drift database is the ONLY copy of the
  user's learning progress (offline-first, no cloud). This destroyed real data once, on
  2026-08-24. `devicectl device install app` is an upgrade-in-place, like an App Store
  update; `flutter run --release` is also safe.
- **The phone must be unlocked** for any `devicectl` operation (otherwise install fails
  with `kAMDMobileImageMounterDeviceLocked`).
- Xcode occasionally logs the free Apple ID out ("No Accounts" build error) — re-sign-in
  via Xcode → Settings → Accounts.
- The user DB can be pulled for inspection or backup:
  `xcrun devicectl device copy from --device 00008130-00124DAE3C0B803A --domain-type
  appDataContainer --domain-identifier com.koolzone.palabra --source
  "Documents/palabra.sqlite" --destination /tmp/...` (the DB lives in `Documents/`, not
  `Library/Application Support` — that holds only the dictionary copy).

## Why the weekly REBUILD, specifically

Nothing in the app expires — only the **provisioning profile embedded in it**. Rebuilding
with Flutter is just the easiest way to make Xcode fetch a fresh 7-day profile and re-sign.
Any fix therefore attacks the signature, not the build.

## Options to stop the weekly chore (none taken yet)

### 1. Paid Apple Developer Program — the real fix ($99/year)

With a paid account a development-signed build installed directly on the device gets a
profile that lasts **1 year**. Rebuild once, forget about it. Also unlocks TestFlight:
upload a build once, it stays installable for 90 days, updates over the air, no cable.
Removes both the chore and the weekly window in which one wrong command can wipe the only
copy of the data. Recommended if the app is in daily use for months.

### 2. AltStore / SideStore — free, automates the re-signing

Mechanism: **AltServer** (a Mac menu-bar app) impersonates Xcode — it logs into Apple's
developer services with the free Apple ID, fetches a fresh certificate + 7-day profile,
re-signs an existing `.ipa`, and pushes it to the phone over Wi-Fi via the iTunes Wi-Fi
sync protocol. **AltStore** (an app on the phone) tracks expiry and, via Background App
Refresh whenever the phone is on the same Wi-Fi as the running AltServer, sends apps back
for re-signing before day 7 — an in-place upgrade, data preserved. The workflow becomes:
`flutter build ipa` only when the code changes; renewals happen in the background.

**SideStore** is a fork that removes the Mac-per-refresh requirement (on-device loopback
VPN + a one-time pairing file, so the phone re-signs itself anywhere). More moving parts;
occasionally breaks with iOS updates.

Caveats, in order of severity for this project:

- **AltStore modifies the bundle ID when re-signing** (appends characters; no user-facing
  control — see [SideStore issue #233](https://github.com/SideStore/SideStore/issues/233)).
  iOS would treat the AltStore copy as a *different app* with a fresh sandbox — the
  existing Drift DB does NOT carry over. Migration is a one-time surgery: pull
  `Documents/palabra.sqlite` from the old container (command above), push it into the new
  container, verify, then delete the old copy. This is the risky step and the main reason
  the option was deferred.
- The Mac must be awake, running AltServer, on the same Wi-Fi at least once every 7 days
  (unless using SideStore). Travelling >7 days without it locks the app until the next
  refresh (data survives).
- Free-account limits still apply: max **3 sideloaded apps** (AltStore itself counts) and
  **10 App ID registrations per week**.
- The Apple ID credentials are entrusted to AltServer (open source, talks to Apple
  directly).

References: [AltStore FAQ — refreshing](https://faq.altstore.io/altstore-classic/your-altstore),
[AltStore FAQ — App IDs](https://faq.altstore.io/altstore-classic/app-ids),
[AltStore on GitHub](https://github.com/altstoreio/Altstore).

### 3. Stay free, make the ritual one safe command

Wrap the safe flow above in a script (e.g. `tools/refresh-iphone.sh`) so the destructive
`flutter install` is never typed by hand, optionally with a weekly reminder. Doesn't remove
the chore — removes the thinking and most of the risk. Cheapest option; can be done any
time.

## Status

**2026-09-10 — owner decision: defer.** None of the three options adopted yet; the weekly
manual refresh (safe command above) continues. Revisit when the weekly chore gets annoying
enough or before giving the app to anyone else's device.
