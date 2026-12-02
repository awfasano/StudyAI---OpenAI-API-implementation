# Public library preparation — September 22, 2026

**December 2, 2026.** Catalog version 41 contains 41 packs, 351 flashcards, and 483 multiple-choice questions. The latest biology, calculus, and history packs each include a written exercise and worked answer. Open **Explore AIcademy packs** and tap **Refresh collection**. [See the new packs and ten earlier topic tests](Backend/public-library/editorial/EXPANSION_2026_12_02.md).

**October 15, 2026 update:** version **3.1 is publicly available**, reconfirmed through Apple’s public lookup on October 15. The [October 15 content expansion](Backend/public-library/editorial/EXPANSION_2026_10_15.md) is published: nine new packs add 108 flashcards and 108 multiple-choice questions, bringing catalog version 28 to **28 packs, 327 flashcards, and 327 multiple-choice questions**. Open **Explore AIcademy packs > Refresh collection** to load the new material. All nine new packs passed exact anonymous reads; the 19 earlier packs are unchanged. No new app binary or submission was required. See [the release record](RELEASE_3_1_STATUS.md) and [previous October 10 expansion](Backend/public-library/editorial/EXPANSION_2026_10_10.md). The preparation details below preserve the earlier local-only milestone.

**Historical preparation checkpoint — September 22, 2026:** prepared locally for the next app update. That preparation did not deploy functions, publish production content, upload a build, change the version number, or submit an App Store update.

## What students get

**Explore AIcademy packs** in the Tests and Decks collections opens an editorial library with course, practice-type, and topic filters. A pack contains notes, flashcards, quizzes, or a combination. Students can browse and practice without signing in. Material chat uses the existing sign-in and online AI flow.

Opening a pack online saves it for offline study, with up to 20 recently opened packs retained. Offline availability is shown only after a successful save. Bundled starter tests and decks remain usable even before the device has connected to the new service.

The native reader validates the catalog, content, and matching edition before showing it. Successful refreshes remove cached withdrawn or superseded editions. A pack correction receives a new practice identity, so it cannot silently replace the answer key associated with saved scores or weak-spot review. Offline devices can retain old material until they reconnect; withdrawal does not remotely erase a disconnected device.

## How future content is added

The [publishing guide](Backend/PUBLIC_LIBRARY_PUBLISHING.md) explains the local JSON format, preview, publication, corrections, and withdrawal. The [backend contract](Backend/PUBLIC_STUDY_LIBRARY.md) documents the public read API and publication boundary.

The tool validates and previews locally by default. Applied publication requires an explicit project, expected version, and existing Admin credentials. It updates the catalog and pack together. Students cannot write to the editorial collection.

One original [Calculus AB derivative pack](Backend/public-library/ap-calculus-ab-polynomial-derivatives.json) is included for review, with notes, three cards, and three questions. To preview it with Node 22, run from the repository root:

```sh
node Backend/functions/scripts/public-library.js preview Backend/public-library/ap-calculus-ab-polynomial-derivatives.json
```

After the initial reader/backend release, new compatible content in AP Biology, AP Calculus AB, and AP U.S. History requires only publication to the database. New course IDs or content formats still require corresponding app support. Current limits are 100 published packs, 50 cards and 20 quiz questions per pack.

## Local verification

All integrated checks passed:

| Check | Result |
| --- | --- |
| iOS Debug build and full native unit suite | 274 tests passed, including 20 public-library regressions |
| Focused iPhone 16e / iOS 26.2 UI walkthrough | Passed: open the local pack, confirm offline availability, complete its two-question quiz, view results, and return to the pack |
| Full backend unit suite on Node 22.23.2 | 140 tests passed |
| Isolated Auth/Firestore/Storage emulator integration | 24 tests passed, including publication, anonymous/authenticated public reads, direct-access denial, draft exclusion, corrections, and withdrawal |
| Backend lint, syntax checks, and Git whitespace check | Passed |

Native regressions include cache corruption and failed writes, offline fallback, multiple open stores receiving responses out of order, versioned progress identities, and slash-heavy math content within the server's size limit. The shared content size check now uses the same slash encoding as the server.

Logs and result bundles are kept under the ignored `artifacts/public-library-2026-09-22/` directory: `native.log`, `native.xcresult`, `backend-tests.log`, and `emulator.log`. The [pack screen](artifacts/public-library-2026-09-22/screenshots/7EEEC868-4797-4191-A0E3-69F343D15294.png) and [quiz results](artifacts/public-library-2026-09-22/screenshots/A4750E4B-FBE9-4CED-A9BC-EFC73396D404.png) were visually inspected; text and actions are readable without overlap. The Debug-only `--preview-public-library` route uses deterministic local content and no Firebase library requests.

## Historical initial release sequence

1. Deploy the two new public read functions and reviewed Firestore rules to the intended project.
2. Verify an empty anonymous catalog response, then publish reviewed packs with the Admin tool and verify the fetched content.
3. Build the next app candidate with the public reader, check its signed-in/signed-out behavior against that backend, and release it through the normal App Store process.

Local emulator and preview tests do not establish production availability or physical-device coverage for this addition. Existing private class libraries, billing, AI model selection, and the previous App Store build are outside this change.
