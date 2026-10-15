# AP content expansion — October 15, 2026

## Scope

Nine original packs add **108 flashcards, 108 multiple-choice questions, nine short guides, and nine written exercises with model self-checks**. Each pack has 12 cards and a 12-question quiz. The nineteen earlier public packs are preserved.

| Course | New focus |
| --- | --- |
| AP Biology | Water and macromolecules; meiosis and genetic variation; speciation and phylogeny |
| AP Calculus AB | Derivative definitions and rules; theorem hypotheses and justified conclusions; related rates and optimization |
| AP U.S. History | World wars and America's global role; Cold War containment; civil rights and social change |

These are focused supplemental resources, not complete units, official College Board questions, predicted AP scores, or official scoring rubrics. The written prompts and model reasoning use the existing notes format. Material is independently authored, and invented practice data or scenarios are identified.

## Publication

The read-only preflight found catalog version 19 with 19 packs, 219 cards, and 219 questions in `studyai-a9aaf`. All earlier content matches the local source, and each of the nine proposed IDs is absent. The planned catalog fits the existing 100-pack limit.

**All nine packs are published as edition 1.** Catalog version **28** contains **28 packs, 327 flashcards, and 327 multiple-choice questions**. Fresh preflight again confirmed the nine IDs were absent before the existing Admin CLI published each with expected version 0. Anonymous catalog/detail reads returned every reviewed source exactly; each summary matched its detail. All nineteen earlier pack bodies, editions, and catalog summaries are unchanged. Live verification completed at `2026-10-15T05:41:55.645Z`.

Source checkpoint: `63069c5037e9d1a073dc087c44bab31e65c323a0`. Only the nine new public pack documents and shared public catalog manifest were written. This content addition used the shipped reader without changing the native binary, backend implementation, rules, account data, or private libraries. These IDs are now edition 1; future corrections must publish against the actual stored edition rather than expected version 0.

Apple's public U.S. lookup on October 15 lists AIcademy version 3.1, released September 26, 2026. The existing reader supports compatible database additions without another binary or App Review submission. The live lookup is recorded in `artifacts/public-library-expansion-2026-10-15/app-store-lookup.json`.

## Review and compatibility

The author of each course checks cards, all quiz options, keys, explanations, guides, worked reasoning, and model responses. Another agent independently reviews that course's final material. These are agent content reviews rather than human teacher certification. Scope, authoritative references, and author checks appear in the [Biology](biology-october-15-2026.md), [Calculus](calculus-october-15-2026.md), and [History](history-october-15-2026.md) records.

The existing publisher validator checks the actual content schema. Additional checks enforce unique UUIDs, no exact repeated card or quiz prompts across the collection, irregular balanced answer positions, and complete chat-context bounds. The native chat format includes all notes, cards, options, correct answers, and explanations. These structural checks do not substitute for academic review. All 28 local packs pass with 654 unique item UUIDs and no exact repeated card or quiz prompts. The nine new full chat bodies range from 7,428 to 11,435 characters, below the 12,000-character app cap and 48,000-byte limit. Each quiz has three keys in each A–D position in an irregular order. The existing CLI also previewed all nine normalized payloads and produced nine dry-run plans with zero writes.

Review corrections clarified a protein-denaturation question to exclude amino-acid chemical modification and a global minimum sign-test card to require interval continuity. Other improvements tightened water/packing distractors, varied a quiz tree from its guide example, and specified the cone orientation. The Biology reviewer independently checked 18 numerical comparisons; the Calculus reviewer checked 59 arithmetic, identity, and domain cases; the History reviewer checked all answer alternatives, chronology, historical policy scope, causation, and evidence limits. All passed, with no required correction remaining for the final source hashes in the author records. The hash-bound [final academic review](../../../artifacts/public-library-expansion-2026-10-15/academic-review.json) identifies the independent reports and final sources.

The reader keeps up to twenty recently opened public packs for offline access. Expanding the online collection does not increase that existing cache limit. AI chat continues to use the existing account, consent, and internet requirements.

## Evidence

- [Read-only baseline](../../../artifacts/public-library-expansion-2026-10-15/before.json)
- [Local validation](../../../artifacts/public-library-expansion-2026-10-15/local-validation.json)
- [Exact CLI previews and dry-run plans](../../../artifacts/public-library-expansion-2026-10-15/cli-previews.json)
- [Biology independent review](../../../artifacts/public-library-expansion-2026-10-15/biology-cross-review.md)
- [Calculus independent review](../../../artifacts/public-library-expansion-2026-10-15/calculus-cross-review.md)
- [History independent review](../../../artifacts/public-library-expansion-2026-10-15/history-cross-review.md)

- [Final hash-bound academic review](../../../artifacts/public-library-expansion-2026-10-15/academic-review.json)
- [Publication acknowledgments](../../../artifacts/public-library-expansion-2026-10-15/publication.json)
- [Live reads and preservation checks](../../../artifacts/public-library-expansion-2026-10-15/verification.json)

Receipts are ignored local artifacts; pack sources and editorial records are version-controlled. Future corrections must retain item IDs and use the actual stored edition through the existing publisher.

The completed source and publication documentation are tagged `public-library-expansion-2026-10-15` at commit `69b382250c75b350ed68e7ffd9c8e3a0d5a76bef` and preserved in a verified local Git bundle. The [recovery record](../../../RECOVERY.md) gives its path, hash, and successful mirror-restore and fsck checks. The bundle is local to this Mac and excludes ignored artifacts.
