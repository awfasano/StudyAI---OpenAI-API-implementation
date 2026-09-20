# Version 3 — GPT-5.6 Terra migration

The requested target is `gpt-5.6-terra`. The previously uploaded 3.0 (4) build uses the earlier models listed below; it must not be described as a Terra build. Terra was introduced in **3.0 (5)**. The submitted **3.0 (6)** build keeps the same AI configuration and adds a paywall accessibility fix. It is Waiting for Review with manual release enabled; see [release status](RELEASE_3_STATUS.md).

## Scope and compatibility

| Active workflow | Previous model | Chosen Terra configuration |
| --- | --- | --- |
| Study sets from text, photos, PDFs, or topic prompts | `gpt-5.4-mini`, low reasoning | Terra, medium reasoning after low/medium/high comparisons |
| AP free-response coach | `gpt-5.4-mini`, low reasoning | Terra, low reasoning |
| Material chat and legacy chat | `gpt-4.1-mini`, nonreasoning | Terra, explicit none |
| Legacy subject generator | `gpt-4o-mini` / `gpt-4o`, nonreasoning | Terra, explicit none; preserve separate Fast/Deep output budgets |
| Grammar correction | Server-selected `gpt-5-mini` | Explicit Terra request, none for quick editing; verify separately |

The existing Responses endpoint, strict study-set/coach schemas, native parsers, source citations, output limits, daily allowances, receipt replay, and `store: false` remain part of the release contract. There are no function tools in these requests. Preserve the existing manual chat-history handling; do not introduce provider-persisted conversations or optional new model features.

New native requests explicitly select Terra. Server defaults for requests that omit a model remain unchanged so that older pending receipt hashes can still be replayed. Grammar's move to none is an explicit latency choice and needs its own output check; it is not presented as preserving the prior model's implicit effort.

Terra defaults to medium reasoning, so effort must be explicit. Its omitted/auto image detail can preserve original dimensions; use bounded high detail for this app's already prepared images and retain conservative token reservations. Existing model entries remain available for compatibility. Historical evaluation fixtures and the six already deployed legacy V1 exports are preserved.

`getDataWithImage` and `generateStudyPlan` have no active native call sites. Their existing defaults should remain unchanged; explicit Terra requests must still receive supported parameters.

## Evidence and release state

- Account access is confirmed by model retrieval and one tiny synthetic Responses request: 1.81 seconds, 11 input tokens, 5 output tokens, no reasoning or cached tokens. Sanitized evidence: `artifacts/release3-terra-evaluation/probe-result.json`.
- The first six direct synthetic requests completed with one provider call and cached receipt replay each. They cover text20, photo5, coaching, chat, legacy HTML generation, and grammar. The four modern replies passed the actual native parsers. Final backend validation passed 109 tests, lint and 31 syntax checks; native validation passed 252 unit tests.
- Initial content review found two ambiguous source questions: text20 Q9 confused warming with a catalyst's effect on equilibrium; photo5 Q5 used an equilibrium-composition change as a distractor after adding substrate. Coaching and chat corrected the earlier observed problems in those particular examples. This is a limited sample, not an AP accuracy benchmark.
- The shorter source prompt still produced intervention/distractor problems at low effort. Medium completed text20 in 50.03 seconds and photo5 in 14.608 seconds. Review found no plainly wrong keyed answer in these 25 questions and fewer misleading explanations, but recurring ambiguous distractors and an overconfident inference remained. Medium is the source-study release-candidate choice; this is not a clean academic-quality benchmark.
- High text20 returned no provider response after 60.187 seconds, with unknown outcome and no reported usage; it was not retried. High photo5 completed in 26.03 seconds, but that does not establish high-effort reliability for the longer quiz. High was not selected.
- The additive five-V2 deployment and final medium-effort `getMessagesV2` deployment completed; every legacy and unselected function remained unchanged. Final deployment evidence is in `artifacts/release3-terra-evaluation/final/deployment-getMessagesV2.json`.
- Four actual production callable checks passed on a fresh free QA account: text20 (53 seconds including replay/access, 8,422 total tokens), coach (10 seconds, 1,847 tokens), legacy generation (12 seconds, 862 tokens), and grammar (4 seconds, 75 tokens). Exact replay returned an identical response without a second charge. The final allowance was zero of three generator sessions and one of two grammar sessions remaining, with Premium false and no policy override. Evidence: `artifacts/release3-terra-evaluation/final/callables/metrics.json`.
- Final deployed text20 had no plainly wrong keyed answer in the reviewed sample, but an ambiguous warming/equilibrium distractor, weaker irrelevant distractors and one imprecise option comparison remain. Coaching, grammar and the legacy answer-format fix behaved as intended in these examples. These are limited checks, not an AP accuracy benchmark. Final native fixtures combine deployed text20/coach with direct medium photo5 and the earlier none-effort chat; provenance is explicit in `artifacts/release3-terra-evaluation/final/fixture-provenance.json`.
- The signed 3.0 (5) archive and App Store export passed signature, bundle/version, iPhone/iPad and production-entitlement verification. IPA SHA-256: `6bb87e67698c8c43699a16dd89231553e03606963e2cf5790beda4bfdb7d05fa`. Evidence: `artifacts/release3-build5-distribution-verification.json`. Apple acknowledged upload at 16:06:14 UTC, delivery `1a68f260-300f-43f9-9cdd-c70c718de82b`, then completed processing. Its standard third-party encryption declaration was saved (France remains unavailable), and it was selected in the version 3.0 draft before build 6 superseded it. Evidence: `artifacts/release3-build5-upload-receipt.json` and `artifacts/release3-build5-app-store-upload.log`.
- Build 6 passed 254 native unit tests and signed archive/export verification. It was uploaded, processed, compliance-cleared and submitted for App Review on September 20, 2026 at 19:01 UTC (Apple's minute precision). The physical upgrade retained QA sign-in and passed explicit paid Restore again. AI/backend settings were unchanged. Evidence: `artifacts/release3-build6-review-submission.json` and [physical billing verification](DEVICE_BILLING_VERIFICATION_3.md).
- The final combined actual-response fixtures also passed the native parser test (one test, zero failures): `artifacts/release3-terra-final-service-parsers.xcresult`.
- The fresh Terra QA account was deleted through the real account-deletion flow. After the normal six-minute drain, Auth, private data, AI receipts/results, Storage and billing cleanup passed; the reviewer and other QA account were preserved. Evidence: `artifacts/release3-terra-evaluation/final/qa-terra-deletion.json`.
- Physical monthly Apple Sandbox purchase and paid Restore passed on build 5, with fresh server-verified Premium; paid Restore passed again on build 6. The earlier simulator attempt produced no transaction and remains historical negative-path evidence. Cross-account transfer, lapse reconciliation and production charges were not established by these checks.

## Prompt changes tied to observed failures

- Replace the long substrate-only caution in `SourceStudyRequest.instructions` with a shorter rule that keeps all options about the same measured outcome and checks the actual intervention. This covers temperature, pH, substrate, enzyme, and inhibitor changes. Thermodynamic questions remain allowed when the supplied source supports that exact intervention; reaction-rate distractors must not borrow unrelated equilibrium claims.
- Require the legacy HTML generator to repeat the full correct option text, avoiding letter/position-dependent answers. The initial response used alphabetic `<ol type="A">` labels; the existing sanitizer correctly strips attributes and renders numeric lists. The sanitizer remains unchanged.
- Preserve the remaining prompts, native parser requirements and schemas. Three affected source/photo/HTML fixtures were re-evaluated; source text/photo were also compared at medium and high effort. No further prompt or effort tuning is claimed.

The pending-receipt registry fingerprints the model as part of the payload. A pre-release build 4 request does not automatically match a new Terra request after updating; explicit older requests remain replayable on the backend. Build 4 was not publicly released, and the existing internal tester had no recorded build 4 install when checked. The migration does not add a cross-model receipt lookup or store raw prompts.

## Cost baseline

At the September 20, 2026 Standard short-context rates, Terra costs $2 per million uncached input tokens, $0.20 per million cached input tokens, $2.50 per million cache-write tokens, and $12 per million output tokens. This exceeds the prior mini-model rates per token. Measure actual successful requests before interpreting the quality/cost tradeoff. Daily limits remain three free generation sessions and two grammar sessions, with the existing server token caps; the model migration does not raise allowances or subscription prices. No Fast service tier is enabled by the app's legacy Fast/Deep output-budget control.

Initial measured Standard-tier requests, including cache writes and reasoning output:

| Fixture | Seconds | Estimated API cost |
| --- | ---: | ---: |
| 20-question text study set | 43.634 | $0.066878 |
| Five-question photo study set | 13.172 | $0.021083 |
| Coaching | 7.531 | $0.009268 |
| Material chat | 2.787 | $0.002872 |
| Legacy five-question HTML | 8.736 | $0.009020 |
| Grammar | 1.409 | $0.000408 |

These are one-sample estimates from reported usage, not invoices or production latency guarantees. The initial source/HTML outputs required the prompt fixes above. Evidence: `artifacts/release3-terra-evaluation/metrics.json` and `cost-estimate.json`.

With the selected settings, the medium text20 sample cost approximately **$0.072774** and medium photo5 **$0.021987**. Coaching, chat and grammar retained their configurations; the revised legacy sample cost **$0.009110**. Together those six selected samples cost an estimated **$0.116419**. This excludes the high-effort request with unknown outcome/usage. Evidence: `artifacts/release3-terra-evaluation/selected-cost-estimate.json`.

## Official guidance

- [GPT-5.6 Terra model](https://developers.openai.com/api/docs/models/gpt-5.6-terra): exact model ID, modalities, Responses and structured output support, reasoning levels.
- [GPT-5.6 migration guide](https://developers.openai.com/api/docs/guides/upgrading-to-gpt-5p6-sol): preserve workload roles, output contracts, effective reasoning, and representative evaluation.
- [Using GPT-5.6](https://developers.openai.com/api/docs/guides/latest-model?model=gpt-5.6): default reasoning, image-detail and conversation-state behavior.
- [API pricing](https://developers.openai.com/api/docs/pricing): Standard token rates; these are API prices, not ChatGPT credit rates.
