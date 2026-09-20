# Server allowances, billing, retries, and rollout

Current September 20, 2026: 29 new exports, compatible rules/indexes/TTL are deployed to `studyai-a9aaf`; all six originals remain unchanged. The five V2 AI endpoints support Terra, with source-medium deployment complete. Final text20, coach, legacy HTML and grammar passed exact replay/accounting. Native **3.0 (6)** passed 254 units, signed archive/export/upload and two physical-device smoke checks. Build 6 is processed, export-compliance-cleared, selected and saved after reload. App Review submission is confirmed: **Waiting for Review** after reload at 19:01 UTC (minute precision), verified by 19:01:48 UTC. No tester invitation or production release occurred. Physical monthly Apple Sandbox purchase and paid Restore now pass with fresh server Premium; see [billing verification](../DEVICE_BILLING_VERIFICATION_3.md). Cross-account transfer, expiry/lapse, legacy subscriber mapping, signed-device attestation and concurrent/offline conflicts remain unverified. See [release status](../RELEASE_3_STATUS.md), [model migration](../MODEL_MIGRATION_3.md), and [rules evidence](RULES_RELEASE_COMPATIBILITY.md). Historical profile grants cannot establish anonymous RevenueCat identity; do not overwrite V1.

## Callable contracts

Strict AI endpoints are `getDataV2`, `getMessagesV2`, `getDataWithImageV2`, `getDataGrammarV2`, and `generateStudyPlanV2`. Their existing request/response fields remain; requests additionally require:

- `expectedUserID`: captured Firebase UID, exactly matching authenticated caller.
- `requestID`: UUID for one logical request.
- `requestCreatedAt`: Unix milliseconds captured with that UUID, within the preceding 24 hours, with at most 5 minutes future clock skew.

An exact retry preserves all three and its original material/options. Changed input or an intentional fresh generation uses a new pair. Receipt hashes cover validated provider input, operation, timestamp, and relevant stored-plan metadata. No prompt or uploaded image is stored in the receipt.

The proposed source-tree V1 adapter would apply the same validation, verified billing and daily allowances if deployed. For old apps lacking retry identity, it injects the authenticated UID and a new server UUID/time; those requests cannot provide response-loss deduplication. It also maps old `gpt4`, `gpt3`, `gpt-3.5-turbo`, and `gpt-4` aliases to `gpt-4.1-mini`. This is request-shape compatibility, not verified entitlement compatibility. Do not deploy these unsuffixed exports in phase 1. Keep the existing live V1 implementations in place until anonymous-to-Firebase RevenueCat identity mapping, purchases/restores, old request formats, and the changed daily policy have been verified with installed legacy builds. Historical client-written profile grants must never become the migration authority. Retiring V1 or enforcing App Check on it also requires adoption evidence.

`getStudyAccess({expectedUserID, feature: "generator" | "grammar", refreshBilling?: Bool})` returns:

```json
{"policyVersion":2,"feature":"generator","isPremium":false,"dailyLimit":3,"remainingFreeUses":3,"resetAt":1790035200000,"remainingTokens":100000,"dailyTokenLimit":100000}
```

`syncStudyBilling({expectedUserID})` forces RevenueCat verification and returns `{generator: snapshot, grammar: snapshot}`. Native success counters are informational only; clients must not grant or increment authoritative allowance.

`getDataGrammarV2` is always classified as grammar in the deployed V2 service. All other AI operations, including chat, coaching and study plans, consume generator allowance. A client feature hint cannot select a cheaper bucket.

## Source-study structured responses

`getMessagesV2` (and the compatibility handler) accepts optional `responseKind: "study_set"` with `questionCount` in 5/10/15/20. The server builds a strict Responses `text.format` JSON schema; clients cannot supply their own schema. The root is `{result: ...}`, where result is either the complete study set or `{error: "unreadable_source"}`. Exact question/card/option counts and field bounds are structural constraints. Native validation checks quotation membership and unique options; meaningful academic content requires separate semantic review and is not established by parser success. Every source reference requires `id` and `quote`. The server extracts the native message's bounded `study_reference.source_index` and binds each supplied ID to the correct quote type: image IDs permit only null; paragraph IDs permit only exact source excerpt enums. A paragraph up to 500 graphemes is one choice; longer paragraphs are split into contiguous chunks at sentence/whitespace boundaries. Chunks are never stitched. Short paragraphs below 8 graphemes cannot supply a citation. The index is limited to 150 unique locations and 48,000 aggregate text bytes, and indexed pictures must match attached images. One shared `$defs` reference avoids duplicating excerpt enums throughout the schema. These constraints establish that a quoted span exists in the given source; they do not prove that the answer is factually supported by that span. `sourceWarnings` is required but may be empty. Ordinary chat without `responseKind` retains its existing text response behavior.

This uses the documented [Structured Outputs subset](https://developers.openai.com/api/docs/guides/structured-outputs): a root object, nested `anyOf`, closed objects, required fields, nullable values and bounded arrays. The change addresses an observed live fixture where a prompt-only request for 20 questions returned 21. Local tests verify schema selection and the exact production service argument; live output quality remains a separate provider fixture check.

## Structured free-response coaching and model selection

`responseKind: "free_response_coach"` uses the existing one-user-message JSON reference (`practice_criteria` and `student_answer`). The server validates at most ten unique IDs from the current nine authored catalog criteria, bounded task/criterion text, and an answer of at most 6,000 graphemes / 24,000 UTF-8 bytes. It constructs a strict root `{summary, criteria, hint}` where `criteria` is an object whose required keys exactly match the supplied criterion IDs. Each entry has the matching `criterionID`, a constrained status, literal evidence, an explanation, and a next step. Native readers also retain compatibility with earlier array responses.

Shared schema definitions limit evidence to exact contiguous answer excerpts of at most 500 graphemes / 2,000 UTF-8 bytes. `shown` and `developing` require a nonempty excerpt; `notYet` and `uncertain` may use the empty string. Structural validity and exact quotation do not establish correct assessment, so native checks and live feedback review remain necessary. The server rejects arbitrary schemas and invented/duplicated criterion IDs.

All new native AI flows explicitly select `AppConfig.aiModelID = "gpt-5.6-terra"`. Candidate settings are source-study medium reasoning, coaching low, and chat/legacy/grammar none, with current-turn reasoning context and bounded high-detail images. Additive Terra support is deployed to the five V2 endpoints; final medium-reasoning `getMessagesV2` redeployment is complete. Existing older model entries, omitted-model defaults and canonical receipt hashing remain unchanged: omitted grammar and the inactive study-plan path still default to `gpt-5-mini`. Unsuffixed live V1 implementations are untouched. The existing source/coach schemas, source-quote checks, output limits, conservative reservations and private replay contracts remain in place. See [the migration configuration and measured limits](../MODEL_MIGRATION_3.md). A model or reasoning change is not evidence of academic correctness.

## Server policy

Policy version 2 starts a fresh server-owned daily ledger. It never migrates grants/counters from historical profile `subscribed`, `tokenBudget`, `tokensUsed`, daily counters, or subscription strings. Free accounts receive 3 generator sessions and 2 grammar sessions per UTC day. Premium has no session-count cap, but has a visible 1,000,000-token daily fair-use ceiling; free accounts default to 100,000 tokens/day. `dailyLimit` always describes the free session limit; premium UI must use `isPremium` and the token fields rather than describe usage as unlimited.

`STUDYAI_FREE_DAILY_TOKENS` and `STUDYAI_PREMIUM_DAILY_TOKENS` can override budgets, restricted to integer 12,000–10,000,000. Reservations conservatively cover text bytes, serialized response-schema UTF-8 bytes (bounded to 128,000), model-specific image maximums, overhead, and requested output. Concurrent calls include pending reservations in both session and token checks. Each account has at most 2 active requests and 10 newly accepted requests/minute. A successful output settles actual reported tokens and one session. Explicit provider rejection refunds the reservation. Incomplete/empty output still charges reported token usage, but no successful session. Uncertain provider/network outcomes conservatively charge the reservation and one session; they never automatically call the provider again. The response does not promise a refund in that case.

UTC midnight resets daily counters. A late prior-day completion cannot debit or refund the next day. Abandoned reservations expire after 10 minutes and retain their conservative cost for their original day.

## Retry receipts

| Condition | Code | `details.reason` | Client action |
| --- | --- | --- | --- |
| Explicit provider rejection, no session charged | provider-specific | provider_rejected | Resolve issue, then intentionally start a fresh ID |
| In progress, under 10 minutes | aborted | request_in_progress | Retry the exact request after `retryAfterSeconds` |
| Uncertain provider outcome / stale pending | failed-precondition | request_outcome_unknown | Do not automatically create a replacement request |
| Result no longer cached | failed-precondition | request_result_expired | Explain expiry; an intentional new request costs allowance |
| Request older than 24 hours / clock skew | invalid-argument | request_expired | Start a fresh intentional request |
| Same ID, changed payload | failed-precondition | request_payload_conflict | Start a new ID with changed input |
| Captured account differs | failed-precondition | account_changed | Reopen the screen |
| Daily free sessions exhausted | resource-exhausted | daily_limit | Use `resetAt` |
| Daily token reservation too large | resource-exhausted | token_limit | Smaller request or wait for `resetAt` |

Completed response replay is available for one hour. A separate terminal receipt remains valid across the 24-hour request window, so expiry/removal of the output never reissues a provider call. `expiresAt` TTL policies must be enabled for collection groups `results` and `receipts`; the committed Firestore config includes them. TTL physical deletion is asynchronous, so one hour is the application retrieval window, not a guaranteed physical-erasure deadline. Cached output includes the raw generated reply and can contain quotations from notes or coaching answers; it is distinct from the native history that strips validation-only source excerpts. Output is private to the authenticated account through callable access only, denied to direct clients. Account deletion recursively removes both immediately when its drain completes.

`shareDeck`, `publishDeck`, `unpublishDeck`, `importSharedDeck`, and `importPublicDeck` require the same stable UUID/time pair; `expectedUserID` is checked when supplied. An atomic receipt and deterministic destination prevent duplicate public copies/imports/counters after a lost acknowledgment. A new publish replaces the prior owned public copy. Limits are 20 accepted changes/minute and 1,000/day/account. These five endpoints were absent from the original six-function deployment and are now deployed as new exports. Study-plan saves also have a deterministic destination and receipt so a replay cannot duplicate or resurrect a deleted saved plan.

## RevenueCat authority and setup

Required secret `REVENUECAT_SECRET_KEY` is a server REST API key for the correct RevenueCat project, compatible with the v1 subscriber GET and DELETE endpoints used here; never put it in the app. Confirm the key version when provisioning it; RevenueCat distinguishes [v1 and v2 credentials](https://www.revenuecat.com/docs/api-v2). The app's public SDK key does not replace this server secret. `REVENUECAT_ENTITLEMENT_IDS` is a comma-separated allowlist, defaulting to `premium,Premium,pro,Pro`, and must match the actual dashboard entitlement identifiers. These are distinct from App Store product IDs and RevenueCat package IDs. Firebase UID must be the RevenueCat app user ID. Confirm alias/restore/transfer behavior in staging with real sandbox transactions before launch.

Authenticated RevenueCat verification on September 20, 2026 established the following in project `32a549b5` (AIcademy), app `appa9beb71db2`:

| Configuration | Recovered client/server expectation | Verified dashboard state / remaining evidence |
| --- | --- | --- |
| RevenueCat iOS app | Bundle `com.waitedco.StudyAI`, public listing Apple app `6447424277`; SDK public key belongs to this app | Bundle matches and visible public key matches recovered source by SHA-256 comparison; both Apple credential sections display Valid credentials |
| Offering | Current offering, or `default` if no current offering is returned | `default` contains `$rc_monthly` and `$rc_annual`, linked to the matching monthly/annual Apple products; targeting selection was not separately inspected |
| Products | Local fixtures use `com.waitedco.StudyAI.premium_monthly` and `com.waitedco.StudyAI.premium_annual` | Both exact IDs are present and display Approved |
| Premium entitlement | Both subscription products grant an identifier in the server allowlist | `premium` is attached to exactly those two products and is already included in the backend allowlist |
| Identity and restores | Purchase/restore identifies the customer by Firebase UID before server verification | Transfer to new App User ID is configured. Physical monthly Sandbox purchase/paid Restore passed; build 6 retained QA sign-in and paid Restore passed again. Anonymous migration, cross-account transfer and expiry/lapse remain unverified. |

The older `com.waitedco.StudyAI.premium` product displays Not found, and its historical entitlement describes a token allowance. The separate `com.waitedco.StudyAI.buy3tokens` product is Approved. Neither legacy token entitlement was added to the subscription Premium allowlist or deleted. The current subscription offering uses the two Approved subscription products.

After explicit user authorization on September 20, 2026, the V1 key `StudyAI Firebase billing` was created in this RevenueCat project and stored as `REVENUECAT_SECRET_KEY` in Firebase project `studyai-a9aaf`. Secret version `1` is ENABLED. Reading back that exact version and comparing it in memory confirmed it matches the newly created RevenueCat key. The transfer used a memory-only pipe with local Firebase logging suppressed; no secret value was written to source, command arguments, debug files or the verification report. The provisioning step itself did not deploy functions; the subsequent authorized rollout deployed the new readers/worker with this secret. No identifiable existing staging target was found. The approved release uses designated production canary accounts with a narrow sandbox policy instead of creating an unapproved paid project.

The Integrations page shows zero active integrations and requires a plan upgrade for Webhooks. Purchase/restore verification uses direct REST lookup and does not depend on that optional integration. Keep the webhook deployment separate; `REVENUECAT_WEBHOOK_AUTH` is needed only if deploying `revenueCatWebhook`. Without it, revocation refresh relies on normal access checks and the two-minute cache. No plan upgrade was selected. Apple server-notification settings show No notifications received; this alone does not establish whether URLs are configured in App Store Connect, and the Apply action was not used.

The normal shared Debug Run scheme retains `Configuration.storekit`; the separate `StudyAI Sandbox` scheme supports real Apple sandbox verification without that local StoreKit override. Local product fixtures do not prove a purchase or restore. Use the designated sandbox tester and allowlisted Firebase reviewer/test account, and record the actual transaction environment. Ordinary production accounts still reject sandbox grants. [RevenueCat's Apple testing guide](https://www.revenuecat.com/docs/test-and-launch/sandbox/apple-app-store) describes the difference between local StoreKit fixtures and Apple sandbox transactions.

The server uses RevenueCat's [GET customer endpoint](https://www.revenuecat.com/docs/api-v1/customers) rather than trusting SDK or webhook entitlement flags. It verifies expiry, grace, refund and sandbox fields. Sandbox grants are rejected by default; `STUDYAI_ALLOW_SANDBOX_ENTITLEMENTS=true` is for isolated staging. For approved production review/testing only, `STUDYAI_SANDBOX_REVIEW_UIDS` permits at most 20 exact Firebase UIDs and requires `STUDYAI_SANDBOX_REVIEW_UNTIL` with an expiry no more than 90 days away. Policy-scoped cache checks invalidate removed/expired eligibility; no profile flag grants it. Current three-account review configuration expires November 19, 2026 at 23:59:59 UTC, while the global flag stays false. Verified data is cached for two minutes, with explicit refresh after purchase/restore. Missing configuration, malformed provider response, or unavailable verification fails closed rather than granting a free/premium guess. Explicit refresh is limited to six lookups/minute/account. A two-minute cache is an intentional maximum ordinary revocation delay; a delivered webhook forces refresh sooner.

`revenueCatWebhook` accepts POST only and authenticates a constant-time match to `REVENUECAT_WEBHOOK_AUTH` (at least 24 characters; configure the complete Authorization header value in RevenueCat). It bounds the request to 128 KB and at most 20 distinct candidate IDs across user IDs, aliases and transfer fields before checking for existing Firebase accounts. Events exceeding that candidate limit are rejected; customers with long anonymous alias histories therefore need attention during migration testing. For accepted events it refetches canonical customer state for existing accounts, ignores deleted accounts, and records processed event IDs for 14 days. This follows RevenueCat's [webhook guidance](https://www.revenuecat.com/docs/integrations/webhooks); repeated deliveries do not grant extra allowance. Optional HMAC validation is implemented if `REVENUECAT_WEBHOOK_SIGNING_SECRET` is explicitly supplied to the function environment, but only the Authorization secret is bound in the default export. Do not configure a signing secret in code without also provisioning/binding it securely.

Customer deletion accepts RevenueCat DELETE 200 or 404 as retry-safe completion; RevenueCat queues physical deletion asynchronously. It does not cancel an App Store subscription. Native account deletion explains the separate subscription-management step.

## App Check and deletion guard

`STUDYAI_ENFORCE_APP_CHECK` must be `true` or `false`; default is `false`. All callable exports, including deletion, take this policy. Follow Firebase's [App Check callable enforcement instructions](https://firebase.google.com/docs/app-check/cloud-functions): configure provider-capable clients, inspect metrics, then enable enforcement. Unit tests verify rollout configuration and HTTP integration exercises the real callable middleware with enforcement disabled. Real App Attest/DeviceCheck attestation remains a staging/device check; local tests do not claim it.

Callable capacity explicitly uses one full CPU and defaults to at most 10 instances with 8 concurrent requests per instance; explicit endpoint limits take precedence. The RevenueCat HTTP webhook uses the same 10/8 bounds. The deletion scheduler is separately restricted to one instance. These fleet limits supplement the per-account transaction limits; they are not a substitute for App Check or billing alerts.

Every ordinary callable in the new source implementation rejects an existing `accountDeletionJobs/{uid}` marker, including completed markers while old tokens could remain valid. AI reservations/settlements and library/pack/deck transactions repeat the guard inside the transaction. Firestore and Storage rules deny reads/writes for the same marker. Storage uses a cross-service Firestore rule lookup. The specific `roles/firebaserules.firestoreServiceAgent` role is deployed; isolated emulators and disposable production accounts verify the cross-service denial, including with still-valid tokens after deletion acceptance.

`deleteStudyAccount` delegates to the resumable cleanup module and requires a recent login plus expected UID. `processAccountDeletionJobs` runs every five minutes with a six-minute drain before cleanup; `enqueueDeletedStudyAccount` is a first-generation Auth delete trigger for older clients/console deletion. The scheduler requires the RevenueCat secret. Deploy/update gen1 and gen2 triggers deliberately; they are separate Firebase function generations.

Private UID namespaces are `users`, `aiUsage`, `aiRequests` (receipts + results), `billingEntitlements`, `billingRefreshUsage`, `billingEvents` (receipts), `legacyMutationRequests` (root rate counters + receipts), and existing shared membership/rate structures. Cleanup covers all of them. The marker TTL is seven days, longer than the stale-token window. These new protections do not retrofit an untouched, previously deployed V1 function. While V1 remains live without the new guards, the fleet cannot be described as having universal server allowances or deletion-marker enforcement. Stale-token behavior through those older endpoints must be included in the migration/retirement decision.

## Verification scope

Local Node 22 / Firebase Admin 14 tests cover billing, quota/version migration, UTC accounting, receipt states, legacy mutations, deletion and sharing. Final Terra checks passed **109 unit tests**, lint and **31 syntax checks**; the initial checkpoint passed 108 tests. Evidence: `artifacts/release3-terra-evaluation/final/` from the repository root. Earlier isolated integration passed 23 TAP tests (22 scenarios plus enclosing suite), covering middleware/transactions/rules and resumable deletion with injected provider failures. Deployed canaries passed AI replay/accounting, sharing/rules and deletion. Build 6 passed **254 native units**; earlier actual-response parser checks remain structural evidence. Final deployed review found no known materially wrong keyed answer in its inspected sample, with weak/ambiguous distractors and narrow coverage remaining. Representative/educator review provides additional coverage, not an Apple approval requirement. Physical monthly Apple Sandbox purchase and explicit paid Restore passed with fresh server Premium for both features; build 6 repeated paid Restore after an in-place upgrade. See [VALIDATION](../VALIDATION.md), [billing record](../DEVICE_BILLING_VERIFICATION_3.md) and [content review](../artifacts/release3-terra-evaluation/CONTENT_REVIEW.md).

## Ordered release checklist — current phase-1 status

The earlier staging-first plan was superseded by explicit authorization to use designated production canary accounts: no existing StudyAI staging target was identifiable, and no new paid project was created. The following distinguishes completed infrastructure work from pending external validation.

1. **Complete:** verify production project/app/bundle and RevenueCat product/entitlement mapping; provision OpenAI and RevenueCat REST secrets securely. The optional webhook secret remains unprovisioned because the webhook is not deployed.
2. **Complete:** deploy only the named new-function groups, compatible rules/indexes/TTL and Storage cross-service IAM. Rules preceded deletion enablement. Verify new exports, scheduler privacy and unchanged original six exports. Keep Node 22, npm 11.19.1 and the tested CLI pinned; never use an unscoped function deployment.
3. **Complete:** designated-account free access, synthetic AI/replay/quota, sharing, progress/rules/Storage and full account-deletion checks. No old student records or arbitrary account grants were used.
4. **Purchase/paid Restore complete; migration coverage pending:** the physical app completed a monthly Sandbox purchase period and paid Restore with server-confirmed Premium; build 6 retained the QA session and repeated paid Restore. Earlier simulator empty restore remains negative-path evidence. Cross-account transfer, expiry/lapse and anonymous-to-Firebase migration remain unverified; use a paid legacy installation that purchased anonymously for that coverage. The observed older subscription lineage does not prove identity transfer. Global sandbox grants remain off and the review allowlist remains bounded/expiring.
5. **Release processing and remaining coverage:** build 6 passed 254 native units, signed archive/export/upload and two physical-device smoke checks. It is processed, export-compliance-cleared, selected and saved after reload. App Review submission is confirmed: **Waiting for Review** after reload at 19:01 UTC (minute precision), verified by 19:01:48 UTC. No new tester invitation or production release occurred. Builds 4/5 and their earlier test evidence remain preserved, with six iPhone/four iPad screenshots saved. Authenticated history round trips, concurrent/offline conflicts, complete student-data retention and monitoring ownership remain unverified. Basic online two-simulator quiz/weak-spot sync passed. Final deployed content has no known materially wrong keyed answer in the inspected sample; broader representative/educator review would add coverage without creating an additional Apple approval requirement. See [release status](../RELEASE_3_STATUS.md).
6. **Gated:** inspect App Check metrics and verify signed-device attestation before enforcing it on new callables. Do not include V1 until attestation/adoption and legacy billing compatibility are established.
7. **Separate optional change:** enable a RevenueCat webhook only after its plan/configuration is approved, its authorization secret provisioned, and TEST/redelivery/long-alias behavior checked. Direct REST billing works without it.
8. **Separate migration phase:** replacement/retirement of V1 requires verified subscriber mapping, old installed-client compatibility, accurate daily-policy messaging and an approved approach to its remaining quota/deletion/security exposure. Source adapters are not proof of compatibility. Never trust historical profile grants to bridge billing identities.

## Explicit phase-1 deployment groups

The corresponding named groups were executed against authorized project `studyai-a9aaf` on September 20; receipts are in `artifacts/backend-release-2026-09-20/`. These templates document future scoped operations, not permission for an additional deployment. Run from the repository root, replacing `PROJECT_ID` only with the verified authorized target. Keep the Firebase CLI, Node 22 and npm 11.19.1 pinned to the validated release environment. Deploying an explicit function-name list updates only those selected names. Do not use bare `firebase deploy`, `--only functions`, or a wildcard/codebase-wide function selector in phase 1.

Rules, indexes, and TTL configuration (shared across client versions):

```sh
firebase deploy --project PROJECT_ID --config Backend/firebase.json --only "firestore:rules,firestore:indexes,storage"
```

New V2 AI functions:

```sh
firebase deploy --project PROJECT_ID --config Backend/firebase.json --only "functions:getDataV2,functions:getMessagesV2,functions:getDataWithImageV2,functions:getDataGrammarV2,functions:generateStudyPlanV2"
```

New access verification:

```sh
firebase deploy --project PROJECT_ID --config Backend/firebase.json --only "functions:getStudyAccess,functions:syncStudyBilling"
```

New private class-library callables:

```sh
firebase deploy --project PROJECT_ID --config Backend/firebase.json --only "functions:sharedLibraryCreate,functions:sharedLibraryJoin,functions:sharedLibraryList,functions:sharedLibraryGet,functions:sharedLibrarySaveCard,functions:sharedLibraryDeleteCard,functions:sharedLibraryLeave,functions:sharedLibraryDelete"
```

New class-pack callables:

```sh
firebase deploy --project PROJECT_ID --config Backend/firebase.json --only "functions:sharedPackList,functions:sharedPackGet,functions:sharedPackSave,functions:sharedPackDelete,functions:sharedPackReport,functions:sharedPackResolve"
```

New deck callables (approved and deployed separately):

```sh
firebase deploy --project PROJECT_ID --config Backend/firebase.json --only "functions:shareDeck,functions:publishDeck,functions:unpublishDeck,functions:importSharedDeck,functions:importPublicDeck"
```

New account-deletion callable and gen2 scheduler, followed by the separate gen1 Auth trigger:

```sh
firebase deploy --project PROJECT_ID --config Backend/firebase.json --only "functions:deleteStudyAccount,functions:processAccountDeletionJobs"
firebase deploy --project PROJECT_ID --config Backend/firebase.json --only "functions:enqueueDeletedStudyAccount"
```

The committed `firestore:indexes` configuration includes the `expiresAt` TTL policies for collection groups `receipts`, `results` and `accountDeletionJobs`; all three are active. Wait for composite indexes to become ready. Physical TTL deletion is asynchronous. Cross-service Storage IAM is separately documented in RULES_RELEASE_COMPATIBILITY.md.

The optional `revenueCatWebhook` is excluded from every group above. Deploy it only as a separately approved operation after provisioning its authorization secret. Check function discovery and deployed generation after each group. The Auth trigger must not replace a function of another generation. No command above selects an unsuffixed V1 AI function or `seedPublicLibraryIfEmpty`; all six original exports must retain their source/update metadata until a separately approved migration.
