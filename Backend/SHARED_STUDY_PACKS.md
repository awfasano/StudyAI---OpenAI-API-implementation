# Class study packs

Packs extend invite-only libraries without changing the existing library/card payloads. A member can contribute a named pack of plain-text notes, flashcards, and multiple-choice questions. The contributor and library owner can edit or delete it. Publishing from an imported study set copies only the generated material explicitly shown in the editor; original source drafts, images, private chats, and account metadata are not included.

## Callable contract

All endpoints require Firebase Auth and membership in `libraryID`. Library IDs retain the existing 32-character lowercase hexadecimal format; pack/item/request IDs are UUIDs. Errors for missing libraries and nonmembership are both `permission-denied`.

| Callable | Input beyond `libraryID` | Result |
| --- | --- | --- |
| `sharedPackList` | none | `{packs: [summary]}` |
| `sharedPackGet` | `packID` | `{pack}` |
| `sharedPackSave` | `packID`, `requestID`, `expectedVersion`, `content` | `{pack}` |
| `sharedPackDelete` | `packID`, `expectedVersion` | `{deleted: true}` |
| `sharedPackReport` | `packID`, `requestID`, `expectedVersion`, `targetID`, `reason`, `detail` | `{pack}` |
| `sharedPackResolve` | `packID`, `expectedVersion`, `reportID`, `resolution` | `{pack}` |

Content schema 1 is `{schemaVersion: 1, title, notes, cards: [{id,question,answer}], questions: [{id,prompt,options,correctOptionIndex,explanation}]}`. At least one note/card/question is required; questions have four distinct nonblank options and an integer answer index from 0 to 3. All item IDs are unique within the pack. Unsupported content schemas are rejected when opening or editing.

Summary fields are `id`, `title`, `version`, `cardCount`, `questionCount`, `canEdit`, `reportCount`, and `updatedAt` (Unix milliseconds). Detail adds `content` and `reports`. Responses do not expose member emails, account IDs, invitation codes, or request fingerprints.

New saves require `expectedVersion: 0`. Accepted saves increment the version. Repeating the latest save with the same request ID, author, and normalized content returns the existing result without incrementing. Changing content requires a new request ID. Stale versions return `aborted`; the app keeps the draft and asks the student to refresh before applying edits. A retry after another edit cannot overwrite that edit.

## Feedback and deletion

Any member can flag the pack (`targetID: "pack"`) or a current card/question UUID. Reasons are `confusing`, `incorrect`, or `other`; an explanation is required. Reports bind to the current pack version. Each person has one current report per pack; another submission replaces their previous feedback. The last 50 submission IDs per reporter/pack are retained for retry deduplication, preventing a delayed older retry from replacing newer feedback or reopening an already-resolved report within that window.

Only the reporter, contributor, and owner can read report details. Other members receive the open report count. Contributors and owners can record a resolution; resolution does not itself alter study content. Reports show their original version, allowing readers to distinguish feedback on earlier content. Opaque report IDs also bind to the specific submission, so an older resolution form cannot resolve a replacement report from the same person.

Pack deletion removes all notes, cards, questions, and reports. A small tombstone containing author ID/version/time prevents a late create retry from resurrecting deleted content. Deleting the entire library transactionally removes its active packs and tombstones along with existing cards, invitation, and member indexes. Existing account-deletion cleanup requirements described in `SHARED_LIBRARIES.md` also apply to contributed packs and feedback.

## Bounds and release

- 30 active packs per library; 100 total pack IDs including deletion tombstones. A library at the history limit must be replaced to create more packs.
- 120 title characters, 12,000 note characters, 50 flashcards, and 20 quiz questions. Card prompt/answer limits are 700/1,500; quiz prompt/option/explanation limits are 700/350/1,500. Text uses Unicode scalar counts with a separate UTF-8 byte bound.
- Normalized pack content is limited to 80,000 bytes. Up to 60 stored feedback authors per pack; report/resolution text is limited to 500 characters. Feedback details remain private to the authorized viewers above.
- 60 pack calls per account per minute in a server-owned transactional counter. App Check remains a release follow-up, consistent with existing shared-library functions.

No deployment is performed by this change. Deploy all six new callable exports and the updated `sharedLibraryDelete` together before enabling the cloud feature for users. Existing rules already deny direct access to every descendant of `sharedLibraries`, including packs. The iOS client shows an unavailable/removed error if an endpoint is missing and does not create pretend cloud content.

`npm test` includes nine pack service tests in addition to the prior 25 tests. The isolated integration script exercises real Auth tokens/Firestore transactions, callable HTTP envelopes, pack version conflicts, report visibility/resolution, deletion cleanup, direct-access denial, and own-user study-progress rules. It only accepts local Auth/Firestore emulator hosts and a `demo-` project and cleans up its fixture accounts and documents. The DEBUG iOS `SharedStudyPacksPreviewView` is separately labeled and uses injected in-memory clients with no cloud writes.
