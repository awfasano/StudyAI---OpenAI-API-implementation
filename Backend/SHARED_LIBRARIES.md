# Private AP study libraries

This is an invite-only, authenticated library API for the iOS app. It is separate from the recovered backend's legacy public deck endpoints. Nothing in this change deploys Firebase functions or changes existing users' data.

## Callable contract

All callables run in `us-central1`. Requests use Firebase callable authentication; clients must never send an authoritative UID or write these collections directly.

| Callable | Request | Response |
| --- | --- | --- |
| `sharedLibraryCreate` | `title`, `courseID`, `requestID` (UUID) | `{ library }` |
| `sharedLibraryJoin` | `inviteCode` | `{ library }` |
| `sharedLibraryList` | `{}` | `{ libraries: [...] }` |
| `sharedLibraryGet` | `libraryID` | `{ library, cards: [...] }` |
| `sharedLibrarySaveCard` | `libraryID`, `cardID` (UUID), `question`, `answer`, optional `unit` | `{ card }` |
| `sharedLibraryDeleteCard` | `libraryID`, `cardID` | `{ deleted: true }` |
| `sharedLibraryLeave` | `libraryID` | `{ left: true }` |
| `sharedLibraryDelete` | `libraryID` | `{ deleted: true }` |

A library is `{ id, title, courseID, cardCount, memberCount, isOwner, inviteCode, updatedAt }`. `updatedAt` is Unix milliseconds. Only the owner receives `inviteCode`; it is `null` for other members. No member names, emails, or UIDs are returned.

A card is `{ id, question, answer, unit, canEdit }`. `unit` defaults to an empty string. Client-created card UUIDs and request UUIDs must stay stable across retries. Card UUIDs are normalized to lowercase. Library IDs are opaque 32-character lowercase hexadecimal strings. Creating a library twice with the same account and request UUID returns the same library; changing the requested name or course under that UUID fails explicitly.

Supported courses are `ap-biology`, `ap-calculus-ab`, and `ap-us-history`.

## Membership and data lifecycle

- Only explicit invitation joins create membership. An authenticated user who knows a library ID still cannot read it.
- An owner can share the invitation code. Codes contain 80 random bits (20 hexadecimal characters), accept lowercase/spaces/hyphens, and are looked up using a SHA-256 digest.
- Members can add cards and edit/delete their own cards. Owners can edit/delete any card in their library. Permissions are checked again inside every write transaction.
- Members can leave. Access ends immediately, while previously contributed cards remain available to the remaining members. Communicate this before leaving.
- Owners use Delete Library instead of Leave. Deletion removes all cards and the invitation and updates every member's library index in one bounded transaction. Communicate that this removes the library for everyone.
- Joins, card saves, card deletion, leaving, and library deletion are safe to retry. A card saved with the same UUID updates that card rather than duplicating it.

## Bounds and storage

Limits: 20 libraries per account, 30 members per library, 200 cards per library, and 60 callable requests per account per fixed minute. Failed invitation attempts also consume the rate limit. These bounds are enforced transactionally, with no public invitation search. An invitation code is a bearer capability: anyone receiving it can explicitly join until the library reaches capacity or is deleted.

Text limits: name 80, question 500, answer 2,000, and unit 80 Unicode code points. Empty required fields, control characters, and HTML tags are rejected. Mathematics containing ordinary less-than/greater-than comparisons is accepted. Clients render strings as plain text.

The collections `sharedLibraries` (with `cards` subcollections), `sharedLibraryInvites`, `sharedLibraryMemberships`, and `sharedLibraryUsage` are server-owned. `firestore.rules` explicitly denies client reads/writes to them. There are no additional composite index requirements. Libraries contain private membership UID arrays only on the server. Read payloads are bounded and contain no member identifiers.

## Local validation and release checks

From `Backend/functions`, run:

```sh
npm test
npm run validate
```

The suite includes 16 shared-library service tests and 9 existing AI helper tests. The shared tests use an in-memory transaction double that stages writes, rolls back failures, requires all reads before writes, and serializes concurrent transactions. It validates authentication, membership isolation, ownership, peer edit rejection, idempotency, join/card/library limits, rate limiting, invitation collisions, field validation, leave revocation, and complete library deletion. These unit tests do not validate production credentials, deployed rules, network behavior, or the Firebase emulator itself. A separate integration script now verifies the real Firebase Admin SDK, Auth emulator tokens, Firestore transactions, direct-access rules, and the exported callable HTTP bindings on localhost.

The integration test passed seven scenarios (eight TAP tests including the enclosing test) with three separate local Auth accounts. It verifies duplicate/concurrent requests, owner/member/outsider permissions, card editing/deletion, leaving/rejoining, complete deletion, and Firestore rules denying direct reads and writes. The HTTP smoke serves the real exported callable handlers through their Express middleware; it verifies token authentication and Firebase response/error envelopes for list/get. It does not run the full Cloud Functions runtime or exercise iOS networking against a deployed backend.

To reproduce from the repository root with Node 20 and Java 21 installed:

```sh
npm --prefix Backend/functions ci
npm install --prefix artifacts/emulator-tools firebase-tools@14.26.0 --ignore-scripts --no-audit --no-fund
PATH="/opt/homebrew/opt/openjdk@21/bin:$PATH" \
  node artifacts/emulator-tools/node_modules/firebase-tools/lib/bin/firebase.js \
  emulators:exec --only auth,firestore --project demo-studyai \
  --config Backend/firebase.shared-library-emulators.json \
  'GCLOUD_PROJECT=demo-studyai npm --prefix Backend/functions run test:integration'
```

The Java path above is the discovered Homebrew Java 21 installation on this Mac; use your Java 21 installation elsewhere. The integration script refuses to start without both localhost emulator hosts and a `demo-` project ID. The runner starts isolated ports 8186/9196 and stops them after the test; the script deletes its own local test accounts and documents even when a check fails. Logs from verification are in ignored `artifacts/shared-library-emulator/`.

Before release:

1. Run the checked-in emulator suite again after any backend/rule change, and stage the complete callable deployment with the iOS client.
2. Validate create → join → add/edit → peer denial → refresh/practice → leave → owner delete from two actual iOS sessions. Check signed-out, offline, expired-code, and retry behavior.
3. Verify direct Firestore access to every new collection and nested cards is denied by the deployed rules. The Admin SDK intentionally bypasses rules, so callable authorization tests alone do not validate deployed rules.
4. Confirm the iOS app's Firebase project matches the intended staging environment before deployment. Deploy only the new shared-library functions and the reviewed rules; a blanket deployment could also change the recovered legacy AI/public-deck endpoints.
5. Review account deletion cleanup. Deleting a Firebase Auth user alone does not remove their existing shared-library ownership, membership indexes, usage record, or contributed cards. The app already has an outstanding account cleanup requirement; integrate an authenticated cleanup/ownership policy before shipping shared libraries broadly.
6. Plan Firebase App Check enforcement once the iOS client is configured. These functions currently require Firebase Auth and enforce account quotas, but do not require App Check tokens.

No production data, invitation, library, deployment, or test user is created by the unit suite.

## Dependency review

`npm audit fix --ignore-scripts` updated the lockfile within the existing manifest ranges, without `--force` or direct major-version changes. `firebase-admin` moved from 13.7.0 to 13.10.0 and `firebase-functions` from 7.1.1 to 7.4.0; OpenAI remains 6.27.0. The Functions update brings Express 5 transitively, which is why the actual callable HTTP middleware is included in the integration smoke. The service API and function signatures are unchanged.

The production dependency audit dropped from 21 package findings (including 2 critical and 7 high) to 8 moderate package findings, with no remaining high or critical findings. All remaining findings propagate from [the uuid optional-buffer bounds-check advisory](https://github.com/advisories/GHSA-w5hq-g745-h8pq) in the Firebase Admin/Google Cloud dependency chain. That advisory concerns UUID v3/v5/v6 calls with a supplied buffer. The new library code uses Node's `crypto.randomUUID` and `crypto.randomBytes`, but the transitive dependency remains in the runtime and still needs an SDK migration review. npm proposes a breaking upgrade to `firebase-admin` 14.4.0 to remove the chain; it was deliberately not applied in this bounded change. Audit JSON reports are saved beside the emulator logs.
