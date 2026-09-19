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

## Final results

- **Build and native tests: PASS.** 16 unit tests and 4 UI tests, zero failures. Result bundle: `artifacts/VerifiedRefreshQA.xcresult`; log: `artifacts/verified-test.log`.
- **Backend helper tests: PASS.** 9 tests, zero failures; `node --check` also passes.
- **Patch whitespace: PASS.** `git diff --check`.

These results validate the local build and the covered flows; they do not imply production-service or purchase validation.

The generator was subsequently rebuilt as a single scroll layout with a horizontal format picker, a readable topic field, and full-width actions. Its UI regression test passed again in `artifacts/GeneratorLayoutQA.xcresult` and after the final visual adjustment in `artifacts/FinalGeneratorQA.xcresult`. The final simulator screenshot was inspected and saved as `Preview/generator.png`.
