# Study features — September 2026

This update implements the seven requested features in the recovered native iOS app. It is local development work, not an App Store release. Use the AP home, Library, or My work to reach these tools.

| Feature | What works in this version | Where to start |
| --- | --- | --- |
| Fix my weak spots | Quiz submissions remember missed and unanswered questions. Short review rounds revisit them; later correct answers move those questions out of the weak-spot queue and into scheduled review. | My progress → Review my weak spots |
| AP free-response coach | Original Biology, Calculus AB, and U.S. History prompts, course-specific practice criteria, feedback tied to quotes from the student's response, hints, model responses, and revision history. Typed drafts and the last 30 completed attempts are retained locally per signed-in account. | AP home → Practice with the AP writing coach |
| My test is tomorrow | Combine notes, text files, PDFs, and pictures into one source-based guide, five cards, and a 5/10/15/20-question quiz. Choose a test date and available time for a bounded sequence of study blocks with saved checkmarks. | AP home → My test is tomorrow |
| Answers linked to notes | New generated cards and quiz explanations carry validated source IDs. Text references require an excerpt actually present in the selected paragraph; images link to the supplied image. Tap a link to inspect the source. | Explanation → source location |
| Shared class study packs | Members contribute named packs with notes, cards, and quizzes. Contributors and owners edit them; version checks protect concurrent changes. Members can flag content; report authors and editors can inspect feedback, and editors can record a resolution. | Library → Classmates → a library → Class study packs |
| Ten-minute daily sessions | Choose 5, 10, or 20 minutes for a small mix of due review and unseen questions, drawn from original AP tests and downloaded generated sets. The estimate is flexible, with no lost streak penalty. | My progress → Today's study mix |
| Resume and study offline | Quiz answers, position, results, flashcard checkpoints, and prep checkmarks save on the device. Downloaded sets include the guide/cards/quiz. Account progress queues for Firestore sync and retries when connectivity returns; guest data stays separate. | My progress → resume or offline shelf |

## Study progress and syncing

`StudyProgressStore` stores protected, atomic JSON files in Application Support, with separate hashed paths for each account and for guests. Source originals are excluded. Quiz attempts use stable IDs so re-opening results or retrying a sync does not count the same attempt twice. Incomplete rounds restore only against the matching question content. Daily and weak-spot launches start fresh after a completed round, while unfinished rounds resume.

Each signed-in entity syncs separately to `users/<uid>/studyProgress/<id>`. Immutable attempts merge by identity. Mutable records use server revisions and mutation IDs; device clocks do not select a winner. Conflicting edits remain queued until the student explicitly chooses the device or cloud version. Edits made during an upload stay pending, and account changes reject stale replies.

Queries paginate through all records, with a 30 MB local storage bound and an explicit error instead of silent truncation. The offline shelf accepts 20 downloaded sets. Download removal syncs as a tombstone; it does not delete separately saved My work documents or completed attempts. New My work saves use individual history documents and stable pages of 50; older subject documents remain readable. AI generation, feedback and chat require internet; local practice and bundled math rendering do not.

## Sources and test prep

Generation accepts up to three prepared images plus 12,000 combined text characters (48,000 UTF-8 bytes). Imported text documents and PDF text pages also share a combined limit of 12. PDFs are limited to 10 MB and 12 pages; scanned pages use the same three-image allowance. Text extraction from a PDF does not capture its diagrams; import those separately as images when needed. Oversized imports fail with an explanation rather than silently dropping pages.

Source retention is an explicit, off-by-default choice. The vault retains prepared JPEGs and extracted or pasted text, rather than original PDF/image files, in protected account-specific storage on that device, excluded from device backup. Generated cloud history, synced study sets, and shared packs exclude original inputs and validation-only citation excerpts; generated explanations may still quote the notes. Location labels may remain when retained sources are unavailable; the source viewer says so. Students can remove retained sources. Separately, the private server retry cache keeps generated replies, which may contain quoted notes or coaching answers, available for one hour; physical deletion runs asynchronously after expiry. This cache is not synchronized study history. A source link verifies a location and, for text, an excerpt match; it does not prove the AI's reasoning is correct.

Test-prep plans divide 15–180 selected minutes among guide review, recall, quiz practice, gap repair, and a break for longer plans. They respect the time remaining before the chosen test. A plan does not predict which questions the teacher will ask. Older five-question saved documents continue to open without new required fields.

## Coach and shared packs

The coach's criteria and examples are independently authored, informed by linked College Board course resources. Feedback is practice guidance, not official grading or an AP score prediction. It checks returned evidence quotes against the actual submitted answer and preserves the draft after failures. Completed history and signed-in drafts are local to this device in this version; they do not sync across devices. Guest drafts are session-only.

Shared-pack publishing is explicit: students choose a library and review the generated content before publishing. Shared original source pictures/notes and chat histories are excluded. Membership and edit permissions, bounds, concurrency, retries, reports, and cleanup are enforced by new Firebase callables. See [the backend contract](Backend/SHARED_STUDY_PACKS.md). Those new callables are not deployed by this update.

## Debug previews and release checks

`--preview-progress`, `--preview-test-prep`, `--preview-free-response-coach`, and `--preview-shared-packs` expose testable local flows. Existing source/chat/shell previews remain available. AI and shared-pack previews use visibly labeled injected content and do not call live AI or write cloud data. Progress previews use a separate local store; add `--preserve-progress-preview` to check relaunch behavior. Production builds do not expose these routes.

Native and emulator verification is recorded in `VALIDATION.md`. Before release, validate live AI quality and quota behavior with test accounts, deploy the reviewed shared callables/rules to the intended Firebase project, and check real two-device sync and physical iPhone/iPad behavior. Server billing, deletion and request receipts are now implemented; live RevenueCat/App Store configuration and signed-device checks remain release requirements. See `API_AUDIT.md` for the status of every earlier finding.
