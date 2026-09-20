# Rules compatibility and scoped release

The recovered `c5076485` signup writes `subscribed: 0`, zero `tokensRemaining`
and `tokensMonthly`, an empty `stripeID`, and `receivedTokens: false` to
`users/<Firebase UID>`. The current app creates Boolean `subscribed: false`,
zero balances and Boolean `receivedTokens: true`. Both free signup forms are
accepted. Numeric subscription values other than integer zero, string flags,
positive/negative initial balances, premium plans, nonempty payment identifiers,
and initial `tokensUsed`, `tokenBudget` or `lastRequest` remain denied.

After creation, the protected profile fields cannot be changed or removed by
the client. V2 access and allowances come from verified RevenueCat state and the
private server ledger, never these legacy profile flags. The recovered app also
attempted client-side +50,000 email-verification and +250,000 purchase token
increments. The inspected production rules already denied those balance updates.
This release does not restore them: allowing arbitrary client increments would
restore an entitlement bypass. The recovered source is not proof of the exact
currently installed App Store binary, whose latest source was lost.

Existing `users/<uid>/Past Questions/<document>` ownership remains compatible.
The new `historyEntries` schema and `studyProgress` revision/timestamp checks are
unchanged. All owner paths also require no `accountDeletionJobs/<uid>` marker,
including a completed marker. Client access cannot clear that marker or directly
read/write server billing, AI, invitation, membership, or shared-pack roots.

Storage remains restricted to `users/<uid>/**` and uploads strictly smaller than
10 MiB. Deletes are evaluated separately because there is no new resource size
on delete. The same Firestore deletion marker blocks reads, uploads and deletes.
Production deployment requires the Storage service agent's specific
`roles/firebaserules.firestoreServiceAgent` role, not a general data-access role.

## Verification

The isolated `demo-studyai` Auth/Firestore/Storage emulator run passed 23 TAP
tests (22 scenarios plus the enclosing suite). This includes both signup forms,
elevated/ill-typed signup rejection, blocked old token bonuses, immutable grants,
owner-only legacy history, progress conflicts, paginated history, upload limits,
owner deletion, and pending/completed markers tested with a still-valid Auth
token independently of account disablement. No production student data was read.
Emulators and local fixtures were cleaned up.

Evidence: `artifacts/shared-library-emulator/release-rules-compatibility-emulator.log`.

## Explicit deployment groups

Run from the repository root with the validated Node 22/Firebase CLI environment.
Replace `PROJECT_ID` with the authorized target. These commands are the release
plan; their presence here does not mean they have been executed. Never deploy
all functions or use a codebase-wide wildcard. Preserve the five existing
unsuffixed AI functions and `seedPublicLibraryIfEmpty`.

New access/V2 endpoints can be canaried under the inspected production rules,
which already deny direct access to their server-owned collections. The complete
release also needs compatible global rules and indexes before deletion is enabled.

```sh
firebase deploy --project PROJECT_ID --config Backend/firebase.json --only "firestore:indexes"
firebase deploy --project PROJECT_ID --config Backend/firebase.json --only "functions:getStudyAccess,functions:syncStudyBilling,functions:getDataV2,functions:getMessagesV2,functions:getDataWithImageV2,functions:getDataGrammarV2,functions:generateStudyPlanV2"
firebase deploy --project PROJECT_ID --config Backend/firebase.json --only "functions:sharedLibraryCreate,functions:sharedLibraryJoin,functions:sharedLibraryList,functions:sharedLibraryGet,functions:sharedLibrarySaveCard,functions:sharedLibraryDeleteCard,functions:sharedLibraryLeave,functions:sharedLibraryDelete"
firebase deploy --project PROJECT_ID --config Backend/firebase.json --only "functions:sharedPackList,functions:sharedPackGet,functions:sharedPackSave,functions:sharedPackDelete,functions:sharedPackReport,functions:sharedPackResolve"
firebase deploy --project PROJECT_ID --config Backend/firebase.json --only "functions:shareDeck,functions:publishDeck,functions:unpublishDeck,functions:importSharedDeck,functions:importPublicDeck"
firebase deploy --project PROJECT_ID --config Backend/firebase.json --only "firestore:rules,storage"
firebase deploy --project PROJECT_ID --config Backend/firebase.json --only "functions:deleteStudyAccount,functions:processAccountDeletionJobs"
firebase deploy --project PROJECT_ID --config Backend/firebase.json --only "functions:enqueueDeletedStudyAccount"
```

`firestore:indexes` includes the committed history/cleanup composite indexes and
the `expiresAt` TTL policies for collection groups `receipts`, `results`, and
`accountDeletionJobs`. Wait for required indexes to become ready. Physical TTL
deletion is asynchronous; receipt replay limits are separately enforced in code.

The list creates 29 new exports, including the five newly approved legacy-deck
callables and the gen1 Auth deletion trigger. The RevenueCat webhook is optional
and excluded. Access/V2 functions need the existing enabled RevenueCat/OpenAI
secrets; the scheduled cleanup worker needs RevenueCat. Ordinary sharing/deck
functions and the deletion request/Auth trigger do not need provider secrets.

The pinned Firebase CLI discovers required APIs before filtering function names.
It can therefore enable Cloud Scheduler from the cleanup manifest even during a
scoped access-only deployment. Verify API/permission prerequisites first and
resolve any unexpected billing/service activation before starting deployment.
Keep App Check enforcement and global sandbox acceptance false during the initial
rollout. Reviewer-specific sandbox eligibility requires the separate bounded,
expiring server configuration; do not grant it through profile fields.

Retained V1 functions are not retrofitted by these deployments. Their handling of
stale tokens after account deletion and legacy entitlement migration still needs
explicit verification before claiming uniform protections across all app versions.

## Production rollout on 20 September 2026

The scoped groups above were deployed to the authorized `studyai-a9aaf` project.
All 29 new exports are active: 28 gen2 functions and the gen1 Auth deletion
trigger. The six existing functions retain their original source generations and
update timestamps. The optional RevenueCat webhook was not deployed. Both
composite indexes are ready, all three TTL policies are active, and both deployed
rulesets match the local files. Cloud Scheduler runs the private, OIDC-protected
cleanup worker every five minutes in UTC.

The rollout found two deployment configuration issues that local service tests
do not exercise. Callable CPU is now explicitly one full CPU, because the CLI
otherwise inherited a fractional allocation from an unselected old function
while validating the new concurrency limit. The build pins npm 11.19.1, matching
the clean-install-tested resolver for the existing dependency override. No
dependency graph changed. The failed first create also left seven new Cloud Run
services without their normal callable invoker policy; that policy was restored
only on those new services, and is now explicit in the callable options. Firebase
authentication remains required inside each callable. The scheduled worker does
not permit public invocation.

Production checks using disposable QA accounts passed all 27 callable anonymous
rejections, verified free access and billing snapshots, library creation/retry,
outsider rejection, invitation join, classmate card/pack contributions, save
replay, reports/resolution, and content deletion. Separate checks passed private
progress revisions, cross-account isolation, direct AI-ledger denial, Storage
upload/read/delete and guest denial. Synthetic content from these checks was
removed. Real deletion of the released QA account also passed: fresh
authentication and the callable accepted deletion, existing tokens immediately
lost data/callable access, and login was disabled. After the six-minute drain,
one explicitly triggered Cloud Scheduler run completed the worker, including
RevenueCat customer deletion, private data/files and Auth removal. The completed
protective marker remains. The reviewer and second QA account were preserved.

The Firebase app/API-key bundle restriction was also corrected: the old
`com.waited.StudyAI` permission remains, and the exact current
`com.waitedco.StudyAI` bundle is permitted. The current app's Firebase registration
was created and its actual downloaded configuration replaced the stale plist;
the Firebase project did not change. No secret value was written to deployment
logs. Global sandbox access and App Check enforcement remain false. Only the
three explicitly designated reviewer/test UIDs received sandbox eligibility,
expiring 19 November 2026 at 23:59:59 UTC; real RevenueCat purchases are still
required and ordinary customer policy is unchanged.

Evidence is under `artifacts/backend-release-2026-09-20`: deployment receipts,
`release-verification.json`, `anonymous-callables.json`, `smoke-access.json`,
`smoke-sharing.json`, `smoke-rules.json`, and `qa-deletion.json`. Backend tests
remain 103 passing, lint passes, and syntax validation covers 30 JavaScript files.
