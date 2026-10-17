# StudyAI recovery record

Originally inspected September 19, 2026. The working copy is `/Users/awfasano/StudyAI`.

## Anatomy pivot checkpoint — October 17, 2026

The active [visionOS project](VisionCompanion/README.md) now opens **Anatomy Space**, prototype 0.2 (1): twelve selectable structures across five systems, a separate movable organ model, OpenStax-linked explanations, and fifteen practice questions. Answers and position persist locally; missed questions can form a review round, and a correct retry clears the miss. Geometry is deliberately schematic, with some pathways omitted; detailed anatomical meshes and broader body-system coverage remain future work.

Debug and Release simulator builds passed, along with 20 core tests and 12 anatomy state checks. Rendered explorer, floating model, urinary back view, and practice states were reviewed. Evidence is in `artifacts/anatomy-pivot-2026-10-17/`. Native gesture/button, physical-headset, and minimum-version checks are still outstanding; no signing or App Review submission occurred. The anatomy root performs no AI or backend calls. The iOS app and published packs are unchanged, and the prior AP companion source remains preserved by its October 16 tag and backup below.

The anatomy source is preserved at commit `b1fca19f11771006c23b8a76e1ece8d4769cfc7a`, tag `anatomy-space-prototype-2026-10-17`. The local backup `/Users/awfasano/StudyAI-Backups/StudyAI-anatomy-space-2026-10-17T212945Z.bundle` has SHA-256 `e4673856f12f2fca39511a5c8403f4235d2b0588ce3c159237ba3c03f11fa24c`. Bundle verification, mirror restoration, and `git fsck --full` passed; the adjacent `.verification.json` and `artifacts/anatomy-pivot-2026-10-17/backup-verification.json` contain the receipt. This local Mac backup excludes ignored build and QA artifacts; earlier backups remain intact.

## Local visionOS prototype checkpoint — October 16, 2026

The [AIcademy Vision companion](VisionCompanion/README.md) adds a separate native visionOS project and a Foundation-only shared study library. Biology leads with a chromosome/meiosis model; Calculus connects rate, signed area, and amount; History compares civil-rights milestones. It reads the existing public catalog and study packs, with a bounded offline cache. The existing iOS app and published backend/content were not changed.

Debug and Release simulator builds passed, along with 15 shared-core tests and 8 asynchronous store checks. The live 28-pack catalog and related Biology guide loaded in the simulator; representative lesson, floating-model, and library screens were inspected. Evidence is saved in `artifacts/vision-companion-2026-10-16/`. Full interactive, physical-headset, and minimum-supported-version validation remains outstanding. This prototype has no account sync, private uploads, or AI chat integration and has not been signed for distribution or submitted to App Review.

The prototype source is preserved at commit `07952ca4eb921e085e7a7ae6047765d55ff15705`, tag `vision-companion-prototype-2026-10-16`. The local backup `/Users/awfasano/StudyAI-Backups/StudyAI-vision-companion-2026-10-16T190913Z.bundle` has SHA-256 `79b134b7fca0a37c976bdeeeefa7497b152bf11cb5cd8a8dec5ad8b9b140e847`. Bundle verification, mirror restoration, and `git fsck --full` passed; the adjacent `.verification.json` and `artifacts/vision-companion-2026-10-16/backup-verification.json` record the checks. This source backup excludes ignored build and QA artifacts and remains local to this Mac. Earlier backups are preserved.

## Current content checkpoint — October 15, 2026

The [October 15 expansion](Backend/public-library/editorial/EXPANSION_2026_10_15.md) is published and verified: nine new packs add 108 cards and 108 questions, taking the live collection to **28 packs, 327 cards, and 327 questions**. All nineteen earlier packs remain unchanged. The reviewed source is preserved at commit `63069c5037e9d1a073dc087c44bab31e65c323a0`; exact source hashes, publication acknowledgments, and live read checks are recorded in `artifacts/public-library-expansion-2026-10-15/`.

Apple's public U.S. lookup on October 15 still lists **AIcademy 3.1**, released September 26 at 18:56:31 UTC. This addition uses the shipped public-library reader and required no binary, backend implementation, rules, or App Review changes. The reader caches up to twenty recently opened public packs; this does not promise the full catalog offline. Earlier checkpoints below preserve their historical status.

The completed source and publication documentation are preserved at commit `69b382250c75b350ed68e7ffd9c8e3a0d5a76bef`, tag `public-library-expansion-2026-10-15`. The local backup `/Users/awfasano/StudyAI-Backups/StudyAI-october15-public-library-2026-10-15T054446Z.bundle` has SHA-256 `b2d131040cc38725826e34b93205eaff053d62f799d8e15918fe77e13f1a7648`. Bundle verification, mirror restoration, and `git fsck --full` passed; the adjacent `.verification.json` and [backup receipt](artifacts/public-library-expansion-2026-10-15/backup-verification.json) record the checks. Earlier backups remain intact. This is a local Mac backup; ignored artifacts are excluded and no off-device copy is claimed.

## Earlier content checkpoint — October 10, 2026

The [October expansion](Backend/public-library/editorial/EXPANSION_2026_10_10.md) is published and verified: nine new packs add 108 cards and 108 questions, taking the live collection to **19 packs, 219 cards, and 219 questions**. All ten earlier packs remain unchanged. The reviewed source is preserved at commit `d8be5fa4011779c54ca0d96d3f1907600368017b`; exact source hashes, publication acknowledgments, and live read checks are recorded in `artifacts/public-library-expansion-2026-10-10/`.

Apple's public U.S. store lookup now lists **AIcademy 3.1**, released September 26 at 18:56:31 UTC. This addition uses that existing public-library reader; no binary, backend implementation, or App Review submission changed. See [the release record](RELEASE_3_1_STATUS.md). The earlier submission and backup checkpoints below are historical.

The completed source and publication documentation are preserved at commit `96aaab1487de7d82f10236a6cbd937c99b23eb8a`, tag `public-library-expansion-2026-10-10`. The local backup `/Users/awfasano/StudyAI-Backups/StudyAI-october-public-library-2026-10-10T235923Z.bundle` has SHA-256 `484af7bfdccd8440c5736ae8b136d403488dc38b112e4a6365a47866f0b7c528`. Bundle verification, mirror restoration, and `git fsck --full` passed; the adjacent `.verification.json` and [backup receipt](artifacts/public-library-expansion-2026-10-10/backup-verification.json) record the checks. Earlier backups remain intact. This is a local Mac backup; ignored artifacts are excluded and no off-device copy is claimed.

## Earlier release checkpoint — September 26, 2026

The public-library **3.1 (7)** update is submitted and **Waiting for Review**, with submission recorded by App Store Connect on September 26 at 1:26 AM America/New_York (05:26 UTC, minute precision). Manual release after approval remains selected; version 3.1 has not been released. Version **3.0 (6)** remains Ready for Distribution. The submitted candidate is preserved by tag `v3.1-build7-public-library-candidate` at commit `697471e1347522a694a4482954d6db8d05db1141`. Its signed archive, verified distribution IPA, deployed backend, and [submission receipt](artifacts/release3.1-build7/submission-receipt.json) are recorded in [the 3.1 release record](RELEASE_3_1_STATUS.md). This candidate does not include the additional brainstormed features.

A complete local Git backup is `/Users/awfasano/StudyAI-Backups/StudyAI-version-3.1-build-7-public-library-2026-09-26T033334Z.bundle`, SHA-256 `04a058a5c74c3272b8c097dc2e176a1d9a28caa422c2de593549476bd615775b`. Bundle verification, mirror restoration, and `git fsck --full` passed; the adjacent `.verification.json` records the checks. The bundle includes the candidate tag and complete reachable history, excludes ignored local artifacts, and preserves earlier backups. It is local to this Mac; no new secret scan or off-device copy is claimed.

## Public content checkpoint — September 26, 2026

The [nine-pack expansion](Backend/public-library/editorial/EXPANSION_2026_09_26.md) is published and verified, adding 108 original questions and 108 flashcards. Source, editorial reviews, and publication documentation are preserved at commit `38a3b83bb753e1345791e4c8cba0b56ad19f130c`, tag `public-library-expansion-2026-09-26`. This content uses the existing 3.1 reader; the app binary did not change.

The local bundle `/Users/awfasano/StudyAI-Backups/StudyAI-public-library-expansion-2026-09-26T043327Z.bundle` has SHA-256 `a6a64c32a7ea54ba8d745fd7b715ef6a4444375ddc36cfb3cca9cc915840e9b4`. Bundle verification, mirror restoration, and `git fsck --full` passed. Its adjacent `.verification.json` records the preserved commit and tag. Previous backups remain intact; this is a local Mac backup, not an off-device copy, and no new secret scan is claimed.

## Earlier release checkpoint — September 20, 2026

The Terra **3.0 (6)** candidate includes the verified paywall accessibility fix. It passed **254 native unit tests**, signed archive/export and acknowledged upload, followed by two physical-device smoke checks. Apple acknowledged upload at 18:51:42 UTC; build 6 is now processed, export-compliance-cleared, selected and saved after reload. Manual release remains selected. App Review submission is confirmed, with **Waiting for Review** after reload at 19:01 UTC (minute precision), verified by 19:01:48 UTC. No new tester invitation or production release occurred. See [release status](RELEASE_3_STATUS.md).

Build 6 source commit: `5214352b7d9c92c41d5fb659300c22b52337f659`; native source SHA-256: `c4ec9a3732015bd5149961c9a131807c9906a84b180375667678568a23d11b0c`. [Archive](artifacts/AIcademy-3.0-6.xcarchive/), [IPA](artifacts/AIcademy-3.0-6-AppStore/StudyAI.ipa), [archive verification](artifacts/release3-build6-archive-verification.json), [distribution verification](artifacts/release3-build6-distribution-verification.json), and [upload receipt](artifacts/release3-build6-upload-receipt.json) record version/signature/entitlements and source provenance. IPA SHA-256: `94b42a16eb518d3e35797d53d83c72e6df1683c3d4150fbe794e01e59e2d50e6`.

Physical monthly Apple Sandbox purchase and explicit paid Restore passed on build 5. Build 6 then installed in place, retained the designated QA session and passed paid Restore again; forced server verification confirmed Premium for both features with a 1,000,000-token daily limit. See [physical billing verification](DEVICE_BILLING_VERIFICATION_3.md), [device evidence](artifacts/release3-build6-device-verification.json), and [2/0 smoke results](artifacts/release3-device-ui-runner/Build6DeviceSmoke.xcresult). No main-app uninstall occurred. This does not establish complete existing student-data retention, legacy anonymous migration, cross-account transfer, expiry/lapse or attestation.

The rollout has 29 new exports with all six originals preserved. Terra source medium, coach low and chat/legacy/grammar none are deployed; final text20, coach, legacy HTML and grammar passed exact replay/one-session accounting. Backend checks passed 109 unit tests, lint and 31 syntax checks. Final deployed content review found no known materially wrong keyed answer in its sample, with weak/ambiguous distractors and narrow coverage remaining. Representative/educator review would add coverage, not an additional Apple approval requirement. See [content review](artifacts/release3-terra-evaluation/CONTENT_REVIEW.md).

Earlier build 5 archive/export remain at `artifacts/AIcademy-3.0-5.xcarchive/` and `artifacts/AIcademy-3.0-5-AppStore/`; build 5 passed 252 native units and targeted actual-response parser checks, and was processed/selected/compliance-cleared. Build 4, which predates Terra, remains at `artifacts/AIcademy-3.0-4.xcarchive/` and `artifacts/AIcademy-3.0-4-AppStore/`; its run passed 250 units plus two UI tests. Six iPhone/four iPad screenshots remain saved. No earlier binary was overwritten.

The earlier preserved commit `f0ea267f` passed a Gitleaks scan of all 22 reachable commits. Its restore/fsck-verified bundle remains `/Users/awfasano/StudyAI-Backups/StudyAI-version-3.0-build-4-2026-09-20.bundle`, SHA-256 `adbe432b63075be026d04a3fea4af93d47586167f75c68827a7b8066498e335e`. The build 5 Terra source tag `v3.0-build5-terra-candidate` remains in `/Users/awfasano/StudyAI-Backups/StudyAI-version-3.0-build-5-terra-2026-09-20.bundle`, with adjacent commit/hash, full-history scan and restore/fsck verification. These source backups exclude credentials, student records and ignored local artifacts. The additional verified bundle is at `/Users/awfasano/StudyAI-Backups/StudyAI-version-3.0-build-6-terra-2026-09-20.bundle`, with the created source tag `v3.0-build6-terra-candidate` targeting `5214352b7d9c92c41d5fb659300c22b52337f659`. The source commit passed full-history scanning across 25 commits. The bundle also passed full-history secret scanning, mirror restoration and Git fsck. Its adjacent `.verification.json` records the exact preserved head commit and SHA-256, including the release documentation. Earlier backups remain intact. These are local Mac backups, not off-device copies.

The sections below preserve earlier recovery chronology unchanged. Their local-only, deployment, feature and test claims apply to those checkpoints. The recovered source has not been proven byte-for-byte equivalent to the old released binary.

## Best available source

Repository: [awfasano/StudyAI---OpenAI-API-implementation](https://github.com/awfasano/StudyAI---OpenAI-API-implementation).

The remote `codex/recovery-reapply` branch ends at `730935cf469996ca54fcfbb558d690097247ea2b` (March 14, 2026, 04:17 UTC). It is three commits ahead of `main`, with no divergence:

| Commit | Change |
| --- | --- |
| `f8bb4256` | Reapply redesign, Swift Package Manager migration, and premium model |
| `ab79415b` | Restore SwiftUI root shell architecture |
| `730935cf` | Convert signed-in shell roots to SwiftUI hubs |

`main` ends at `aa0723e0` (March 8, 2026), following safety fixes, chat support, and a UX overhaul. Earlier history includes `c5076485` (January 19, 2025) and the initial commit (March 14, 2023).

## Other local copies

- `/Users/awfasano/Documents/GitHub/StudyAI-recovered`: its local branch also points to `730935cf` on `codex/recovery-reapply`. Cloud-backed file access was slow, so this inspection did not establish whether it contains additional uncommitted changes.
- `/Users/awfasano/Desktop/Desktop - Anthony’s MacBook Pro (2)/Stuff/StudyAI`: older project with its Git `main` reference at `c5076485`. Its source tree was not exhaustively compared because of slow cloud hydration.
- `/Users/awfasano/Documents/GitHub/studyAI`: empty Git repository; `main` has no commits.
- `/Users/awfasano/Documents/StudyAI`: only dependency remnants (`node_modules`) were present.
- Backend source and backups are separately present at `/Users/awfasano/Documents/studyaifunctions` and `/Users/awfasano/Documents/studyaifunctions-backups`.

The available backend functions source, tests, package manifests, and Firebase configuration/rules were copied into `/Users/awfasano/StudyAI/Backend` for preservation alongside the iOS app. Environment files containing secrets were excluded. This source copy does not establish which functions or rules are deployed to production.

## Archived release evidence

Two archives exist under `/Users/awfasano/Library/Developer/Xcode/Archives/2026-03-13`:

- `StudyAI 3-13-26, 3.43 AM.xcarchive`
- `StudyAI 3-13-26, 3.51 AM.xcarchive`

Both archive metadata files identify version **2.1.0**, local build **2**, and bundle identifier **com.waitedco.StudyAI**. The second archive records successful uploads to Apple on March 13, 2026 at 07:52 and 07:54 UTC, with uploaded build numbers **2** and **3**, for App Store app **6447424277**.

These records establish an uploaded build, not approval or the currently distributed version. The recovery branch is newer than the archives, and has not been proven to reproduce the exact released binary. Xcode archives can preserve binaries, resources, and debug symbols but generally do not contain the complete original Swift source. No existing copy or archive was deleted or overwritten during recovery.

## Practical preservation

Use the recovered remote branch as the baseline for development. Preserve the original local copies and archives until any uncommitted work can be compared. Keep future validated changes in Git and back up the repository remotely; retain release tags and archives so source commits can be matched to subsequent releases.

## Public listing check

Apple's public lookup API on September 19, 2026 identifies app 6447424277 as **AIcademy**, version **2.1**, released March 14, 2026. The current refresh keeps that public name. Source: https://apps.apple.com/us/app/aicademy/id6447424277 . This confirms listing metadata, not exact source parity.

## Scoped cloud-source comparison

A later read-only comparison of the original `StudyAI-recovered` working tree and Git index found exact matches to commit `730935cf` for `StudyAI/Sign In/ViewController.swift`, `StudyAI/Main Functionality/MainViewController.swift`, and `StudyAI.xcodeproj/project.pbxproj`. These key files contain no newer uncommitted source. The remaining cloud files were not exhaustively compared.

## AP tests and material chat preservation

The next local update adds six original AP mini-tests and a shared material-chat implementation for decks, results, generated work, and saved documents. Source, original question content, native tests, and inspected screenshots are committed together on `codex/studyai-refresh`. The corresponding local recovery bundle is `/Users/awfasano/StudyAI-Backups/StudyAI-tests-and-chat-2026-09-19.bundle`. It supplements the earlier recovery/AP-library bundles; none of those backups or original archives is replaced. This is a local backup, not an off-device copy or an App Store release.

## Photo and text study sets

The subsequent local work adds **Use photos or notes** to the AP and general-subject study paths. `StudyAI/StudySourceImport.swift` handles photo selection, bounded image preparation, and UTF-8 text-file import; `StudyAI/SourceStudy.swift` defines generation and saved-set handling; `StudyAI/SourceStudyView.swift` presents drafts and generated results. Drafts accept up to three images and 12,000 characters of imported or pasted notes, with an additional 48,000-byte UTF-8 limit.

Generated sets contain a guide, five flashcards, and five multiple-choice questions with explanations, with access to card practice, quizzes, and material chat. **Save to My work** explicitly stores the generated set in the existing native personal history so those study tools can reopen it. Original source images and notes are not saved in the history document; the selected material is sent to AI when generation is requested.

The Debug `--preview-source-study` route uses a fixed example. It does not generate from the supplied material or make AI calls or cloud saves. Live authenticated image/text generation and saved-set round trips still need validation against a test Firebase project. These changes remain local development work, without a deployment or App Store release.

The source, tests, original photo fixture, and inspected screenshots are preserved together on `codex/studyai-refresh`. The corresponding local recovery bundle is `/Users/awfasano/StudyAI-Backups/StudyAI-source-import-2026-09-19.bundle`. Earlier recovery copies, bundles, and release archives remain preserved. This backup is local to the Mac; it is not an off-device copy.

## Longer quizzes and feature planning

The latest local update expands photo/text study sets to a selectable **5, 10, 15, or 20 quiz questions**, defaulting to 10, while retaining five flashcards. It also adds longer formats to the recovered general-subject and AP generators. Existing five-question saved sets remain compatible. Source, tests, inspected screenshots, and `FEATURE_IDEAS.md` are preserved together on `codex/studyai-refresh`.

The corresponding recovery bundle is `/Users/awfasano/StudyAI-Backups/StudyAI-longer-quizzes-2026-09-19.bundle`. It is an additional local backup; earlier bundles and archives remain untouched. No remote push, service deployment, or App Store update is included. Feature ideas describe possible future work; persistent quiz progress and weak-spot review are proposed next steps, not implemented features.

## Seven connected study features

The next update implements the seven requested priorities: persistent weak-spot review, an AP free-response coach, combined-source test preparation, explanation links to source locations, richer shared class packs with feedback, short daily practice mixes, and resumable/offline study. The current behavior and limits are in `STUDY_FEATURES.md`; the earlier brainstorming document now points to that implementation record.

New native code includes `StudyProgress.swift`, `StudyProgressViews.swift`, `FreeResponseCoach.swift`, `FreeResponseCoachView.swift`, `SourceEvidence.swift`, `SourceEvidenceViews.swift`, `TestPrep.swift`, `TestPrepViews.swift`, `SharedStudyPack.swift`, and `SharedStudyPackViews.swift`. Related routes, quiz/flashcard sessions, source import, backend callables, tests, and inspected screenshots are committed together. The full development history is preserved in `/Users/awfasano/StudyAI-Backups/StudyAI-seven-study-features-2026-09-19.bundle` in addition to all earlier backups.

Progress is account-scoped, saved locally first, and queued for the existing private Firestore user subcollection. Shared packs add new server callables; they remain undeployed. Source originals are opt-in and device-only, with explicit removal. Coach drafts/completed attempts are local per account in this version. The backup contains source and Git history, not a copy of users' private study data. This is a local Mac backup, not an off-device copy, remote push, or App Store release.

## API and account audit

The follow-up audit tightens the paid AI boundary, protects quota fields, adds transactional server usage accounting, and fixes account-switch, shared-edit, deletion, billing identity, history, and generated-HTML issues. `API_AUDIT.md` records the tested scope and remaining deployment, billing-policy, data-migration, and account-deletion work. It does not claim the deployed service has these fixes.

Source, regression tests, rules, emulator coverage, and the audit report are preserved together on `codex/studyai-refresh`. Its additional recovery bundle is `/Users/awfasano/StudyAI-Backups/StudyAI-api-audit-2026-09-19.bundle`; earlier recovery copies remain untouched. This backup preserves code and Git history on this Mac, not private student data or an off-device copy.


## Full audit remediation preservation

The next local update resolves the complete prior audit's implementable findings: server-verified billing and daily allowances, durable AI retry identities, V2 rollout boundaries, resumable account/library erasure, App Check readiness, paginated history, revision-based progress conflicts, local privacy cleanup, bundled offline math, dependency remediation and full-history secret scanning. Live synthetic provider checks led to strict source/coach schemas, source-bound quotations, updated model selection and stable balanced quiz answers. `API_AUDIT.md` is the current item-by-item record; `VALIDATION.md` starts with the current evidence and labels older checkpoints as historical.

The companion recovery bundle is `/Users/awfasano/StudyAI-Backups/StudyAI-release-fixes-2026-09-19.bundle`. It contains the committed branch and reachable Git history, including authored tests and the offline math distribution/license. Earlier bundles, original working copies and Xcode archives are preserved. This remains a local Mac backup, not an off-device copy. Secrets, student material, temporary tools and simulator result bundles are excluded from Git; local verification evidence remains under ignored `artifacts/` and the XcodeBuildMCP result directory.

No remote push, backend deployment, purchase, App Store submission or production account mutation was made. Existing RevenueCat configuration is incomplete for the new backend and legacy subscriber identity migration still requires verification; preserving code does not complete those release steps.

## Subscription follow-up preservation

The billing follow-up corrects the local annual test price to the public listing's $34.99, refreshes the main screen after the paywall closes, rejects empty server entitlement configuration explicitly, and adds focused billing regression coverage. Its recovery bundle is `/Users/awfasano/StudyAI-Backups/StudyAI-billing-verification-2026-09-19.bundle`, containing the committed branch and reachable history through this follow-up. Earlier bundles remain untouched. This is still a local source backup; private RevenueCat mapping and real purchase/restore verification require authenticated access and designated sandbox accounts.
