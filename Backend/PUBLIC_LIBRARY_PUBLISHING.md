# Publishing the public AP study library

**December 2, 2026.** Catalog version 41 contains 41 packs, 351 flashcards, and 483 multiple-choice questions. The latest biology, calculus, and history packs each include a written exercise and worked answer. Open **Explore AIcademy packs** and tap **Refresh collection**. [See the new packs and ten earlier topic tests](public-library/editorial/EXPANSION_2026_12_02.md).

This is a **developer command-line authoring tool**, not an admin website or a student publishing feature. It validates original editorial packs and can publish them using an operator's existing Firebase Admin credentials. It does not use an app login, a callable publishing endpoint, or a client admin flag.

**October 15, 2026 publication.** catalog version 28 contains **28 published packs, 327 flashcards, and 327 multiple-choice questions**. The [October 15 expansion record](public-library/editorial/EXPANSION_2026_10_15.md) documents nine new edition-1 packs adding 108 cards and 108 questions, exact anonymous reads, and preservation of all 19 earlier packs. Version **3.1 remains publicly available**, reconfirmed through Apple’s public lookup on October 15; its reader supports these additions without a new binary or submission. Students can open **Explore AIcademy packs > Refresh collection**. The [October 10 record](public-library/editorial/EXPANSION_2026_10_10.md) preserves the preceding catalog milestone. Local validation alone does not establish publication; production receipts and read verification do.

## Files and prerequisites

- CLI: [`functions/scripts/public-library.js`](functions/scripts/public-library.js)
- Authoring/service module: [`functions/lib/public-study-library.js`](functions/lib/public-study-library.js)
- Original sample: [`public-library/ap-calculus-ab-polynomial-derivatives.json`](public-library/ap-calculus-ab-polynomial-derivatives.json)
- Credential-free CLI tests: [`functions/public-library-cli.test.js`](functions/public-library-cli.test.js)
- Read protocol and storage contract: [`PUBLIC_STUDY_LIBRARY.md`](PUBLIC_STUDY_LIBRARY.md)

Use Node 22 and the backend's installed dependencies. All commands below run from `Backend/functions`. `validate`, `preview`, and default dry runs require no credentials and never initialize Firebase. An applied write uses Firebase Admin's Application Default Credentials (ADC) and requires an explicit project ID. A Firebase CLI login alone is not an ADC configuration; use the operator's existing approved credentials and IAM access.

The CLI accepts no token, password, key-file contents, or impersonation flags and does not print credentials or raw SDK errors. It does not change rules, deploy functions, or grant permissions. It also does not perform an OpenAI call.

## 1. Review and validate the local pack

```sh
node scripts/public-library.js validate ../public-library/ap-calculus-ab-polynomial-derivatives.json
node scripts/public-library.js preview ../public-library/ap-calculus-ab-polynomial-derivatives.json
```

`validate` reports the pack ID, course, title, counts, and normalized content size. `preview` additionally prints the exact normalized public payload for editorial review. Both return `dryRun: true`, `writes: 0`, and `remoteStateChecked: false`. Unknown input properties are excluded by the same whitelist validator the publisher uses; inspect the preview so an unsupported field is not mistaken for published content.

The local file shape is:

```json
{
  "id": "ap-calculus-ab-polynomial-derivatives",
  "courseID": "ap-calculus-ab",
  "summary": "An original, focused starter exercise.",
  "content": {
    "schemaVersion": 1,
    "title": "A short title",
    "notes": "Plain-text notes.",
    "cards": [],
    "questions": []
  }
}
```

Cards use `{id, question, answer}`. Quiz questions use `{id, prompt, options, correctOptionIndex, explanation}`. Use a stable, unique UUID for every card and question; IDs must be unique across both arrays. Every question requires exactly four nonblank, case-insensitively distinct options and an integer correct answer index from 0 through 3.

| Field | Bound |
| --- | --- |
| Pack ID | 1–80 lowercase letters/digits, with single internal hyphens; stable across updates |
| Course ID | `ap-biology`, `ap-calculus-ab`, or `ap-us-history` |
| Summary | 500 Unicode scalar values, at most 2,000 UTF-8 bytes |
| Title / notes | 120 / 12,000 Unicode scalar values |
| Cards / quiz questions | At most 50 / 20 |
| Card question / answer | 700 / 1,500 Unicode scalar values |
| Quiz prompt / each option / explanation | 700 / 350 / 1,500 Unicode scalar values |
| Content JSON | At most 80,000 UTF-8 bytes |
| Input file | At most 90,000 bytes, including whitespace; use a regular JSON file |
| Published manifest | At most 100 active packs and 300,000 UTF-8 bytes |

At least one note, card, or question is required. Text is trimmed, plain text, and bounded separately by UTF-8 bytes; HTML and nonprinting control characters are rejected. The version is publication metadata managed by the publisher, not an author-supplied content field. Pack and catalog versions are bounded at 1,000,000,000.

## 2. Preview a publishing or withdrawal operation

```sh
node scripts/public-library.js publish ../public-library/ap-calculus-ab-polynomial-derivatives.json
node scripts/public-library.js unpublish ap-calculus-ab-polynomial-derivatives
```

These commands **do not write** without `--apply`. `--dry-run` makes that intention explicit. You may include `--project` and `--expected-version` in a dry run to review the intended target, but it remains local-only: it does not check that a project exists, that a pack is present, that a version matches, or that the catalog has capacity. Previewing withdrawal validates the pack ID; it does not confirm that the pack is published.

## 3. Publish to an explicitly selected project

Before an intended write, inspect `publicStudyPacks/<pack-id>` and `publicStudyCatalog/live` using an existing authorized Firestore console/Admin session. A new ID uses expected version `0`. An update uses the pack's current stored version, and a withdrawn ID uses its tombstone version. The manifest's version is separate; do not substitute it for the pack version.

The following is an **example command**, not a record of an executed publication. Replace `YOUR_PROJECT_ID` with the exact intended Firebase project ID:

```sh
node scripts/public-library.js publish ../public-library/ap-calculus-ab-polynomial-derivatives.json \
  --apply --project YOUR_PROJECT_ID --expected-version 0
```

All three options are required. Environment defaults such as `GCLOUD_PROJECT` are not used in place of `--project`. Standard Admin SDK emulator routing still applies: if `FIRESTORE_EMULATOR_HOST` is set, Firestore connects to that emulator. Check the current environment when deliberately choosing between a local emulator and a remote project.

The publisher validates again, then atomically writes the latest body to `publicStudyPacks/<pack-id>` and its summary to `publicStudyCatalog/live`. A successful operation increments both the pack version and the manifest version. The CLI prints a compact acknowledgment containing the project, pack ID, pack version, and catalog version; it does not print credentials or private account metadata.

Only the latest pack body is stored. To revise the sample after a confirmed initial version `1`, edit its local file, validate and preview again, inspect the current remote state, then publish with that actual current version. Do not guess `1` merely because an earlier command was attempted.

## 4. Withdraw or republish a pack

After inspecting the current pack version, an intended withdrawal is:

```sh
node scripts/public-library.js unpublish ap-calculus-ab-polynomial-derivatives \
  --apply --project YOUR_PROJECT_ID --expected-version 1
```

Here `1` is illustrative; supply the actual current pack version. Withdrawal atomically removes the manifest entry and replaces the pack body with a tombstone containing its ID, incremented version, timestamp, schema, and withdrawal state. Notes, cards, and questions are no longer in the stored latest body. This does not erase material a student previously downloaded to their device.

To republish that ID, use the current tombstone version as `--expected-version`; do not restart at `0`. Republishing increments the version again. A repeated withdrawal of an already withdrawn pack is rejected, and stale versions cannot overwrite newer edits.

## Handling errors and uncertain results

- **Local file/schema errors:** fix the file or fields, then run `validate` and `preview`. No publisher was initialized for these failures.
- **Missing write options:** supply both the intended project and inspected expected version; the CLI will not infer them.
- **`version-conflict`:** another revision exists. Read both current documents, reconcile the content, and decide whether the new edit is still appropriate. Then use the current pack version.
- **`access`:** check ADC, the project, and operator IAM permissions. The CLI does not bypass access controls or alter permissions.
- **`state` / `capacity`:** inspect schema consistency, publication state, catalog size, and version limits. Do not directly modify just one of the manifest/body pair.
- **`write-unconfirmed`:** an acknowledgment was lost or another unexpected write error occurred. The transaction may have committed. Read the current pack and manifest before deciding whether another operation is needed.

The CLI does not resubmit a failed write operation automatically. Firestore may internally retry a transaction after contention; the transaction checks the expected pack version each time. An old expected version is never silently upgraded to the newest value. Exiting successfully means the publisher acknowledged that operation, not that a released client has fetched the new catalog.

## Original sample and editorial review

The sample is a small Calculus AB Unit 2 starter on polynomial derivatives, interpreting a tangent slope, and constructing a tangent line. It includes original notes, three flashcards, and three questions. It is independently authored, not official exam material, a complete unit, or an educator endorsement.

The calculations were reworked during local authoring:

| Item | Checked result |
| --- | --- |
| Notes: `p(x) = 2x^3 - 5x + 4` | `p'(x) = 6x^2 - 5`; `p(1) = 1`, `p'(1) = 1`; tangent `y = x` |
| Card: `q(x) = 4x^3 - 6x + 9` | `q'(x) = 12x^2 - 6` |
| Question 1: `f(x) = 3x^4 - 2x^2 + 7` | `f'(x) = 12x^3 - 4x`, answer index `1` |
| Question 2: `g(x) = x^3 - 4x + 2` | `g'(2) = 3(2)^2 - 4 = 8`, answer index `2`; `g(2) = 2` is the point's height |
| Question 3: `h(x) = x^2 + 3` | Point `(1, 4)`, slope `2`, tangent `y = 2x + 2`, answer index `0` |

Each quiz has four distinct options and one mathematically correct answer. That review and schema validation do not establish exam coverage, student outcomes, or the accuracy of future editorial packs. Review each changed answer and explanation before an intended publication.

## Credential-free verification

```sh
node --test public-library-cli.test.js
node --check scripts/public-library.js
node node_modules/eslint/bin/eslint.js --max-warnings 0 scripts/public-library.js public-library-cli.test.js
```

The CLI tests inject a publisher and exercise default dry runs, required flags, malformed inputs, preview normalization, exact version forwarding, withdrawal, sanitized errors, and unconfirmed writes. They also validate the checked-in sample with the actual backend validator. They do not require ADC and do not write to a Firebase project.
