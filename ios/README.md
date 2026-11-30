# AISO for iPhone

A SwiftUI app (iOS 17+) over AISO's mobile API (`/api/mobile/v1`, see `src/Aiso.Web/Api/MobileApi.cs`):
scores per channel, engine answers, suggestions, technical SEO, and the content loop (review, approve,
record the published link). It never stores data of its own; the pairing token is kept in the Keychain.

## Pairing

1. In AISO, open **Security → Paired phones**, name the phone, pick its role and press **Pair a phone**.
   Viewer phones can only look; Analyst phones can also start audits and review content.
2. Copy the pairing link (`aiso://pair?server=…&token=…`). It is shown once; AISO keeps only its SHA-256.
3. In the app, tap **Paste** (or open the link on the phone). **Revoke** signs the phone out at once.

The server in the link is the address the dashboard was opened with, so pair from the address the phone can
reach (the demo tunnel, or the on-prem host name), not `localhost`.

## Build and run

```bash
xcodegen generate --spec ios/project.yml
```

```bash
xcodebuild -project ios/AISO.xcodeproj -scheme AISO -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -derivedDataPath ios/build build
```

Or open `ios/AISO.xcodeproj` in Xcode and press Run. For your own iPhone, choose your team under
*Signing & Capabilities* (a free Apple ID works for personal testing; TestFlight needs the Apple Developer Program).

Debug builds read two launch variables for Simulator testing without taps:
`SIMCTL_CHILD_AISO_PAIR_LINK` (pairs on start) and `SIMCTL_CHILD_AISO_TAB` (`summary`, `answers`, `suggestions`,
`content`, `more`).

## Through the ngrok demo tunnel

Phones can't do the tunnel's Google sign-in, so the traffic policy lets `/api/mobile/v1/` through to AISO, which
accepts only a paired phone's token there. Every other path still needs the Google sign-in.
