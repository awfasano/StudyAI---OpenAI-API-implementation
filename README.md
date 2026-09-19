# StudyAI / AIcademy

Recovered native iOS app, refreshed on September 19, 2026. The app is listed publicly as AIcademy; the Xcode project and bundle identifier retain StudyAI.

## Open and run

Open `StudyAI.xcodeproj` in Xcode, select the **StudyAI** scheme, and run on an iPhone or iPad simulator. The active app uses Swift Package Manager. The old Pods, workspace, build products, and Node dependencies are recovery remnants, not required for this build. `Package.resolved` pins the dependencies used for validation.

The welcome screen offers **Try a sample**: an eight-card Biology session that works offline without an account. Sign in to use the existing Firebase-backed generation and saved library. Developer UI previews can launch a Debug build with `--preview-study-shell`; this changes the displayed screen only, supplies no authenticated user, and is unavailable in Release.

## Changes in this recovery

- Playful rounded typography, lavender/mint/peach accents, Carlisle mascot, and a simpler study setup.
- Offline flashcards with answer reveal, self-rating, a round summary, and practice of missed cards.
- Topic entered on the home screen carries into the existing generator; all six stored subject areas are reachable.
- Callable requests finish with a result or error, use a 120-second timeout, and reject malformed/empty responses.
- Generated work stays visible while history saves. History and profile listeners are scoped to the current account.
- Follow-up chat receives the study material and restores prompts after failed requests.
- Working password reset/verification, recoverable profile setup, and reliable loading dismissal.
- Recovered Firebase source and its original helper tests are preserved in `Backend/`, without environment secrets.

## Validation

Run native tests with an available simulator UUID:

```sh
xcodebuild -project StudyAI.xcodeproj -scheme StudyAI \
  -destination 'platform=iOS Simulator,id=SIMULATOR_UUID' \
  -parallel-testing-enabled NO \
  -only-testing:StudyAITests -only-testing:StudyAIUITests/StudyAIUITests \
  test CODE_SIGNING_ALLOWED=NO
```

Backend helper tests do not require credentials or a live Firebase project:

```sh
node --check Backend/functions/index.js
node --test Backend/functions/index.test.js
```

See `VALIDATION.md` for the completed checks and `RECOVERY.md` for source/archive evidence. Local test logs, simulator screenshots, and result bundles live under ignored `artifacts/`.

## Before an App Store update

This is a local development recovery, not a deployed release. No production functions, security rules, App Store settings, user accounts, or purchases were changed by the recovery work.

The following existing release gaps need explicit verification/remediation:

1. Run authenticated generation, cloud history, password reset, and interrupted-registration checks against a test Firebase project. Simulator UI checks use the offline sample and unauthenticated Debug shell.
2. Reconcile Firebase's lifetime `tokensUsed`/`tokenBudget` enforcement with the app's daily/Premium access model. The preserved rules currently allow changes to those budget fields; do not treat the copied rules as a hardened deployment. Review and test server-owned entitlements and quotas together.
3. Verify RevenueCat offerings, entitlement identity/restore behavior, cancellation, and renewals in Apple's sandbox. Existing RevenueCat setup uses an anonymous customer identity.
4. Account deletion removes Firebase Authentication access, but the recovered implementation still needs a server-side cleanup flow for saved Firestore/Storage data.
5. Confirm release metadata and signing in App Store Connect. The recovered Xcode version is older than the published 2.1 version; set an appropriate next version/build only when preparing the actual release.
6. Compare any cloud-only uncommitted source with this recovery and perform a device/iPad review. The recovered Git branch has not been proven byte-for-byte equivalent to the released binary.

Keep a committed source tag alongside every future release archive. A local Git bundle supplements this working copy; an independent off-device backup is still needed.
