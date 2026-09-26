# AIcademy 3.1 (7) — September 25, 2026

The public-library update has a verified signed Release archive and App Store IPA. Its two public read functions, Firestore rules, and original Calculus starter pack are deployed. **Upload and App Review submission are not yet confirmed.** App Store Connect's existing Chrome session showed 3.0/build 6 as Ready for Distribution, then expired while preparing the new version. Apple sign-in is pending; no new version creation or submission is claimed.

## Candidate and validation

- App version **3.1**, build **7**, bundle `com.waitedco.StudyAI`, team `P2HHS9CUR6`. Test target versions are unchanged.
- Native functionality matches the public-library commit `2a91c4ca`; this candidate changes only the app version settings. That implementation passed **274 native unit tests**, **140 backend tests**, **24 isolated emulator tests**, and the focused public-pack quiz UI test. The Release archive additionally passed compilation, signing, export, and artifact checks.
- Archive: [AIcademy-3.1-7.xcarchive](artifacts/release3.1-build7/AIcademy-3.1-7.xcarchive). IPA: [StudyAI.ipa](artifacts/release3.1-build7/AppStore/StudyAI.ipa), 26,650,447 bytes, SHA256 `8f2c5c7403de47650d8d4e05fe6ec5177e83ba3be0b28713c529850d85dd4202`.
- [Distribution verification](artifacts/release3.1-build7/distribution-verification.json) confirms the Apple Distribution signature, production push/App Attest entitlements, `get-task-allow=false`, iPhone/iPad support, matching app/dSYM UUIDs, public callable names in the binary, and absence of the Debug preview route. Native source did not change during the archive. Existing compiler warnings are recorded in the archive log; there were no build errors.
- A normal signed-out launch of the already-built simulator app fetched the production pack using the native Firebase SDK, displayed the offline-save badge, and completed all three questions with a 3/3 result. This used the same native implementation, with its earlier Debug version metadata; it was not the distribution IPA or a mock-library route. [Observed states](artifacts/release3.1-build7/native-live-public-library.json), [quiz screen](artifacts/release3.1-build7/native-live-quiz-results.jpg).

## Production backend

Deployed scope was exactly `functions:publicStudyLibraryList,functions:publicStudyPackGet,firestore:rules` in `studyai-a9aaf`. All **35 existing functions** retained their source/configuration hashes and update times. Both new functions are ACTIVE, use Node 22, and have public invocation with five maximum instances. The reviewed rules hash is `f1ca48f92edd0a91005c9d093f3a690f62454b0c862782dc451ae7cfb4a7dd3f`.

The original `ap-calculus-ab-polynomial-derivatives` pack is published as pack version 1/catalog version 1. It contains notes, three cards, and three questions. Anonymous and authenticated list/detail calls returned exactly the validated content; incorrect editions were rejected, and direct Firestore read/create probes were denied. No other collection content or prior function was changed.

One repeated request shortly after deployment received a non-JSON, zero-latency Cloud Run 401 before reaching the handler. Its exact cause is unconfirmed. Public invocation was already configured; the complete bounded rerun and subsequent native guest flow passed without code or IAM changes. Both the initial failure and successful rerun are retained in the [backend receipts](artifacts/release3.1-build7/backend/README.md).

## App Store preparation

[Release metadata](RELEASE_3_1_METADATA.json) describes only implemented public-library behavior. The intended review mode remains manual release after approval. Existing screenshots, prices, availability, review credentials, subscription products, AI model, and privacy behavior remain in place.

Once the Apple session is restored, finish upload/processing, create or verify version 3.1, apply the prepared description/release notes/review notes, select the processed build, preserve the existing export-compliance answers and manual-release selection, then submit for review. Read the saved state before retrying any uncertain browser action. No additional permission is needed for the submission already requested by the user.

The [additional feature ideas](FEATURE_IDEAS.md) are brainstorms for a later update, not part of this candidate. Practice variations and a handwritten solution coach are the suggested starting points.
