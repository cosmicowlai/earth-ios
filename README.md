# Earth for iOS

Native SwiftUI client for iPhone and iPad, targeting iOS 17+. Open `Earth.xcodeproj` with Xcode 16 or newer. The project uses synchronized groups and Apple frameworks only.

## Run

1. Configure the sibling earth-backend project as described in its README and run its development server on the Mac.
2. Select Earth and an iPhone simulator, then Run. Debug uses `http://localhost:3000`. The client adds `/api`. For a physical device, set the target’s `EARTH_ORIGIN` to an accessible HTTPS origin and select a signing team.
3. Use an existing test account or sign up using the configured email or SMS service. For device testing, use a separate test account if messaging encryption is enabled.

Release uses a deliberately inactive placeholder. Set `EARTH_ORIGIN[config=Release]` and `EARTH_BUNDLE_ID` in Config/Local.xcconfig before distribution. Keep the origin free of path components. The session uses an ephemeral cookie jar. Relaunching requires signing in again. The API expects the existing X-Earth-Client web header. Authorization decisions belong to the server.

## Screen map

| iOS source | Web features covered |
| --- | --- |
| EarthApp, Discovery, CityPicker, Search | Four tabs, featured cards, location, date range, budgets, transport, ratings, group filters, pagination and personal plans |
| Publishing, Community, PlanPresentation | Trip and activity forms, 24-hour background draft recovery, gallery, itinerary, costs, travelers, requests, joining, leaving and host management |
| Account, AccountOptions, MobileContact | Registration, sign-in, recovery, contact linking, password changes, privacy, appearance, FAQ, purchase history, entitlement-backed boosts and account deletion |
| ProfileDetails, Device, Moderation | Photo and private verification, badges, interests, languages, reviews, completed trips, blocking, reporting and moderator decisions |
| Magnet | Foreground updates, permission and eligibility checks, pause, radius, release settings, Pulls, introductions and promotion to normal chat |
| Messages, ChatTools, Delivery, MessageKeys, Cipher | Inbox filters, older messages, replies, reactions, read state, requests, unsend, delete, reports, direct and group chat, encryption safety codes and queued introductions |

DM Sans and its OFL license, the city catalog, travel badge artwork, covers, photos and policies came from earth-frontend. DialingCodes.json contains country calling codes generated from the frontend’s libphonenumber-js dependency. Keep policies, registration rules, phone metadata and assets synchronized when the web app changes.

### Runtime behavior and limits

- Magnet requires an eligible account, server availability and access, location sharing, device permission and explicit opt-in. Go to Settings, enable Share city, allow location, then enable Magnet. Find Pulls in Settings or Messages. Updates run only while active, use coordinates rounded to three decimals, are throttled to ten seconds and refresh when stationary. There is no background location mode.
- The app displays existing purchases and can consume available boosts. New App Store transactions are excluded pending product IDs and server-side entitlement verification. No web checkout is embedded.
- Notifications control in-app badges. Chat and inbox updates use foreground polling. The outbox queues introductions when a peer has no registered messaging key. Ordinary failed sends retain the draft for manual retry. An encrypted account is bound to its first registered key by the existing server. Browser private keys cannot be imported automatically. Unencrypted deployments receive readable messages.
- Trip filters use the API. Keyword matching, activity tags and Quickie date filters apply to loaded pages. Load more to include subsequent results. Drafts are scoped to the signed-in user, expire after 24 hours and are discarded on explicit cancellation, publication or logout.
- Deployment configuration, support addresses, policy copy, data disclosures and rights to published assets need release-owner review.

## Verification

On macOS, run the commands in .github/workflows/build.yml with RUNNER_TEMP set to a writable temporary directory. The checks exercise plan decoding, availability, a disposable WebCrypto message fixture, message direction, group round trips, Magnet eligibility and permissions, read-only conversations and encoded filter queries. CI also builds for the simulator and unsigned device. Linux syntax and resource validation cannot establish Swift type correctness or runtime behavior.

Before releasing, test a small iPhone and an iPad with VoiceOver, large text, light and dark mode, denied permissions, offline recovery and expired sessions. Compare against the four mobile web tabs using the same backend data. Use two test accounts to publish, request, accept, exchange messages, report, block and unblock. Check both server messaging modes separately. Test deletion only on a disposable account.

### Integration checks

- With two eligible test accounts and the backend Magnet feature enabled, simulate nearby coordinates. Check that each account sees a Pull, then send an introduction, accept it and reply in normal chat. Repeat with decline and block. Check that backgrounding, pausing, revoking permission and disabling Magnet stop updates. Check clear-location behavior.
- Use separate ordinary and moderator accounts to check the private selfie and report queues. Verify access restrictions, evidence, confirmation and resolution. Only use disposable fixtures.
- Check an existing entitlement, no entitlement and disabled billing. Verify receipt history and that the client never initiates a web payment.

## Distribution checklist

- Set signing, bundle ID, production API and version. Archive with an SDK accepted by [App Store Connect](https://developer.apple.com/support/upcoming-requirements/).
- Validate the archive and privacy report. Confirm the privacy manifest, privacy labels, public privacy and support URLs, age rating, export compliance for messaging, photo permissions, and rights to all bundled assets.
- Check server moderation, filtering, reporting response procedures, blocking and deletion. Provide review credentials and live backend access. Review [Apple’s guidelines](https://developer.apple.com/app-store/review/guidelines/) before submission.
- Keep digital purchases disabled until a compliant purchasing flow and server entitlement verification are available.

## Apple and Google login

Copy Config/Local.xcconfig.example to Config/Local.xcconfig. This ignored file holds public build settings only. Set EARTH_BUNDLE_ID, DEVELOPMENT_TEAM and the API origin using the URL syntax in the example. Keep private keys and web client secrets on the server.

- Enable [Sign in with Apple](https://developer.apple.com/documentation/authenticationservices/implementing-user-authentication-with-sign-in-with-apple) for the App ID and refresh the provisioning profile. Set APPLE_LOGIN_ENABLED to YES to include the entitlement. Set APPLE_APP_BUNDLE_IDENTIFIER in the backend environment to match EARTH_BUNDLE_ID.
- Create a [Google iOS OAuth client](https://developers.google.com/identity/protocols/oauth2/native-app) for this bundle ID. Use GOOGLE_IOS_CLIENT_ID in both environments. Set GOOGLE_REVERSED_CLIENT_ID in Local.xcconfig to the reversed client ID URL scheme from Google.

Build in Xcode and test on a signed device. Buttons require both local configuration and server availability. Verify cancellation, registration with consent, logout and returning login. Check Apple Hide My Email and the return from the Google browser session.
