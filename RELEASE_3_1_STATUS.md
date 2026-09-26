# AIcademy 3.1 (7) — September 25, 2026

Apple acknowledged upload of **3.1 (7)** at **2026-09-26 03:42:39.735 UTC** (September 25, 23:42:39.735 EDT), reporting that the package was processing. `xcodebuild -exportArchive` exited successfully. **App Review submission has not occurred, and processing completion is not yet verified.** App Store Connect's Chrome session showed 3.0/build 6 as Ready for Distribution, then expired while preparing the new version. User sign-in is required to finish the review workflow; new version creation is not confirmed. The public-library backend and original Calculus starter pack are already deployed.

## Candidate and validation

- App version **3.1**, build **7**, bundle `com.waitedco.StudyAI`, team `P2HHS9CUR6`. Test target versions are unchanged.
- Native functionality matches the public-library commit `2a91c4ca`; this candidate changes only the app version settings. That implementation passed **274 native unit tests**, **140 backend tests**, **24 isolated emulator tests**, and the focused public-pack quiz UI test. The Release archive additionally passed compilation, signing, export, and artifact checks.
- Archive: [AIcademy-3.1-7.xcarchive](artifacts/release3.1-build7/AIcademy-3.1-7.xcarchive). IPA: [StudyAI.ipa](artifacts/release3.1-build7/AppStore/StudyAI.ipa), 26,650,447 bytes, SHA256 `8f2c5c7403de47650d8d4e05fe6ec5177e83ba3be0b28713c529850d85dd4202`.
- [Distribution verification](artifacts/release3.1-build7/distribution-verification.json) confirms the Apple Distribution signature, production push/App Attest entitlements, `get-task-allow=false`, iPhone/iPad support, matching app/dSYM UUIDs, public callable names in the binary, and absence of the Debug preview route. Native source did not change during the archive. Existing compiler warnings are recorded in the archive log; there were no build errors.
- The upload command repackaged and re-signed that archive. Its actual [uploaded IPA](artifacts/release3.1-build7/Uploaded/StudyAI.ipa) was preserved from the distribution pipeline: 26,650,443 bytes, SHA256 `feb8ad072c0ef369e737f6db8465932c2bb86cc1ed99da0a7080bfe921d942d8`. Its [separate verification](artifacts/release3.1-build7/uploaded-distribution-verification.json) confirms version 3.1/build 7, the distribution signature and production entitlements, and the matching app/dSYM UUID `A8B7ADA7-D1A8-389C-8F74-D9C74381B75C`. The earlier local export's ZIP hash is not presented as the uploaded ZIP's hash.
- The [upload receipt](artifacts/release3.1-build7/upload-receipt.json) and [upload log](artifacts/release3.1-build7/app-store-upload.log) preserve Apple's acknowledgement. Five nonblocking warnings concern missing symbols for prebuilt Firebase/gRPC frameworks; the app's own dSYM matches. Upload succeeded despite those warnings, as in the earlier release.
- A normal signed-out launch of the already-built simulator app fetched the production pack using the native Firebase SDK, displayed the offline-save badge, and completed all three questions with a 3/3 result. This used the same native implementation, with its earlier Debug version metadata; it was not the distribution IPA or a mock-library route. [Observed states](artifacts/release3.1-build7/native-live-public-library.json), [quiz screen](artifacts/release3.1-build7/native-live-quiz-results.jpg).

## Production backend

Deployed scope was exactly `functions:publicStudyLibraryList,functions:publicStudyPackGet,firestore:rules` in `studyai-a9aaf`. All **35 existing functions** retained their source/configuration hashes and update times. Both new functions are ACTIVE, use Node 22, and have public invocation with five maximum instances. The reviewed rules hash is `f1ca48f92edd0a91005c9d093f3a690f62454b0c862782dc451ae7cfb4a7dd3f`.

The initial rollout published `ap-calculus-ab-polynomial-derivatives` as pack version 1/catalog version 1. It contains notes, three cards, and three questions. Anonymous and authenticated list/detail calls returned exactly the validated content; incorrect editions were rejected, and direct Firestore read/create probes were denied. No other collection content or prior function was changed by that rollout.

On September 26, nine additional reviewed [study packs](Backend/public-library/README.md) were published through the existing content tool. Catalog version 10 now contains ten packs, 111 cards, and 111 questions; each new pack is edition 1. Anonymous reads returned the exact normalized content of all nine additions, and the original starter remained unchanged. The [expansion record](Backend/public-library/editorial/EXPANSION_2026_09_26.md) preserves author/cross-review checks and publication receipts. This was a content-only addition; the already-uploaded 3.1 (7) binary and backend implementation did not change. Prepared review notes now describe the expanded catalog; App Store Connect was still signed out on the follow-up check.

One repeated request shortly after deployment received a non-JSON, zero-latency Cloud Run 401 before reaching the handler. Its exact cause is unconfirmed. Public invocation was already configured; the complete bounded rerun and subsequent native guest flow passed without code or IAM changes. Both the initial failure and successful rerun are retained in the [backend receipts](artifacts/release3.1-build7/backend/README.md).

## App Store preparation

[Release metadata](RELEASE_3_1_METADATA.json) describes only implemented public-library behavior. The intended review mode remains manual release after approval. Existing screenshots, prices, availability, review credentials, subscription products, AI model, and privacy behavior remain in place.

Once the Apple session is restored, verify processing completion, create or verify version 3.1, apply the prepared description/release notes/review notes, select build 7, preserve the existing export-compliance answers and manual-release selection, then submit for review. Do not re-upload the already-acknowledged build. Read the saved state before retrying any uncertain browser action. No additional permission is needed for the submission already requested by the user.

The candidate source is tagged `v3.1-build7-public-library-candidate` at `697471e1347522a694a4482954d6db8d05db1141`, with a restored and verified local Git bundle recorded in [RECOVERY.md](RECOVERY.md).

The [additional feature ideas](FEATURE_IDEAS.md) are brainstorms for a later update, not part of this candidate. Practice variations and a handwritten solution coach are the suggested starting points.
