# AP content expansion — September 26, 2026

## Deliverable

Nine new original packs add **108 multiple-choice questions, 108 flashcards, nine note-based study guides, and nine short written-response exercises with model reasoning/self-checks**. Each course receives three packs with 36 cards and 36 questions. The original three-card, three-question polynomial derivative starter is preserved.

The [pack index](../README.md) links every source JSON. The content uses the deployed public-library schema and the reader in AIcademy 3.1 (7). It requires no native code, new AI call type, product change, or backend function deployment. The 3.1 (7) update was submitted on September 26, 2026 and is **Waiting for Review**; approval and manual release remain pending. See the [release record](../../../RELEASE_3_1_STATUS.md).

Publication status: **all nine new packs are published as edition 1 in `studyai-a9aaf`**. Catalog version **10** contains ten packs: **111 cards and 111 questions** including the preserved starter. Each publication was acknowledged by the existing Admin CLI with expected version 0 after a fresh read confirmed the new IDs were absent. Anonymous catalog/detail reads returned the exact normalized content of all nine new packs, and every summary matched its detail. The original starter's content, version, and catalog summary were unchanged.

Only the nine new `publicStudyPacks` documents and the shared `publicStudyCatalog/live` manifest were written. There was no function deployment, rules change, private-library write, user-account change, AI generation request, or new app binary. The content source checkpoint is commit `b74eefb1`; the separate publication and read-verification receipts below record the applied result. Do not repeat publication with expected version 0: these IDs now exist at edition 1.

## Review and corrections

Each course author checked every question, option, explanation, card, worked example, and written-response model. A different course author then performed an independent content review. Sources and course mappings are recorded in the [Biology](biology-september-2026.md), [Calculus](calculus-september-2026.md), and [U.S. History](history-september-2026.md) editorial records. These are agent author/reviewer checks, not claims of human teacher certification or official AP exam difficulty.

The review corrected:

- A concavity question that admitted a correct subinterval as a second answer; it now explicitly asks for the largest open interval.
- Missing continuity language in the first derivative sign-change test.
- A tank exercise that needed to distinguish net gain/loss from gross inflow/outflow.
- An osmosis written response that inferred initial flow from an endpoint change; its no-reversal assumption is now explicit.
- An X-linked probability card whose all-offspring denominator needed to specify an affected son.
- A table flashcard that now includes its units and works without a prior card.
- Weak historical distractors and quiz examples that repeated the exact worked-note numbers.

The mathematical review includes 53 independent exact/numerical checks. Biology's second review includes 19 exact arithmetic checks and an independent DNA-to-RNA complement check. Historical source checks use College Board's course framework, National Archives documents, and Library of Congress materials; invented practice scenarios are labeled.

## Compatibility checks

The existing publisher validator accepts all ten local packs, including the preserved starter. The new files contain four distinct choices per MCQ, a valid correct-answer index, three correct answers in each A–D position per pack, no exact duplicate quiz prompts, and globally unique stable item UUIDs. Together the ten packs contain **111 cards and 111 questions**.

All nine new packs fit fully into `PublicStudyPack.chatContext`, including the notes, every card, every question, A–D options, answer keys, and explanations. The largest reviewed context is below 11,800 characters, within the existing 12,000-character/48,000-byte AI-material limit. The JSON files also fit the publisher's individual-field, content, and response bounds.

The check uses the actual existing public-library validator and the native context formatting. It is content validation, not a new simulator or device test. No Xcode job or native source change was needed.

## Evidence

- [Local content validation](../../../artifacts/public-library-expansion-2026-09-26/local-validation.json)
- [Biology independent review](../../../artifacts/public-library-expansion-2026-09-26/biology-cross-review.md)
- [Calculus independent review](../../../artifacts/public-library-expansion-2026-09-26/calculus-cross-review.md)
- [History independent review](../../../artifacts/public-library-expansion-2026-09-26/history-cross-review.md)
- [Final review and exact file hashes](../../../artifacts/public-library-expansion-2026-09-26/academic-review.json)
- [Publication acknowledgements](../../../artifacts/public-library-expansion-2026-09-26/publication.json)
- [Live catalog/detail verification and counts](../../../artifacts/public-library-expansion-2026-09-26/verification.json)

Receipts are local ignored artifacts. The original JSONs and editorial records are version-controlled. Correcting a published answer requires the expected current pack edition through the publisher; it must not silently replace the content associated with earlier saved practice.

The completed source and publication documentation are preserved at commit `38a3b83b`, tag `public-library-expansion-2026-09-26`, and in a local Git bundle that passed mirror restoration and `git fsck --full`. See the [recovery record](../../../RECOVERY.md) for its exact path, hash, and verification receipt.
