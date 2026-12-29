# Earth for iOS

Native SwiftUI client for iPhone and iPad, targeting iOS 17+. Open `Earth.xcodeproj` with Xcode 16 or newer. The project uses synchronized groups and Apple frameworks only.

## Run

1. Configure the sibling earth-backend project as described in its README and run its development server on the Mac.
2. Select Earth and an iPhone simulator, then Run. Debug uses `http://localhost:3000`. The client adds `/api`. For a physical device, set the target’s `EARTH_ORIGIN` to an accessible HTTPS origin and select a signing team.
3. Use an existing test account or sign up using the configured email or SMS service. For device testing, use a separate test account if messaging encryption is enabled.

Release uses a deliberately inactive placeholder. Change `EARTH_ORIGIN` in Release and `com.example.earth` in both configurations before distribution. Keep the origin free of path components. The session uses an ephemeral cookie jar. Relaunching requires signing in again. The API expects the existing X-Earth-Client web header. Authorization decisions belong to the server.

## Screen map

| iOS source | Web features covered |
| --- | --- |
| EarthApp, Discovery | Tab shell, discovery carousel, search within loaded plans, filters, nearby results, Quickies, personal plans |
| Publishing, Community | Trip and activity forms, photo uploads, details, travelers, requests, joining, leaving and host management |
| Account, Device | Password and code sign-in, recovery, registration, profile, reviews, selfie check, policies, privacy, blocking, reporting, appearance, deletion, city lookup |
| Messages, MessageKeys, Cipher | Grouped inbox, recent conversation history, direct and group sending, server-selected messaging mode, device-only Keychain identities and peer pins |

The red accent, earth. wordmark, travel photography, illustrated covers and policy text come from earth-frontend. The app icon uses earth-blue-marble.jpg. Keep Policies.json and the registration rules version in sync with the service.

### Remaining differences

- Search filters act on the returned page. Advanced search, pagination, draft persistence, richer badges, interest editing, account contact linking, private verification and moderation screens are incomplete.
- No Magnet introductions, continuous location sharing, APNs, Google login, billing, boosts or purchase history. Location is requested on demand for city resolution. The notifications preference updates the server only.
- Chat uses foreground polling. Older-history pagination, reactions, quoting, offline delivery queues and some request-specific actions remain web features. A server configured for encrypted chat currently binds a user to the first registered key. A second device cannot import a browser’s private key. The client surfaces the conflict. A server configured for unencrypted messaging receives readable content.
- Uploaded assets, support addresses, policy copy and privacy declarations need release-owner review against actual hosting, processing and retention practices.

## Verification

On macOS, run the commands in .github/workflows/build.yml with RUNNER_TEMP set to a writable temporary directory. The checks exercise plan decoding, availability, a disposable WebCrypto message fixture, message direction and group round trips. CI also builds for the simulator and unsigned device. Linux syntax and resource validation cannot establish Swift type correctness or runtime behavior.

Before releasing, test a small iPhone and an iPad with VoiceOver, large text, light and dark mode, denied permissions, offline recovery and expired sessions. Compare against the four mobile web tabs using the same backend data. Use two test accounts to publish, request, accept, exchange messages, report, block and unblock. Check both server messaging modes separately. Test deletion only on a disposable account.

## Distribution checklist

- Set signing, bundle ID, production API and version. Archive with an SDK accepted by [App Store Connect](https://developer.apple.com/support/upcoming-requirements/).
- Validate the archive and privacy report. Confirm the privacy manifest, privacy labels, public privacy and support URLs, age rating, export compliance for messaging, photo permissions, and rights to all bundled assets.
- Check server moderation, filtering, reporting response procedures, blocking and deletion. Provide review credentials and live backend access. Review [Apple’s guidelines](https://developer.apple.com/app-store/review/guidelines/) before submission.
- Keep digital purchases disabled until a compliant purchasing flow and server entitlement verification are available.
