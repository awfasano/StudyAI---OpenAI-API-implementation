# AP content expansion — October 10, 2026

## Scope

Nine original packs add **108 flashcards, 108 multiple-choice questions, nine short study guides, and nine written practice exercises with model self-checks**. Each pack contains 12 cards and a 12-question quiz. The ten earlier public packs are preserved.

| Course | Added topics |
| --- | --- |
| AP Biology | Cell signaling and the cell cycle; natural selection and population genetics; ecosystem energy and population models |
| AP Calculus AB | Chain, implicit, and inverse derivatives; differential equations and exponential models; integration, area, and volume |
| AP U.S. History | Colonial regions and exchange; expansion, democracy, and reform from 1800–1848; the Great Depression and New Deal |

These are focused, independently authored practice resources. They are not official College Board questions, complete courses, predicted AP scores, or official scoring rubrics. The written exercises are prompts in the notes, with model reasoning for self-checking, rather than a new interactive test type.

## Publication

The live preflight found catalog version 10, ten packs, 111 cards, and 111 questions in `studyai-a9aaf`. Every existing pack matched its local source, and all nine proposed document IDs were absent. The planned additions fit the deployed manifest and content limits.

**All nine packs are published as edition 1.** Catalog version **19** contains **19 packs, 219 flashcards, and 219 multiple-choice questions**. Each new pack was published through the existing Admin CLI with expected version 0 after a fresh read reconfirmed the IDs were absent. Anonymous catalog/detail reads matched every reviewed source exactly, and each summary matched its detail. All ten previous pack bodies, editions, and catalog summaries are unchanged.

Source checkpoint: `d8be5fa4011779c54ca0d96d3f1907600368017b`. Only the nine new public pack documents and the shared public catalog manifest were written. The native binary, function implementation, rules, account data, and private libraries did not change. Do not republish these IDs with expected version 0; each is now at edition 1. Independent review is bound to the exact source hashes in the [final academic review](../../../artifacts/public-library-expansion-2026-10-10/academic-review.json).

Apple's public U.S. App Store lookup on October 10 lists AIcademy version 3.1, released September 26, 2026 at 18:56:31 UTC. That version includes the public-library reader. Compatible content additions require no new binary or App Review submission. The lookup is recorded in `artifacts/public-library-expansion-2026-10-10/app-store-lookup.json`; it does not represent a release action performed during this content task.

## Review and compatibility

Each author checks every card, quiz option, answer key, explanation, worked example, and model response. Another agent independently reviews each course's packs. Course mappings, references, and author checks are recorded in the [Biology](biology-october-2026.md), [Calculus](calculus-october-2026.md), and [History](history-october-2026.md) editorial records. These are agent reviews, not human teacher certification.

The local validator uses the existing publisher schema, rejects unsupported fields and normalization changes, checks unique item UUIDs and exact prompt duplicates across the whole collection, and checks three correct answers in each A–D position per new quiz. It reconstructs the native `PublicStudyPack.chatContext` format to check that every guide, card, option, key, and explanation fits within the existing AI material context limit. Academic correctness was reviewed separately from those structural checks. All nineteen local packs pass, with 438 unique item UUIDs and no exact repeated card or quiz prompts. Each new full chat body is at most 11,692 characters, beneath the existing 12,000-character limit.

Review improvements included irregular balanced answer positions, a clearer statement that plants with a heritable seed-size trait leave offspring, and more plausible same-topic distractors. Biology review independently recomputed 26 numerical claims and 15 logistic identity checks; Calculus review independently checked 73 calculations; History review checked chronology, policy coverage, causation, and one-best-answer validity. No required correction remains for the final hashes.

## Evidence

- [Read-only live baseline](../../../artifacts/public-library-expansion-2026-10-10/before.json)
- [Local compatibility validation](../../../artifacts/public-library-expansion-2026-10-10/local-validation.json)
- [Exact CLI previews and dry-run plans](../../../artifacts/public-library-expansion-2026-10-10/cli-previews.json)
- [Biology independent review](../../../artifacts/public-library-expansion-2026-10-10/biology-cross-review.md)
- [Calculus independent review](../../../artifacts/public-library-expansion-2026-10-10/calculus-cross-review.md)
- [History independent review](../../../artifacts/public-library-expansion-2026-10-10/history-cross-review.md)

- [Final hash-bound academic review](../../../artifacts/public-library-expansion-2026-10-10/academic-review.json)
- [Publication acknowledgments](../../../artifacts/public-library-expansion-2026-10-10/publication.json)
- [Live read-back and preservation checks](../../../artifacts/public-library-expansion-2026-10-10/verification.json)

Receipts are local ignored artifacts; original pack JSONs and editorial records are version-controlled. Future corrections must preserve item IDs and publish against the actual current pack edition through the existing publisher.

The completed source and publication documentation are tagged `public-library-expansion-2026-10-10` at commit `96aaab1487de7d82f10236a6cbd937c99b23eb8a` and preserved in a verified local Git bundle. The [recovery record](../../../RECOVERY.md) gives its path, hash, and restore checks.
