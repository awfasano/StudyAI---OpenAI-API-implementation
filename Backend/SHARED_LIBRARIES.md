# Private AP study libraries

**September 19–20 remediation supersedes historical status below.** Node 22/Admin 14 and the targeted UUID update now pass a zero-finding dependency audit. Server billing/daily quotas, retry receipts, deletion guards and scheduled cleanup are implemented. App Check providers/configuration and capacity bounds are included; enforcement awaits deployment metrics. Read [SERVER_ALLOWANCE_AND_RETRIES.md](SERVER_ALLOWANCE_AND_RETRIES.md) and [the current full audit](../API_AUDIT.md) for release status. Older counts and remaining-work paragraphs below are retained as the original sharing implementation record, not the current release checklist.

This is an invite-only, authenticated library API for the iOS app. It is separate from the recovered backend's legacy public deck endpoints. Nothing in this change deploys Firebase functions or changes existing users' data.

## Callable contract

All callables run in `us-central1`. Requests use Firebase callable authentication; clients must never send an authoritative UID or write these collections directly.

| Callable | Request | Response |
| --- | --- | --- |
| `sharedLibraryCreate` | `title`, `courseID`, `requestID` (UUID) | `{ library }` |
| `sharedLibraryJoin` | `inviteCode` | `{ library }` |
| `sharedLibraryList` | `{}` | `{ libraries: [...] }` |
| `sharedLibraryGet` | `libraryID` | `{ library, cards: [...] }` |
| `sharedLibrarySaveCard` | `libraryID`, `cardID` (UUID), `question`, `answer`, optional `unit`; updated clients also send `expectedVersion` and stable `requestID` | `{ card }` |
| `sharedLibraryDeleteCard` | `libraryID`, `cardID`, optional `expectedVersion` | `{ deleted: true }` |
| `sharedLibraryLeave` | `libraryID` | `{ left: true }` |
| `sharedLibraryDelete` | `libraryID` | `{ deleted: true }` |

A library is `{ id, title, courseID, cardCount, memberCount, isOwner, inviteCode, updatedAt }`. `updatedAt` is Unix milliseconds. Only the owner receives `inviteCode`; it is `null` for other members. No member names, emails, or UIDs are returned.

A card is `{ id, question, answer, unit, version, canEdit }`. Existing stored cards without a version read as version 1. `unit` defaults to an empty string. Client-created card UUIDs and request UUIDs must stay stable across retries. Card UUIDs are normalized to lowercase. Library IDs are opaque 32-character lowercase hexadecimal strings. Creating a library twice with the same account and request UUID returns the same library; changing the requested name or course under that UUID fails explicitly.

Supported courses are `ap-biology`, `ap-calculus-ab`, and `ap-us-history`.

## Membership and data lifecycle

- Only explicit invitation joins create membership. An authenticated user who knows a library ID still cannot read it.
- An owner can share the invitation code. Codes contain 80 random bits (20 hexadecimal characters), accept lowercase/spaces/hyphens, and are looked up using a SHA-256 digest.
- Members can add cards and edit/delete their own cards. Owners can edit/delete any card in their library. Permissions are checked again inside every write transaction.
- Members can leave. Access ends immediately, while previously contributed cards remain available to the remaining members. Communicate this before leaving.
- Owners use Delete Library instead of Leave. Deletion first removes the invitation and every membership index in a transaction, retaining a private owner/time tombstone. All endpoints then deny access. Cards and packs are removed with individual document commits, so accumulated pack reports cannot exceed the Firestore transaction request limit. An interrupted cleanup is resumed by repeating the owner deletion request. The private library tombstone prevents an old creation request from recreating deleted content.
- Joins, leaving, and deletion are safe to retry. Updated card saves send `expectedVersion: 0` for creation, or the captured card version for an edit, plus a stable UUID `requestID`. The latest identical retry returns the saved result; stale edits/deletes fail with `aborted`, and a reused request ID with different content fails. Card deletion retains a small author/version tombstone, preventing delayed creates from resurrecting it. Older clients may omit version/request fields and retain last-write-wins behavior for live cards; they cannot resurrect tombstones.

## Bounds and storage

Limits: 20 libraries per account, 30 members per library, 200 active cards and 1,000 total card IDs including tombstones per library, and 60 callable requests per account per fixed minute. Failed invitation attempts also consume the rate limit. These bounds are enforced transactionally, with no public invitation search. An invitation code is a bearer capability: anyone receiving it can explicitly join until the library reaches capacity or is deleted.

The raw library request envelope is capped at 20,000 UTF-8 bytes, including unknown fields. Rate-limit document IDs use an account hash and library-specific namespace.

Text limits: name 80, question 500, answer 2,000, and unit 80 Unicode code points. Empty required fields, control characters, and HTML tags are rejected. Mathematics containing ordinary less-than/greater-than comparisons is accepted. Clients render strings as plain text.

The collections `sharedLibraries` (with `cards` subcollections), `sharedLibraryInvites`, `sharedLibraryMemberships`, and `sharedLibraryUsage` are server-owned. `firestore.rules` explicitly denies client reads/writes to them. There are no additional composite index requirements. Libraries contain private membership UID arrays only on the server. Read payloads are bounded and contain no member identifiers.

## Local validation and release checks

From `Backend/functions`, run:

```sh
npm test
npm run validate
```

The sharing suite now contains 19 library tests and 11 pack tests, using an in-memory transaction double that stages writes, rolls back failures, requires reads before writes, and serializes transactions. It covers authentication, ownership, membership revocation, version conflicts, stable retries, tombstones, interrupted cleanup, bounds, and rate limits. These are complemented by the real emulator integration suite.

The September 19 API audit passed all 52 backend unit tests and 17 emulator scenarios (18 TAP tests including the enclosing test). Integration uses separate local Auth accounts, real Firestore transactions and rules, real Storage rules, exported callable HTTP middleware, and a fake AI provider. It verifies direct-access denial, profile quota/entitlement forgery denial, owner-only progress and Storage access, concurrent versioned cards/packs, delete/write races, retry prevention after deletion, actual AI ledger reservations/settlement, and legacy deck publish/import/unpublish behavior. No live provider, production Firebase project, or deployed callable is contacted. It does not run the complete deployed Cloud Functions runtime.

To reproduce from the repository root with Node 20 and Java 21 installed:

```sh
npm --prefix Backend/functions ci
npm install --prefix artifacts/emulator-tools firebase-tools@14.26.0 --ignore-scripts --no-audit --no-fund
PATH="/opt/homebrew/opt/openjdk@21/bin:$PATH" \
  node artifacts/emulator-tools/node_modules/firebase-tools/lib/bin/firebase.js \
  emulators:exec --only auth,firestore,storage --project demo-studyai \
  --config Backend/firebase.shared-library-emulators.json \
  'GCLOUD_PROJECT=demo-studyai npm --prefix Backend/functions run test:integration'
```

The Java path above is the discovered Homebrew Java 21 installation on this Mac; use your Java 21 installation elsewhere. The integration script refuses to start without all three localhost emulator hosts and a `demo-` project ID. The runner starts isolated ports 8186/9196/9296 and stops them after the test; the script deletes its own local test accounts and documents even when a check fails. Logs from verification are in ignored `artifacts/shared-library-emulator/`.

Before release:

1. Run the checked-in emulator suite again after any backend/rule change, and stage the complete callable deployment with the iOS client.
2. Validate create → join → add/edit → peer denial → refresh/practice → leave → owner delete from two actual iOS sessions. Check signed-out, offline, expired-code, and retry behavior.
3. Verify direct Firestore access to every new collection and nested cards is denied by the deployed rules. The Admin SDK intentionally bypasses rules, so callable authorization tests alone do not validate deployed rules.
4. Confirm the iOS app's Firebase project matches the intended staging environment before deployment. The subsequent API audit also changes AI/public-deck callables: stage and review that complete coordinated change with the rules and client. See `../API_AUDIT.md`; do not use an unreviewed blanket deployment.
5. Review account deletion cleanup. Deleting a Firebase Auth user alone does not remove their existing shared-library ownership, membership indexes, usage record, or contributed cards and retained tombstones. The app already has an outstanding account cleanup requirement; integrate an authenticated cleanup/ownership policy before shipping shared libraries broadly.
6. Plan Firebase App Check enforcement once the iOS client is configured. These functions currently require Firebase Auth and enforce account quotas, but do not require App Check tokens.

No production data, invitation, library, deployment, or test user is created by the unit suite.

## Dependency review

`npm audit fix --ignore-scripts` updated the lockfile within the existing manifest ranges, without `--force` or direct major-version changes. `firebase-admin` moved from 13.7.0 to 13.10.0 and `firebase-functions` from 7.1.1 to 7.4.0; OpenAI remains 6.27.0. The Functions update brings Express 5 transitively, which is why the actual callable HTTP middleware is included in the integration smoke. The service API and function signatures are unchanged.

The production dependency audit dropped from 21 package findings (including 2 critical and 7 high) to 8 moderate package findings, with no remaining high or critical findings. All remaining findings propagate from [the uuid optional-buffer bounds-check advisory](https://github.com/advisories/GHSA-w5hq-g745-h8pq) in the Firebase Admin/Google Cloud dependency chain. That advisory concerns UUID v3/v5/v6 calls with a supplied buffer. The new library code uses Node's `crypto.randomUUID` and `crypto.randomBytes`, but the transitive dependency remains in the runtime and still needs an SDK migration review. npm proposes a breaking upgrade to `firebase-admin` 14.4.0 to remove the chain; it was deliberately not applied in this bounded change. Audit JSON reports are saved beside the emulator logs.

## Rules audit follow-ups

Profile creation permits the app's safe zero/free signup defaults, but cannot initialize `tokensUsed`, `tokenBudget`, or `lastRequest`. Clients cannot alter/remove these fields or token/subscription/Stripe entitlement fields later. Informational daily counters remain client writable; enforced AI accounting lives under server-only `aiUsage`. Existing profile documents that were writable under older rules require a separate production-data review before trusting old quota overrides; this audit did not inspect production.

Storage create/update keeps the existing strict less-than-10-MiB cap. Owner deletion is checked separately because delete requests have no new `request.resource`. Other accounts and guests cannot upload, overwrite, read, or delete the private fixture. Storage download URLs remain bearer capabilities if a user deliberately shares one.

Deletion immediately revokes access even if cleanup fails, but interrupted cleanup still needs a retried owner request (or operational cleanup by a trusted administrator); no scheduled cleanup worker is introduced. Root library tombstones retain only owner UID and deletion time and require an account-retention policy.
