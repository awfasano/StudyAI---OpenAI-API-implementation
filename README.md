# StudyAI / AIcademy

Recovered native iOS app, refreshed September 19–20, 2026. The public name is AIcademy; the project/bundle retain StudyAI. The user-requested Terra **3.0 (5)** candidate has a verified signed archive/export and acknowledged upload. Apple processing is complete, export compliance is cleared, and build 5 is selected in the saved version draft, replacing build 4. The page remains Prepare for Submission with manual release. No App Review submission or new tester invitation occurred; real purchase verification and content limits remain gates. See [release status](RELEASE_3_STATUS.md) and [model migration](MODEL_MIGRATION_3.md).

## Open and run

Open `StudyAI.xcodeproj` in Xcode, select the **StudyAI** scheme, and run on an iPhone or iPad simulator. The active app uses Swift Package Manager. The old Pods, workspace, build products, and Node dependencies are recovery remnants, not required for this build. `Package.resolved` pins the dependencies used for validation.

The welcome screen offers **Try a sample**: an eight-card Biology session that works offline without an account. Sign in to use the existing Firebase-backed generation and saved library. Developer UI previews can launch a Debug build with `--preview-study-shell`; this changes the displayed screen only, supplies no authenticated user, and is unavailable in Release.

## AP study and shared libraries

The default study path now focuses on **AP Biology, AP Calculus AB, and AP U.S. History**. The original subject tools remain under **All subjects**. AP generation carries the selected course and reasoning goals into the assistant, with concept explanations, recall questions, and free-response practice.

**Library** has four collections:

- **Tests:** six original five-question mini-tests across the three AP courses. Answer offline, submit explicitly, review explanations, retry missed/unanswered questions, or discuss the results with Carlisle. These are untimed skill checks, not complete AP exams or predicted scores.
- **Decks:** 25 original questions with explanations, course/topic search, unit filters, and offline recall rounds. Also accessible from the welcome screen without an account. These are starter materials, not a complete course or official exam questions. Each course links to its College Board framework.
- **Classmates:** authenticated libraries with invitation codes, original card contributions, and named study packs containing notes, cards, and quizzes. Members can flag confusing content; contributors and owners can edit their packs and resolve feedback. Existing card editing/deletion, practice, member leaving, and owner deletion remain available. Sharing uses the system share sheet, with no automatic invitations or messages.
- **My work:** the existing personal generation history remains available, alongside explicitly saved study sets made from photos or notes. Saved sets reopen with their guide, flashcards, quiz, and material chat.

The sharing callables are deployed in `studyai-a9aaf`; disposable-account API checks cover membership, contributions, stable retries and feedback. Basic online quiz/weak-spot synchronization passed across iPhone/iPad simulators; shared-library UI and concurrent/offline conflict flows still need verification. A normal app session never supplies sample shared data or bypasses authentication. See [the sharing contract and validation guide](Backend/SHARED_LIBRARIES.md) for limits, permissions, lifecycle, and remaining release checks.

## Use photos or notes

Choose **Use photos or notes** from the AP home or **All subjects**. Select photos or screenshots, import images, UTF-8 text files, or PDFs, or paste notes. Multiple imports combine into one draft, supporting up to **three images** and **12,000 text characters** (also limited to 48,000 UTF-8 bytes). Image imports accept files up to 25 MB and prepare orientation-correct JPEGs with a maximum 2,048-pixel edge and 1 MB encoded size. PDFs have a 10 MB/12-page limit; scanned pages use the three-image allowance. See [source handling and test prep](STUDY_FEATURES.md#sources-and-test-prep) for combined-import limits and optional device-only source retention.

Choose **5, 10, 15, or 20 quiz questions** (10 by default). After signing in, choose **Create my study set** to send the selected material to AI. The result contains a study guide, **five flashcards**, and the selected number of multiple-choice questions with explanations. Larger quizzes work best with detailed notes; a short or incomplete AI response is rejected with a retry message. Practice the cards, take the quiz, or choose **Chat about this study set** to discuss the generated material with Carlisle. Check AI-created explanations against the original notes; these are study exercises, not official AP questions or predicted exam scores.

All new native AI requests share `AppConfig.aiModelID = "gpt-5.6-terra"`. Candidate reasoning is medium for source study sets, low for coaching, and none for material/legacy chat, the subject generator and grammar. Older server defaults, model entries and receipt hashes remain compatible, and all six V1 exports remain unchanged. Five V2 endpoints accept Terra; final medium-reasoning `getMessagesV2` redeployment is complete. See [migration configuration and limits](MODEL_MIGRATION_3.md).

Choose **Save to My work** to keep the generated set in the existing native history. Saving is explicit: original images and source notes are not stored in that history entry. Quiz answers and scores now save in My progress, alongside resumable flashcard practice and downloaded study sets. Chats remain session-only.

The topic-based generator also offers 15- and 20-question multiple-choice formats. AP recall practice offers 5, 10, 15, or 20 questions and opens with 10 selected. Existing five-question saved sets remain readable. Very long material can exceed chat's existing context limit; the chat shows a truncation notice, and completed quizzes offer chat on individual questions.

Debug builds accept `--preview-source-study` for a clearly marked local preview. It shows a fixed example, does not generate content from supplied pictures or notes, and performs no live AI calls or cloud saves. `--preview-saved-source-study` opens that example through the real saved-document renderer. Real synthetic text/photo generation has passed through the deployed callable and native parser. Complete authenticated native saving/reopening and physical-device import flows still need validation.

Before running the photo-picker UI test on a fresh simulator, add the included original notes fixture with `xcrun simctl addmedia <simulator-UUID> StudyAIUITests/Fixtures/source-notes.png`. The test selects a simulator photo and checks its attachment; it never sends the picture to a live AI service.

## Chat with the material

**Ask Carlisle** now uses one shared chat interface from AP decks, individual flashcards, shared libraries, completed test results, saved documents, and the generator. The selected source is visible and inspectable. Test review attaches the student's choices, correct answers, and explanations; individual-question chat preserves its original question number and A–D labels. Chat requires Firebase sign-in; offline tests and decks do not.

New candidate requests use `getMessagesV2` with the shared Terra model and explicit none reasoning. Reference text is bounded and passed as untrusted user data, with only recent successful conversation turns. Errors retain the editable question and offer retry. Account changes clear both conversation and private source material. Chats last only for the open session; quiz scores and resumable answers are saved in My progress.

For isolated UI validation, Debug builds also accept `--preview-material-chat`. This route is clearly marked as a local preview, uses an injected client with deterministic failure/replies, performs no AI calls, and is excluded from Release.

Screenshots: [AP tests](Preview/ap-tests.png), [test results](Preview/ap-test-results.png), [chat entry](Preview/material-chat.png), [AP study home](Preview/ap-study-home.png), [AP library](Preview/ap-library.png), [recall practice](Preview/ap-calculus-practice.png), and [AP generator](Preview/ap-generator.png).

## Changes in this recovery

- Playful rounded typography, lavender/mint/peach accents, Carlisle mascot, and a simpler study setup.
- Offline flashcards with answer reveal, self-rating, a round summary, and practice of missed cards.
- Topic entered on the home screen carries into the existing generator; all six stored subject areas are reachable.
- Callable requests finish with a result or error, use a 120-second client timeout, and reject malformed/empty responses. Closing or timing out does not cancel a request already running on the server. Updated clients reuse persisted request receipts for exact retries; unknown outcomes require an explicit new request.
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

Backend tests require Node 22 but no credentials or live Firebase project:

```sh
node --check Backend/functions/index.js
node --test Backend/functions/*.test.js
```

See `VALIDATION.md` for the completed checks and `RECOVERY.md` for source/archive evidence. Local test logs, simulator screenshots, and result bundles live under ignored `artifacts/`.

The seven requested study features are implemented locally: weak-spot review, the AP free-response coach, test-tomorrow prep, source-linked explanations, shared class packs, daily study mixes, and offline/resumable progress. See [STUDY_FEATURES.md](STUDY_FEATURES.md) for entry points, behavior, privacy, and release limits. The earlier product rationale is in [FEATURE_IDEAS.md](FEATURE_IDEAS.md).

The subsequent [API and account audit](API_AUDIT.md) adds server request bounds and atomic AI allowance reservations, protects quota fields, fixes account-switch/retry races, and restricts generated HTML. Its V2/access/sharing/deletion changes and compatible rules are now deployed. The six retained legacy exports keep their previous behavior; the new protections must not be attributed to them.

## Before an App Store update

The September 20 rollout deployed 29 new exports, compatible rules/indexes/TTL and preserved all six original exports. Additive Terra support is deployed to the five V2 AI endpoints; final medium-reasoning `getMessagesV2` redeployment is complete. RevenueCat mapping/secret are configured; the optional webhook is undeployed. The Terra candidate passed 252 native unit tests and targeted actual-response parser checks; backend checks passed 109 unit tests, lint and 31 syntax checks. Build 4 previously passed 250 unit plus two UI tests and archive/export/upload. Six iPhone and four iPad screenshots are saved in App Store Connect. [VALIDATION.md](VALIDATION.md) separates these checkpoints.

Remaining release work:

1. Complete real Apple sandbox purchase/restore, expiry/transfer and anonymous legacy-subscriber mapping. Keep existing V1 functions unchanged until verified migration and installed-client compatibility support replacement.
2. Build 5 is processed, selected in the saved draft and compliance-cleared; signed archive/export and four final deployed callable checks passed. No new tester invitation was made. Keep App Review on hold while real purchase/paid restore remains unverified after the authorized iPhone installation and launch and content limitations remain outstanding.
3. Verify physical-device attestation, native authenticated history round trips and concurrent/offline progress conflicts. Basic online completion/weak-spot synchronization has passed across two simulators. App Check enforcement remains off pending device evidence and adoption metrics.
4. Review representative AP content. Terra medium completed both source fixtures, with better explanations and no plainly wrong keyed answer among 25 reviewed questions, but recurring ambiguity remains. High text20 returned no reply at 60.187 seconds; high photo5 completed. This is not an academic benchmark pass; see [the local content review](artifacts/release3-terra-evaluation/CONTENT_REVIEW.md).

The recovered branch has not been proven byte-for-byte equivalent to the old released binary. The Terra source is tagged `v3.0-build5-terra-candidate` and preserved in an additional restore-tested local bundle; exact paths and verification scope are in [RECOVERY.md](RECOVERY.md). Earlier backups remain intact. An off-device backup is still needed.
