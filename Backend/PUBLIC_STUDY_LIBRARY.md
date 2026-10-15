# Public AP study library

The editorial AP library receives compatible notes, flashcards, and quizzes without another app release. **October 15, 2026 status:** the deployed catalog is version 28, with **28 packs, 327 flashcards, and 327 multiple-choice questions**. The [October 15 expansion record](public-library/editorial/EXPANSION_2026_10_15.md) documents nine new edition-1 packs adding 108 cards and 108 questions, exact anonymous reads, and 19 preserved earlier packs. Version **3.1 remains publicly available**, reconfirmed through Apple’s public lookup on October 15; no new binary or submission was needed for this content. Students can open **Explore AIcademy packs > Refresh collection**. The [October 10 expansion](public-library/editorial/EXPANSION_2026_10_10.md) records the preceding catalog milestone. The library is separate from private `sharedLibraries`, legacy `publicDecks`, and the bundled AP starter catalog.

## Client contract

The two read-only Firebase callables run in `us-central1`. They accept signed-out users and do not require membership, a subscription, or an AI allowance. They use the existing App Check configuration, plus explicit invocation/capacity settings. No publish or unpublish callable is exported.

| Callable | Request data | Result |
| --- | --- | --- |
| `publicStudyLibraryList` | `{}` | `{schemaVersion: 1, version, updatedAt, packs: [summary]}` |
| `publicStudyPackGet` | `{packID, version}` | `{pack}` |

Requests are limited to 1,024 UTF-8 bytes and reject unsupported keys. A pack ID is a lowercase slug of 1–80 ASCII characters matching `^[a-z0-9]+(?:-[a-z0-9]+)*$`. Request versions must be integers from 1 through 1,000,000,000. Timestamps are nonnegative safe integer Unix milliseconds, not Firestore `Timestamp` objects.

A summary is:

```json
{
  "id": "biology-membrane-transport",
  "version": 1,
  "courseID": "ap-biology",
  "title": "Membrane transport",
  "summary": "Practice membrane transport reasoning.",
  "cardCount": 1,
  "questionCount": 1,
  "updatedAt": 1800000000000
}
```

A pack has `{schemaVersion: 1, id, version, courseID, summary, updatedAt, content}`. The content uses the existing [class study pack](SHARED_STUDY_PACKS.md) schema, without sharing metadata:

```json
{
  "schemaVersion": 1,
  "title": "Membrane transport",
  "notes": "Compare concentration and membrane permeability.",
  "cards": [
    {
      "id": "00000000-0000-0000-0000-000000000001",
      "question": "What crosses a selectively permeable membrane?",
      "answer": "Some substances cross more readily than others."
    }
  ],
  "questions": [
    {
      "id": "00000000-0000-0000-0000-000000000002",
      "prompt": "Which property matters for osmosis?",
      "options": ["Water potential", "Planet mass", "Moon phase", "Clock color"],
      "correctOptionIndex": 0,
      "explanation": "Water movement across the membrane depends on water potential."
    }
  ]
}
```

The example establishes the wire format; parser validation is not an academic quality review or a recommendation to publish the example.

## Bounds and validation

- Supported course IDs remain `ap-biology`, `ap-calculus-ab`, and `ap-us-history`. Adding a new course also requires client support; writing another course ID does not enable it.
- At most 100 published summaries; the complete manifest is limited to 300,000 UTF-8 JSON bytes. Pack responses are limited to 90,000 bytes, including an at-most-80,000-byte content object.
- Summary text is required, with at most 500 Unicode scalars / 2,000 UTF-8 bytes. Title is required, at most 120 scalars. Notes may be empty, at most 12,000 scalars. Text also has a four-bytes-per-scalar bound and excludes HTML and nonprinting controls.
- At most 50 cards and 20 questions per pack. Card questions/answers allow 700/1,500 scalars. Quiz prompts/options/explanations allow 700/350/1,500 scalars. Every quiz has four distinct nonblank options and an integer correct index from 0 to 3.
- Card and question IDs are UUIDs, normalized to lowercase and unique across both arrays. A pack must contain notes, a card, or a question.
- Pack versions start at 1. Catalog versions start at 1 after the first publication. Version 0 is reserved for the empty, never-published result: `{schemaVersion:1, version:0, updatedAt:0, packs:[]}`. A missing catalog returns exactly that empty result.
- Every summary timestamp must be no later than the catalog timestamp. A detail must match the published summary's ID, version, course, title, description, counts, and timestamp.

The public validator independently implements the existing plain-text content contract because the private pack validator is local to its service. Existing private endpoints are not refactored. Validators construct allowlisted DTOs; extra author IDs, source material, reports, request fingerprints, and other metadata are never copied into public responses. Raw input size is checked before extra fields are discarded.

## Storage and publication boundary

`publicStudyCatalog/live` contains the same validated manifest returned by the list callable. `publicStudyPacks/<slug>` holds the latest pack document or a withdrawal tombstone. Firestore rules explicitly deny every client read and write to both collections, including descendants. Only trusted Admin SDK code writes them; public clients use the callables.

The manifest is the publication boundary. A pack document without a manifest entry is not public. Detail reads use a single transaction for the manifest and pack, so they cannot combine publication states across an update. A listed but malformed/missing pack is unavailable; the server never returns an unlisted draft or silently substitutes another revision.

| Condition | Error |
| --- | --- |
| Bad request, ID, version, or request size | `invalid-argument` |
| Unknown/unlisted/withdrawn pack, including no manifest | `not-found` |
| Requested version differs from the published summary | `failed-precondition` — refresh and reopen |
| Malformed manifest, invalid stored pack, or summary/detail mismatch | `failed-precondition` — fail closed |
| Admin expected version is stale | `aborted` — inspect current state before trying again |
| Admin capacity or revision limit is reached | `resource-exhausted` |
| Admin unpublish targets a pack that is not currently published | `failed-precondition` |

Released version 3.1 retains up to 20 recently opened packs for offline study after a successful save; it does not automatically cache the whole catalog. An online withdrawal prevents subsequent successful fetches. It cannot erase copies already downloaded to a device that remains offline. A client should reconcile its cache after a successful catalog refresh, remove withdrawn/stale entries, and label offline copies appropriately. Use `(pack ID, version)` for cached content and practice identity; content from different versions must not reuse an immutable checkpoint identity.

## Trusted authoring API

The CommonJS default export from [public-study-library.js](functions/lib/public-study-library.js) is a factory:

```js
const makePublicLibrary = require("./lib/public-study-library");
const library = makePublicLibrary({getDB, HttpsError, now: Date.now});

// Local validation only; no database access.
const normalized = makePublicLibrary.validatePublishInput(input);

// Admin SDK operations; never exposed as callable exports.
const published = await library.publish(normalized, {expectedVersion: 0});
// => {pack, catalogVersion}
const withdrawn = await library.unpublish(normalized.id, {expectedVersion: published.pack.version});
// => {id, version, catalogVersion, unpublished: true}
```

Authoring input is `{id, courseID, summary, content}`. The public title derives from `content.title`, and counts derive from its arrays. Exported pure validators are `validatePublishInput`, `validateContent`, `validateSummary`, `validatePack`, and `validateManifest`; they return normalized allowlisted values or throw `PublicStudyValidationError`. `LIMITS`, `COURSES`, and `summaryFor` are also exported. Handler errors use the Firebase error codes above with safe messages.

Publish checks the current pack or tombstone version, validates the catalog and any existing publication, increments both revisions, and writes the pack plus manifest in one transaction. New IDs require expected version 0. Revisions and timestamps never go backward; a clock rollback cannot reorder publication timestamps. Updating an existing pack is allowed when the catalog is at its 100-pack limit, but adding another ID is not.

Unpublish removes the manifest entry and replaces the pack with `{schemaVersion:1, id, version, updatedAt, withdrawn:true}`, incrementing pack and catalog revisions together. It removes content, preserves the version, and blocks stale recreation. A deliberate republication must supply the tombstone's current version and receives a newer version. Never delete a tombstone or overwrite a published version directly.

Writes are optimistic operations, not request-ID replay operations. Retrying an old expected version returns `aborted`, including after a lost success response. Inspect current state rather than automatically reading the new version and resubmitting the same command. An unpublish repeated with the current tombstone version returns an explicit already-unpublished `failed-precondition`; it does not advance revisions again.

The [publishing CLI guide](PUBLIC_LIBRARY_PUBLISHING.md) documents `functions/scripts/public-library.js`. Validation, preview, and default dry runs stay local. An applied write requires an explicitly selected project and expected version. Deployment and production publication remain separate rollout operations.

## Verification and rollout reference

The focused [unit suite](functions/public-study-library.test.js) checks anonymous reads, empty catalogs, unpublished draft privacy, exact-version fetches, DTO redaction, malformed and oversized records, content limits, publication races, withdrawal/republication, capacity, and clock rollback. It uses the existing serialized, staged in-memory transaction double; it does not claim deployed Firestore or production callable verification. Configuration assertions check read-only callable exports and explicit collection deny rules.

Run with the repository's Node 22 toolchain:

```sh
cd Backend/functions
node --test public-study-library.test.js
node --test *.test.js
npm run lint
npm run validate
```

The [isolated emulator integration](functions/integration/shared-libraries.emulator.js) also exercises the real exported HTTP bindings and Firestore transactions: anonymous and authenticated public reads, direct-client denial, unlisted drafts, exact editions, updates, withdrawal, and stale publication attempts. Its `demo-` project and localhost guards prevent use against production. See the [preparation record](../PUBLIC_LIBRARY_PREPARATION.md) for the completed native, CLI, and emulator checks.

The initial rollout deployed only `publicStudyLibraryList` and `publicStudyPackGet` plus the reviewed rules, verified an empty anonymous read, then published the starter through the explicit Admin workflow and verified a client round trip. Future compatible content uses the publishing CLI and read verification; it does not require redeploying functions or rules. Do not deploy legacy exports or change existing private membership data as part of a content addition. Released version 3.1 provides the native reader for database-only additions; bundled Tests/Decks remain available as offline starters.
