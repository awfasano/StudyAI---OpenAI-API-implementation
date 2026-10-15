# AIcademy 3.1 (7) — release record

**October 15, 2026 verification:** Apple’s public U.S. App Store lookup lists **AIcademy 3.1**, with a release timestamp of September 26, 2026 at 18:56:31 UTC. The public-library reader has shipped. The [saved public lookup](artifacts/public-library-expansion-2026-10-15/app-store-lookup.json) records this read-only check; no release action was performed in this session. The submission checkpoint below is historical.

The [October 15 content expansion](Backend/public-library/editorial/EXPANSION_2026_10_15.md) published nine additional compatible packs. Catalog version 28 now has 28 packs, 327 cards, and 327 questions. All nineteen earlier packs, including the [October 10 additions](Backend/public-library/editorial/EXPANSION_2026_10_10.md), remain unchanged. This content-only addition uses the shipped 3.1 reader and required no replacement binary or submission.

## September 26 submission checkpoint

**AIcademy 3.1 (7) is submitted and Waiting for Review.** App Store Connect confirms submission on **September 26, 2026 at 1:26 AM America/New_York** (05:26 UTC, minute precision), with submission ID `9df93ea7-2436-4512-9ca8-1192104a8db6`. Manual release after approval remains selected; 3.1 has not been released. Version 3.0 (6) remains Ready for Distribution. The public-library backend and ten original study packs are deployed.

Apple previously acknowledged upload at **2026-09-26 03:42:39.735 UTC** (September 25, 23:42:39.735 EDT), and `xcodebuild -exportArchive` exited successfully. Build 7 subsequently finished processing, its export-compliance declaration was completed, and it was selected and saved in the 3.1 submission. The earlier upload receipt preserves its original processing-stage status; the [submission receipt](artifacts/release3.1-build7/submission-receipt.json) and [browser confirmation](artifacts/release3.1-build7/browser-confirmed-submission.txt) record the completed submission.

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

On September 26, nine additional reviewed [study packs](Backend/public-library/README.md) were published through the existing content tool. Catalog version 10 now contains ten packs, 111 cards, and 111 questions; each new pack is edition 1. Anonymous reads returned the exact normalized content of all nine additions, and the original starter remained unchanged. The [expansion record](Backend/public-library/editorial/EXPANSION_2026_09_26.md) preserves author/cross-review checks and publication receipts. This was a content-only addition; the already-uploaded 3.1 (7) binary and backend implementation did not change. The submitted review notes describe the expanded catalog.

One repeated request shortly after deployment received a non-JSON, zero-latency Cloud Run 401 before reaching the handler. Its exact cause is unconfirmed. Public invocation was already configured; the complete bounded rerun and subsequent native guest flow passed without code or IAM changes. Both the initial failure and successful rerun are retained in the [backend receipts](artifacts/release3.1-build7/backend/README.md).

## App Store submission

[Release metadata](RELEASE_3_1_METADATA.json) describes only implemented public-library behavior. The saved metadata matched this file after reload, and the selected build was verified as 3.1 (7). The existing six iPhone and four iPad screenshots, review credentials, prices, availability, subscription products, AI model, and privacy behavior remain in place. Manual release after approval was verified and preserved.

The signed-in App Store Connect workflow acknowledged **1 Item Submitted**. The [submission details](https://appstoreconnect.apple.com/apps/6447424277/distribution/reviewsubmissions/details/9df93ea7-2436-4512-9ca8-1192104a8db6) show the exact item **iOS App 3.1 — 3.1 (7) — Waiting for Review**. At that checkpoint, Apple's review and manual release were still pending. The October 15 public-store check above confirms that version 3.1 subsequently shipped. No replacement upload or duplicate submission is needed.

The candidate source is tagged `v3.1-build7-public-library-candidate` at `697471e1347522a694a4482954d6db8d05db1141`, with a restored and verified local Git bundle recorded in [RECOVERY.md](RECOVERY.md).

The [additional feature ideas](FEATURE_IDEAS.md) are brainstorms for a later update, not part of this candidate. Practice variations and a handwritten solution coach are the suggested starting points.
