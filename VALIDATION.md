# Validation — full audit remediation, September 19–20, 2026

This section supersedes the historical checkpoints below. The working branch is `codex/studyai-refresh`. Nothing has been deployed, pushed remotely, or submitted to the App Store. No production student account/data was created, read, changed, or deleted. Synthetic OpenAI requests and read-only Firebase configuration checks are explicitly identified below.

## Subscription verification follow-up

**Authorized server-key provisioning — September 20, 2026:** created RevenueCat V1 key `StudyAI Firebase billing` in AIcademy project `32a549b5` and stored it as `REVENUECAT_SECRET_KEY` in Firebase project `studyai-a9aaf`. Version `1` is ENABLED. The exact returned version was read back and matched to the RevenueCat value by in-memory digest comparison. Only nonsecret metadata and the boolean verification result were exposed; the credential traveled through stdin, with no shell interpolation, secret file, clipboard use or local Firebase debug log. The browser key was hidden again and temporary credential bindings cleared. No function redeployment, application code change, purchase, customer-data access or plan upgrade occurred. The key/storage prerequisite is complete; billing endpoint deployment and actual sandbox purchase/restore remain pending.

Authenticated dashboard inspection on September 20 supersedes the earlier sign-in limitation below. RevenueCat AIcademy project `32a549b5` / iOS app `appa9beb71db2` has both expected subscription product IDs Approved, both expected packages in `default`, and both products attached to `premium`. The public SDK key matches the source (compared by digest without logging the key); the bundle matches and both Apple credential sections show Valid credentials. Restore behavior is Transfer to new App User ID. No active integrations exist, and the dashboard gates Webhooks behind a plan upgrade. These are configuration observations, not transaction verification. The server key was absent during that inspection and has since been provisioned as recorded above. No application code changed during this follow-up, so the passing test results below were not rerun. Earlier secret-absence statements below record the pre-provisioning checkpoints.

- **238 native unit tests passed**, zero failures, on the dedicated iPhone 16e simulator after adding the paywall-dismissal Premium refresh and five billing failure/account-change tests. The six billing-sync tests cover a valid reply, seven invalid reply shapes, missing sign-in, verification failure and two account-switch timing windows. Result: `artifacts/billing-ui-refresh-units.xcresult`; log: `artifacts/billing-ui-refresh-units.log`. This builds the changed native UI and exercises the injected server contract; it does not execute an Apple purchase/restore or prove the Premium badge through a live purchase.
- **94 backend unit tests passed**, including three new allowlist tests. An explicitly blank or comma-only entitlement allowlist now returns a configuration error before a provider call, usage write or cached result; omitted configuration keeps the default identifiers. Backend lint and all 30 JavaScript/CommonJS syntax checks passed.
- Read-only Firebase queries reconfirmed that `REVENUECAT_SECRET_KEY` and `REVENUECAT_WEBHOOK_AUTH` are absent from `studyai-a9aaf`. Its six older functions remain deployed; the new access/billing callables are absent. No secret value was retrieved, and no Firebase configuration was changed.
- RevenueCat required sign-in in Chrome and the in-app browser. Private app/public-key association, product IDs, offering packages, entitlement attachments and restore behavior remain unverified. An in-app login tab was left for the user. The exact pending configuration checks and sandbox setup are recorded in `Backend/SERVER_ALLOWANCE_AND_RETRIES.md`.
- The public U.S. App Store listing previously confirmed Monthly $4.99 and Annual $34.99. Only the annual local StoreKit fixture price needed correction; public listing evidence does not establish the private product/RevenueCat mapping.
- Incremental Gitleaks scan of changes since `c926a72c` passed with no detected secrets (`artifacts/billing-followup-secret-scan.json`). The previous full-history scan remains recorded below. No transaction, deployment, remote push or production customer mutation was performed.

## Final local checks

- **233 native unit tests passed**, zero failures/skips, in the final iPad A16 simulator run (Xcode 26.3 / iOS 26.2; iOS 15 deployment target preserved). This includes exact retry identities and account capture, deletion recovery/cache gates, strict source/coach parsing, balanced answers and resolved positional explanations, stable paginated history, revision conflicts, local erasure, actual WebKit offline math/fonts, and parsing all four real provider fixtures. That run also passed the iPad accessibility UI flow: 234 total tests, zero failures. Result: `/Users/awfasano/Library/Developer/XcodeBuildMCP/workspaces/awfasano-fb4e699c9aea/result-bundles/test_sim_2026-09-20T02-46-19-534Z_pid74019_f6ff88fe.xcresult`. The preceding iPhone 16e run passed all 232 then-existing native tests in `test_sim_2026-09-20T02-35-44-708Z_pid74019_e180471b.xcresult`.
- **All 21 iPhone UI flows passed** across the final broad/targeted runs: three affected flows in `test_sim_2026-09-20T02-06-28-771Z_pid74019_a913af0c.xcresult` and the other 18 in `test_sim_2026-09-20T02-08-50-561Z_pid74019_66000885.xcresult`, under the same result-bundles directory. These cover AP navigation, quizzes, missed-question review, photo/text creation, saving/reopening, chat, coaching, shared packs, test preparation, offline/resume, and accessibility text. Those preview flows use labeled local content; they do not establish authenticated production behavior.
- The final iPhone rerun passed both the updated largest-text flow and all real provider fixture readers in `test_sim_2026-09-20T02-48-33-989Z_pid74019_3ac522c7.xcresult` (two tests, zero failures).
- **Four targeted iPad UI flows passed**: AP navigation, coaching retry/revision, 20-question creation/practice, and largest accessibility text. The first three passed in `test_sim_2026-09-20T02-39-04-008Z_pid74019_91a04f8f.xcresult`; the last passed after the welcome-layout fix in the final 234-test run above. The app still targets iPhone (`TARGETED_DEVICE_FAMILY = 1`), so this is iPad **compatibility-mode** verification, not a universal tablet redesign or physical-device test. Inspected screenshots: `Preview/ipad-ap-home.jpg`, `Preview/ipad-accessibility-welcome.jpg`.
- **91 backend unit tests passed** under Node 22.23.2. `artifacts/release-backend-final-unit.log`; recursive syntax validation passed for all **30 JavaScript/CommonJS files**, including the new lint configuration. `npm run lint` now covers production bindings, libraries and scripts with ESLint recommended rules and zero warnings. Actual production modules are exercised, including request schema/reservations, billing verification, idempotent mutations, deletion workers and the narrow multipart dependency override.
- **21 emulator tests passed** (20 scenarios plus enclosing suite) using real Auth, Firestore, Storage, callable HTTP bindings and the committed rules. `artifacts/shared-library-emulator/release-coach-schema-integration.log`. Coverage includes concurrent transactions, final-free-use retry, malformed V2 input before provider dispatch, direct rule bypass, more than 1 MiB of paginated flat history, revision conflicts, Auth/Storage cleanup, and an injected RevenueCat outage followed by resumable deletion. Emulators were stopped after the run.
- **Unsigned Release device build passed** for `generic/platform=iOS`, with signing disabled, after the final native changes. `artifacts/release-device-build-final.log`. This compiles the device architecture and Release-only configuration; it is not a signed archive, physical installation, attestation test or App Store submission.
- **npm audit: zero vulnerabilities**, including dev dependencies; `artifacts/release-fixes-dependencies-final.json`. Backend runtime/dependencies are Node 22, Admin 14, Firestore 9 and Storage 8. The exact UUID override is exercised through the real Gaxios multipart adapter.

- **Full reachable Git history secret scan passed** with Gitleaks 8.30.1: 16 commits through implementation commit `bd918727`, approximately 204.31 MB, zero detected leaks after the 32 individually reviewed baseline false-positive fingerprints. Evidence: `artifacts/release-fixes-secret-history-final.json` and `.log`. Exact fingerprints avoid broadly excluding paths or future changes.
- **Git patch checks passed**; the implementation is committed on `codex/studyai-refresh`. The recovery bundle and its preservation scope are described in `RECOVERY.md`.

## Issues discovered by verification

UI automation and a passive stack sample exposed a deadlock caused by observing every NotificationCenter event on the main queue. The listeners now observe only the two deletion events without synchronously moving unrelated background notifications to the main thread. A regression test covers that failure; the affected three UI flows subsequently passed. Sample: `artifacts/release-ui-hang-sample.txt`.

The actual offline MathJax renderer exposed a doubled slash in its font URL; it is fixed, and export now checks real font availability after layout. Compile-time WebKit callback/test closure issues were also corrected before the passing native runs. One simulator launch-server failure required relaunching the dedicated simulator; it was not an application crash.

Earlier live provider fixtures returned 21 questions for a request for 20, stitched or invalid quotations, factual errors in a biology question, and inconsistent coaching JSON. Strict server schemas now enforce source-bound exact quotes, image-null quotes, exact question counts and a criterion-ID keyed coaching map. Native validation remains independent; generated options are balanced once before persistence. Source generation/coaching now explicitly select `gpt-5.4-mini` with low reasoning; chat keeps `gpt-4.1-mini`. Model capabilities were checked against the [official model documentation](https://developers.openai.com/api/docs/models/gpt-5.4-mini). A model change is not proof of factual correctness.

The mixed 18-UI run above also intentionally parsed a then-invalid live fixture and failed that one parser check. The fixture's fabricated quotes were rejected correctly. That intermediate run therefore had 18 passing UI tests and one failing live-output parser test; it is not described as an entirely passing test run.

The first iPad accessibility run failed because the welcome header squeezed large text into narrow columns. At accessibility sizes, the branding, hero and actions now reflow vertically without limiting the student's font size. The unchanged five-swipe reachability test then completed the sample session successfully.

## Live synthetic provider results

`artifacts/release-provider-reasoning-fixtures.json` exports the exact native request builders. `artifacts/release-provider-reasoning-results.json` contains four actual provider replies through the production AI service/schema helper: 20-question text generation, five-question photo generation, Biology coaching, and source-attached chat. Reported token use was 7,201 / 3,605 / 1,967 / 1,041 respectively (13,814 total for this final run). Replaying each exact server request returned its cached receipt without a second provider call. Earlier failing/comparison runs are retained separately and are not included in this run's token total. No credential is embedded in the fixtures, logs or source.

All four replies passed the actual native readers in the iPad run. This verifies the service/format/parser contract, not academic correctness: read-only content review found two remaining ambiguities, the photo quiz's equilibrium distractor after changing substrate concentration and a protein-channel question that could also describe water moving by osmosis. The earlier enzyme/substrate error and polar-molecule overgeneralization were absent in this run. Coach feedback credited the numerical comparison and baseline while requesting the missing mechanism. These limited biology examples do not establish AP-level calibration or factual reliability for all subjects. Broader representative evaluation and educator review remain release work.

## Real-service and release boundaries

Saved Firebase CLI access allowed read-only inspection of `studyai-a9aaf`: six older functions and the configured OpenAI secret exist. `REVENUECAT_SECRET_KEY` and `REVENUECAT_WEBHOOK_AUTH` do not exist. No new callable, rule, index, trigger, webhook, or secret was deployed or created. Live synthetic OpenAI checks use only authored test notes/images/answers, an isolated in-memory allowance store and the production provider adapter; no student inputs or Firestore writes are involved.

A selected staging project, RevenueCat entitlement/identity configuration, real sandbox purchase/restore/transfer, signed-device App Attest/DeviceCheck, Storage service-agent permissions, and two-device online/offline synchronization remain release requirements. The new V2 endpoints must ship before the native client. Initial deployment must preserve existing V1 functions; verified anonymous-to-Firebase billing migration and old-client testing are required before replacing/retiring them. Their existing production security limitations persist meanwhile. The ordered, scoped commands are in `Backend/SERVER_ALLOWANCE_AND_RETRIES.md`.

Private generated retry replies can include excerpts from notes/student answers. The one-hour retrieval window is not a guaranteed physical-erasure deadline because TTL deletion is asynchronous. Native saved history and optional device retention are separate stores. No purchase or physical-device test is claimed by these local checks.

# Historical validation checkpoints

The sections below record the state at each earlier commit. Statements such as “no live AI call,” older test counts, dependency advisories, and remaining local implementation work apply to those checkpoints, not the final remediation above.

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

## Premade AP tests and material chat — verified update

The covered native checks now pass: **60 unit tests and 10 UI tests**. The latest broad run (`artifacts/TestsAndChatVerifiedQA.xcresult`) passed all 60 unit tests and eight UI flows. Its two new UI failures were resolved and both flows passed in `artifacts/TestsChatFlowFinalQA.xcresult` (zero failures). The changes were an inherited accessibility identifier hiding Retry from automation and an iOS 26 alert exposing both an outer button wrapper and its leaf. Failure recordings confirmed the submit alert rendered normally; the final check targets its leaf button.

New coverage includes:

- Six original five-question AP tests: valid course/unit mappings, answer changes, explicit submission, correct/wrong/unanswered scoring, frozen results, safe navigation, missed-only rounds, full resets, and original question/option labels in AI review context.
- Material-grounded chat: untrusted reference serialization, character/UTF-8 limits, bounded complete-turn history, empty/malformed responses, retries, concurrent-send prevention, cancellation, stale response rejection, and clearing private material on account changes.
- Private shared-library route invalidation on sign-out or direct account changes, including copied practice cards and invitation/editor sheets.
- A real UI walk through a five-question test, its score and source-attached chat, and a retry of exactly the three missed/unanswered questions.
- Guest deck chat, inspectable source material, the sign-in gate, and the recovered generator's route into the same chat interface.
- A Debug-only injected chat client verifying typing, retained draft after a simulated network failure, successful retry, a follow-up message, and clearing the conversation while retaining its source.

The app builds and runs on the dedicated iPhone 16e simulator. The inspected final screenshots are `Preview/ap-tests.png`, `Preview/ap-test-question.png`, `Preview/ap-test-results.png`, and `Preview/material-chat*.png`. Images with `preview` in their names show clearly labeled local replies, not live AI output. Patch whitespace checks pass.

The new chat uses the existing `getMessages` callable contract with `gpt-4.1-mini`; its model and payload support were checked against the official model documentation and recovered backend helpers. No live AI request, authenticated production session, backend deployment, or App Store release was performed. Saved-document and authenticated shared-library UI entry points compile but still need end-to-end testing with real test accounts. The client timeout is 120 seconds; canceling/closing cannot stop an already running server request, and retries do not yet have server-side deduplication. Test scores and chats remain session-only. Earlier quota, entitlement, account-data cleanup, two-device sharing, and device/iPad release checks still apply.

## Photos and notes into study sets — verified update

The current covered checks pass: **90 native unit tests, 14 UI flows, and 25 backend unit tests**. The broad native run passed all 104 selected tests with no failures or skips in `artifacts/SourceImportQA.xcresult`. The notes workflow was then extended to verify that edits made after saving cannot be discarded without confirmation; that check passed in `artifacts/SourcePickerQA.xcresult`.

The final photo test goes beyond opening the picker: it selects a real simulator photo, confirms the attached preview/count, and creates a study set with images and no pasted notes through the injected local client. It passes in `artifacts/SourcePhotoVerifiedQA.xcresult`. Earlier extended-picker attempts failed on iOS 26's remote accessibility lookup: its grid exposes virtual images instead of collection cells, and filtered queries can omit them or lack a hit point. A temporary recursive lazy snapshot lookup was interrupted after stalling. The final test traverses the complete snapshot once and taps the center of the observed photo frame. Application source was unchanged during those test-harness corrections.

New unit coverage includes:

- Real PNG/HEIC preparation, all eight EXIF orientations, pixel-level rotation, transparency, metadata removal, 2,048-pixel and 1 MB JPEG limits, noisy-image compression, and bounded file reads. All 11 importer tests passed on the iOS simulator, including HEIC without a skip.
- Mixed text/image requests with untrusted reference data, exact character/UTF-8 limits, malformed/truncated/unreadable AI responses, five-card/five-question validation, answer indices, and native practice mappings.
- Account changes and stale replies, failed-generation draft retention, duplicate-operation prevention, stable save IDs, generated-only history serialization, draft snapshots, and saving while quota recording is pending. A pending last free use blocks another generation until usage recording finishes.

UI coverage verifies the signed-out creation gate, pasted notes, local generation, explicit mock saving, flashcard practice, generated quizzes, source-attached chat, edited-draft confirmation, and real photo selection. A saved structured document is also reopened through the actual storyboard history controller and its practice/chat routes. These Debug previews have no AI calls or cloud saves and clearly label fixed example content. The original photo fixture is `StudyAIUITests/Fixtures/source-notes.png`; the simulator seeding command is in the README.

Inspected screenshots are in `Preview/source-*.png`. The app builds and runs on the dedicated iPhone 16e simulator; the existing AP, shared-library, sample-session, and chat regression checks remain passing. The local backend helpers accept the multimodal request shape. Patch whitespace checks pass.

Live image/text AI quality, authenticated Firestore saving and reopening, iCloud file-provider behavior, and physical device/iPad behavior still require test-account/device validation. No production account, AI request, deployment, or purchase was made. Original pictures and notes are excluded from saved history; generated content is explicitly saved. The recovered history still groups entries in one Firestore document per subject. Existing server quota/entitlement and request-deduplication release gaps remain.

## Longer generated quizzes — verified update

The new changes pass **98 native unit tests and seven targeted UI flows** across two runs. `artifacts/LongerQuizzesQA.xcresult` passed all 98 unit tests and six UI flows. Its AP format-picker test initially scrolled past the desired option; replacing the test's full swipe with a controlled drag passed in `artifacts/LongerAPGeneratorQA.xcresult`. No application change was needed for that test correction.

- Source-based generation offers 5, 10, 15, or 20 quiz questions, with 10 selected initially. The selected count is captured for the request, included in trusted instructions, matched to a bounded output budget, and checked against the returned set. A short response preserves the source for another attempt.
- Unit checks cover every count, rejected unsupported counts, saved-set round trips, older schema-one five-question documents, changes to the draft during an in-flight request, and scoring/navigation/retry across a 20-question quiz.
- The topic generator retains existing formats and adds 15- and 20-question multiple-choice choices. AP recall has 5-, 10-, 15-, and 20-question options and defaults to 10. Format prompts and budgets are checked for every supported subject and AP course.
- UI checks cover selecting 20, local generation and explicit mock saving, practicing beyond question five, reopening an older five-question set, the notes/practice/chat workflow, selecting a real simulator photo, signed-out gating, and general/AP generator routing.

The build succeeds. Inspected screenshots are `Preview/source-quiz-count-preview.png`, `Preview/source-twenty-questions-preview.png`, `Preview/source-question-six-preview.png`, and `Preview/ap-generator-longer-quiz.png`. The source-set screenshots use clearly labeled fixed local content. Patch whitespace checks pass.

These runs did not call live AI or save to a production account. Longer output quality, real authenticated history round trips, and the existing release gaps still require validation. The backend was unchanged in this update; its previously recorded test results are not a new run. `FEATURE_IDEAS.md` records proposed features, not implemented behavior or evidence of student demand.

## Seven connected study features — verified update

The current native code passes **163 unit tests**, with no failures or skips, in `artifacts/SevenFeaturesUnitsVerifiedQA.xcresult`. **All 21 UI flows** have passed across `artifacts/SevenFeaturesQA.xcresult` and `artifacts/SevenFeaturesFinalQA.xcresult`, including the existing regression coverage and six new flows.

Both Debug and Release simulator builds succeed. The Release check compiles without the Debug preview routes, for arm64 and x86_64, with signing disabled; it is not an App Store archive. Its log is `build_sim_2026-09-19T21-39-35-938Z_pid74019_53c58e10.log` in the XcodeBuildMCP workspace logs. Eleven reported warnings concern existing deprecated APIs and unused values outside the new feature code. Patch whitespace checks pass.

The first broad run passed 160 unit tests and 18 of 20 UI flows. The pack editor gained an explicit keyboard-dismiss action so publishing remains accessible; the source-evidence test was corrected to expand the explanation before tapping its source link. Both flows passed in the final targeted run, together with the new AP-home navigation flow and another full quiz-resume/weak-spot check. Three further unit checks covered stale account events and pack feedback. One flashcard persistence fixture initially delivered an authentication callback before changing its simulated current user; correcting that order produced the clean 163-test run. Application code correctly rejects callbacks for an account that is no longer current.

Coverage added in this update includes:

- Persisting quiz answers and position across app relaunch; deduplicated attempts; weak-spot review, later-correct resolution, unanswered questions, and a small daily study mix.
- Account-separated disk files, offline sets, flashcard checkpoints, queued synchronization, failed-write rollback, stale-account reply rejection, changes during uploads, conflict validation, and malformed cloud records. Sync tests use injected clients; real two-device behavior remains a release check.
- Coach request bounds, course criteria, exact evidence-quote validation, failed-request draft retention, hints/revision attempts, and local persistence. The UI preview intentionally fails its first request to verify retry and draft preservation.
- Combined text/PDF/image imports, source IDs and paragraph references, matching text excerpts, safe saved-set encoding, bounded test-prep plans, retained source inspection, and downloaded material reopened with its completed plan blocks after app relaunch.
- Shared pack schema, permissions, editor/retry behavior, report targets, and stale report handling. The in-memory UI flow contributes notes, opens a practice quiz, flags content, and records a resolution.

Backend checks pass **34 unit tests** and **12 real emulator integration scenarios** (13 TAP tests counting the enclosing suite). The isolated run uses real Auth tokens, Firestore transactions, security rules, and exported callable handlers. It verifies membership, concurrent pack edits, stable retries, private report visibility, stale resolution rejection, delayed report retries, deletion cleanup, direct pack-access denial, and owner-only progress access. Log: `artifacts/shared-library-emulator/packs-integration-runner.log`. Fixture accounts/documents were removed and the emulators stopped; no production services were changed.

Inspected screenshots are `Preview/ap-study-tools.png`, `Preview/daily-study-session.png`, `Preview/weak-spot-review.png`, `Preview/ap-free-response-coach-preview.png`, `Preview/test-tomorrow-plan-preview.png`, `Preview/source-linked-explanation-preview.png`, and `Preview/shared-study-pack-preview.png`. Preview images use clearly labeled injected content, not live AI output or shared cloud data.

These results establish the covered local behavior. New shared-pack callables remain undeployed. Live AI quality, authenticated history round trips, real two-device synchronization, purchases/entitlements/quotas, account-data cleanup, AI request deduplication, and physical iPhone/iPad validation remain release work. Coach history is device-only; original source retention is opt-in and device-only. See `STUDY_FEATURES.md` for storage limits and current behavior.

## API and account audit — verified update

The audit passes **194 native unit tests, all 21 UI flows, 52 backend unit tests, and 17 emulator integration scenarios** (18 TAP tests including the enclosing suite). The broad native run in `artifacts/APIAuditQA.xcresult` passed all 194 unit tests and 20 of 21 UI flows. The failed deck-chat flow and the related quiz-review flow both pass in `artifacts/APIAuditFinalQA.xcresult`, together with all 24 tests in the legacy request/access/rendering test class. This final run includes the last renderer fixes for plain less-than comparisons and content following a void embed tag. There were no skips.

**Debug and Release simulator builds pass.** The final Release build compiles arm64 and x86_64 with signing disabled and excludes Debug previews. Log: `build_sim_2026-09-19T22-20-08-707Z_pid74019_6bf7a62c.log` in the XcodeBuildMCP workspace logs. Six reported warning locations concern retained deprecated APIs and unused values. This is not a signed device archive or App Store submission. Patch whitespace checks pass.

Failure recordings and the accessibility hierarchy showed that the source sheet did not open after tapping the deck-chat button. Its actual tappable text frame was only 18 points tall; the old height modifier was outside the label. The label now provides a 44-point touch target. The regression check waits for the sheet and verifies the actual first question, and the inspected screenshot is preserved in `Preview/material-chat-source-audit.png`.

New native coverage checks bounded legacy requests/responses, completion exactly once on the main queue, signed-out and stale-account rejection, unavailable access checks, account-specific usage rollover, billing identity agreement, safe generated HTML/math and navigation, shared-card versions/retries, strict pack parsing, preserved coach drafts/history, oversized chat replies, and cloud progress acknowledgments that must not discard newer local work. Existing UI flows exercise the AP library, 20-question generation, actual simulator photo selection, source-linked explanations, local shared packs, coach retries, daily/weak-spot study, and resume after relaunch.

Backend validation (`npm run validate`) passed all 52 tests. Log: `artifacts/shared-library-emulator/api-audit-unit-verified.log`. The new shared production AI module is tested with injected providers for model/message/image/output limits, model-specific image reservation costs, concurrent budgets, zero/corrupt quotas, incomplete responses, error privacy, provider timeouts, settlement failures, rate limits, and abandoned reservations. Legacy deck validation and shared deletion/version/report retries also have regression coverage.

The isolated integration run uses actual Auth tokens, Firestore transactions and rules, Storage rules, and exported callable HTTP handlers. It verifies quota/entitlement forgery denial, private AI-ledger denial, concurrent allowance reservations with a fake provider, callable authentication and invalid-model rejection, legacy deck publish/import/unpublish, member permissions, shared-card races, report privacy/retries, deletion tombstones, and file ownership/size/deletion rules. Log: `artifacts/shared-library-emulator/api-audit-integration-final.log`. All fixture data was cleaned and the emulators were stopped. This is not a live AI or production-service test.

The production dependency audit reports zero high/critical findings and eight moderate findings in the existing Firebase/Google Cloud transitive UUID chain. A limited tracked-source check found no OpenAI secret-like token or private-key block; full Git-history secret scanning was not performed.

The corrected code and rules remain local. Coordinated deployment, trusted backfill of historically client-writable balances, alignment of lifetime server allowance with daily/Premium product limits, billing receipts/webhooks and anonymous subscriber migration, account deletion cleanup, and real-service/device validation remain release work. `API_AUDIT.md` details those limits, retry/reconciliation behavior, data-size/pagination limits, and model maintenance. No live AI request, purchase, production account change, deployment, or App Store submission was performed.
