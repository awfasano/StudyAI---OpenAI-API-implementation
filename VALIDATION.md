# Validation — September 19, 2026

Environment: Xcode 26.3, iOS 26.2 simulator, dedicated iPhone 16e “StudyAI Refresh QA”. The app retains its iOS 15 deployment target. The build resolves and pins Swift packages in `StudyAI.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`.

## Coverage

- Native unit tests cover eight-card practice scoring, duplicate taps, reveal gating, retry/reset/empty deck behavior, malformed callable responses, legacy history dates, timestamp ordering inputs, user identity decoding, and profile retries preserving existing account/usage fields.
- UI automation covers an entire offline sample session, review of a missed card, completion/dismissal, accessibility XXXL text size, empty sign-in validation, and carrying a topic from the study home into the recovered generator.
- Backend helper tests cover request validation, response conversion, error mapping/redaction, and the existing iOS callable response shape. These tests use only local code, without live credentials.
- Visual inspection checks the welcome, study home, sample flashcard, round summary, and generator screens. Screenshots are copied into `Preview/`.
- `git diff --check` and source parsing/build checks are included.

## Issues caught and corrected during verification

The recovered generator referenced an unconnected subtitle outlet and crashed when constructing its format cells. The cell now supplies that label when loading the old storyboard. The mascot file was present in source but absent from bundled resources; it is now included in an asset catalog. The study footer could interfere with the create action while the keyboard was showing; it now hides while typing and the topic field supplies a Done action. UI selectors were also corrected to use accessibility labels and direct text-field value matching.

## Limits

No production accounts were created or deleted, and no purchases, AI generation calls, security-rule deployments, or App Store submissions were performed. The Debug shell preview does not authenticate or seed a user. Authenticated generation/history synchronization, real registration failure/relaunch behavior, sandbox purchases, iPad/device rendering, and server-side entitlement enforcement still need verification before release. Recovery and concrete release gaps are detailed in `README.md` and `RECOVERY.md`.

## Recovery baseline results

- **Build and native tests: PASS.** 16 unit tests and 4 UI tests, zero failures. Result bundle: `artifacts/VerifiedRefreshQA.xcresult`; log: `artifacts/verified-test.log`.
- **Backend helper tests: PASS.** 9 tests, zero failures; `node --check` also passes.
- **Patch whitespace: PASS.** `git diff --check`.

These results validate the local build and the covered flows; they do not imply production-service or purchase validation.

The generator was subsequently rebuilt as a single scroll layout with a horizontal format picker, a readable topic field, and full-width actions. Its UI regression test passed again in `artifacts/GeneratorLayoutQA.xcresult` and after the final visual adjustment in `artifacts/FinalGeneratorQA.xcresult`. The final simulator screenshot was inspected and saved as `Preview/generator.png`.

## AP study and shared libraries — verified update

The current app builds and passes **36 native unit tests and 7 UI tests**, with zero failures, in `artifacts/APLibrariesVerifiedQA.xcresult` (`artifacts/ap-libraries-verified-test.log`). This includes the baseline coverage plus:

- Integrity and offline practice of all 25 original AP starter cards, official framework links, and course/unit mappings.
- The shared client contract, UUID normalization, malformed responses, authenticated access, duplicate-request prevention, account reset, stale success/error rejection, rapid sign-out/sign-in transitions, card deletion, and owner/member removal.
- Guest AP library search and Calculus practice; AP course/topic routing into the generator; signed-out shared-library gating; and access to existing personal work.

The AP generator now renders its requested plain-text output explicitly, regardless of words in a student's topic. Shared editors disable input during saving, retain drafts after errors, and use stable IDs for retries. Initial UI automation attempted to tap a topic below the fixed tabs; the final test scrolls the form into view with a controlled gesture and passes.

After screenshot review, longer cards received a compact header and smaller, Dynamic Type-aware body text so the question and reveal button fit more comfortably. The AP library/practice UI check passed again after that adjustment in `artifacts/APReadingLayoutQA.xcresult`. Final screenshots are in `Preview/ap-*.png` and `Preview/classmate-libraries.png`.

Backend validation passes **25 unit tests** and **7 real emulator integration scenarios** (8 TAP tests counting the enclosing suite). The integration run uses isolated Auth accounts, actual Firestore transactions, the current security rules, and the exported callable HTTP handlers. It verifies authentication/error envelopes, owner/member/outsider access, concurrent saves, retries, direct-access denial, leaving, and full library deletion. Log: `artifacts/shared-library-emulator/integration-runner.log`. Test users/data were cleaned and emulators stopped. Commands and exact scope are in `Backend/SHARED_LIBRARIES.md`.

Backend dependencies were updated within their existing supported ranges. The resulting audit has zero high/critical findings; eight moderate package findings remain from one transitive UUID advisory. No forced major-version upgrade was applied.

These checks do **not** establish production deployment or two-device iOS synchronization. New shared callables must be deployed to the intended project and checked on two signed-in devices before release. Shared-data cleanup on account deletion, existing AI quota/entitlement consistency, purchases, and physical iPad/device QA remain release work. No production account, library, deployment, purchase, or App Store change was made.
