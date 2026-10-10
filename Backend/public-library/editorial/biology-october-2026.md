# AP Biology author review — October 10, 2026

Three new, independently authored focused practice packs add 36 flashcards, 36 four-option questions, three guides, three worked examples, and three short written-response prompts with self-checks. All scenarios, numerical data, questions, and explanations are original. The notes clearly identify invented datasets. These are neither official AP questions nor complete units, official rubrics, or score predictions. The short writing exercises use the existing plain-text notes format.

## Current framework and factual references

Sources checked October 10, 2026. The current [College Board AP Biology CED](https://apcentral.collegeboard.org/media/pdf/ap-biology-course-and-exam-description.pdf) is effective Fall 2025. [CED clarifications and corrections](https://apcentral.collegeboard.org/media/pdf/ap-biology-ced-clarifications-and-corrections.pdf) were also inspected. Unit/topic mappings below concern selected concepts, not full coverage. The framework was used for scope, not as an item bank.

| Pack | Selected topics | Coverage |
| --- | --- | --- |
| Message received | 4.1–4.3 | Receptor specificity, reception, relays, amplification, perturbation reasoning: Q1–4, Q6, Q11–12; C1–5 |
| | 4.4 | Feedback: Q5, C6 |
| | 4.5–4.6 | Replication, mitosis, checkpoints, cycle measurements: Q7–11; C7–12 |
| Evolution detectives | 7.1–7.2 | Inheritance and reproductive contribution: Q1–2, Q9, Q11; C1–4 |
| | 7.4–7.5 | Drift, migration, allele counts, equilibrium: Q3–10, Q12; C5–12 |
| | 7.11 | Environmental dependence of fitness: notes and beetle writing exercise; not full diversity coverage |
| Ecosystem math | 8.2 | Energy, productivity, trophic transfer: Q1–4; C1–5 |
| | 8.3–8.4 | Population accounting and growth: Q5–10; C6–11 |
| | 8.5 | Conditional food-web effects: Q11; C12; writing exercise |

Q and C are one-based positions in each file. Experimental design and quantitative reasoning occur throughout; Q12 in each pack emphasizes a useful comparison or follow-up.

Authoritative publisher-hosted scientific references used for factual checks:

- [OpenStax Biology 2e: signaling molecules and receptors](https://openstax.org/books/biology-2e/pages/9-1-signaling-molecules-and-cellular-receptors): receptor-dependent targeting and local versus endocrine communication.
- [Signal propagation](https://openstax.org/books/biology-2e/pages/9-2-propagation-of-the-signal): downstream relays, amplification, and target-dependent phosphorylation effects.
- [The cell cycle](https://openstax.org/books/biology-2e/pages/10-2-the-cell-cycle): phase order, replication, and sister-chromatid distribution.
- [Cell-cycle control](https://openstax.org/books/biology-2e/pages/10-3-control-of-the-cell-cycle): checkpoints and cyclin/CDK regulation.
- [Population evolution](https://openstax.org/books/biology-2e/pages/19-1-population-evolution): allele accounting and Hardy-Weinberg model.
- [Population genetics](https://openstax.org/books/biology-2e/pages/19-2-population-genetics): drift, bottlenecks, founder effects, migration, and mating patterns.
- [Adaptive evolution](https://openstax.org/books/biology-2e/pages/19-3-adaptive-evolution): relative fitness and stabilizing selection.
- [Environmental limits to population growth](https://openstax.org/books/biology-2e/pages/45-3-environmental-limits-to-population-growth): exponential/logistic models and variable carrying capacity.
- [Population dynamics and regulation](https://openstax.org/books/biology-2e/pages/45-4-population-dynamics-and-regulation): density-dependent and density-independent effects.
- [Community ecology](https://openstax.org/books/biology-2e/pages/45-6-community-ecology): feeding interactions and conditional population responses.
- [Energy flow](https://openstax.org/books/biology-2e/pages/46-2-energy-flow-through-ecosystems): productivity and trophic-transfer calculations. The pack uses explicitly supplied efficiencies rather than a universal 10% rule.

No source wording, example organism dataset, diagram, or exam question is reproduced. The original pathway, beetle, tank, and arithmetic scenarios were written for these packs.

## Cell signaling and cell cycle: answer review

File: `ap-biology-cell-signaling-cell-cycle.json`

| Q | Key | Reasoning and uniqueness check |
| --- | --- | --- |
| 1 | C | Only A has the specified compatible receptor; the question limits detection to that route. Equal exposure does not mean equal response. |
| 2 | A | Binding is reception, the relay is transduction, and altered enzyme activity is a response. |
| 3 | D | Five relays times eight distinct targets gives 40; the non-overlap assumption prevents double-counting. |
| 4 | B | This enzyme is explicitly active only when phosphorylated. Removal in the absence of rephosphorylation makes it inactive; no general activation rule is assumed. |
| 5 | A | Product reducing its own production is an opposing loop, so negative feedback. |
| 6 | C | Forced K activity bypassing R supports downstream action. It cannot demonstrate a direct R–K interaction. |
| 7 | B | Six chromosomes each gain a sister, yielding 12 chromatids and six chromosomes before centromere separation. |
| 8 | D | Delayed mitotic entry protects against distribution of incompletely replicated DNA. No guarantee of repair is claimed. |
| 9 | C | The spindle checkpoint can delay sister separation while suitable attachments are missing. |
| 10 | B | 30/150 = 20%, 60/150 = 40%. Phase occupancy is not division rate. |
| 11 | D | An active kinase can sustain signaling if targets respond. A tumor is neither an immediate nor a guaranteed consequence. |
| 12 | A | Matched hormone treatment with vehicle control and independent cultures isolates the compound better than the confounded alternatives. |

All 12 cards reviewed: C1 target specificity; C2 signaling range; C3 sequence of events; C4 kinase/phosphatase effects; C5 amplification without energy creation; C6 feedback signs; C7 S phase; C8 eight chromosomes/sixteen chromatids; C9 mitotic anaphase; C10 cyclin/CDK control; C11 checkpoint benefit without certain repair; C12 phase fraction versus division rate. Each prompt is understandable without the preceding card.

Notes: R → K → E is an explicitly invented linear model, and the rescue result supports order without proving binding. The writing exercise rises from 18% to 42%, or 24 percentage points. A delay in exit is plausible but not established. Time tracking, completed-division measurement, vehicle control, independent cultures, and survival checks address the stated limitations. No statistical-significance claim is made from two means.

## Selection and population genetics: answer review

File: `ap-biology-natural-selection-populations.json`

| Q | Key | Reasoning and uniqueness check |
| --- | --- | --- |
| 1 | B | Heritable reproductive differences can shift allele frequencies across generations; no intentional or need-directed change is required. |
| 2 | D | Scaling one surviving offspring to the reference of four gives relative fitness 0.25. |
| 3 | A | Genotype-independent sampling after population collapse is drift in a bottleneck, not selection for the missing allele. |
| 4 | C | A small random colonizing sample can differ from its source: founder effect. |
| 5 | D | Pollen contributes through fertilization, so alleles move reproductively between populations. |
| 6 | B | (2×18+24)/(2×50) = 0.60. Direct counting does not assume equilibrium. |
| 7 | C | Equilibrium is specified: q² = 0.09, hence q = 0.30. |
| 8 | A | 2×0.80×0.20 = 0.32; each homozygote square and omission of the factor two differ. |
| 9 | B | Persistent genotype-associated reproductive success violates the no-selection assumption. |
| 10 | C | Nonrandom mating is one possible explanation; homozygote excess alone is not a unique diagnosis of cause. |
| 11 | A | Greater reproductive contribution from intermediate heritable sizes fits stabilizing selection. |
| 12 | D | Replication and genotype-specific reproduction add evidence for selection versus chance; one allele change cannot resolve cause. |

All 12 cards reviewed: C1 heritable variation/reproduction; C2 fitness as contribution; C3 population-level evolution; C4 no future-directed mutation; C5 chance versus selection; C6 bottleneck/founder distinction; C7 migration must contribute alleles; C8 diploid allele denominator; C9 equilibrium assumptions; C10 q = 0.40 and p = 0.60; C11 2pq = 0.48; C12 genotype changes without necessary allele changes from mating alone. The restriction to a locus and to effects of mating alone avoids claiming that real inbred populations experience no drift or selection.

Notes: 20 AA + 40 Aa + 20 aa gives 80 A copies among 160, p = q = 0.50. For equilibrium aa frequency 0.09, q = 0.30 and heterozygote frequency = 0.42. Recessive phenotype inference is explicitly conditioned on reliable genotype identification and equilibrium. Beetle offspring means give a ratio of 6/2 = 3 in the predator treatment; both types have five without predators. The self-check calls for attack observations, random assignment, enclosures as independent replicates, and descendant allele measurements. It does not claim that the means prove camouflage, significance, or long-term fixation.

## Ecology: answer review

File: `ap-biology-ecology-energy-populations.json`

| Q | Key | Reasoning and uniqueness check |
| --- | --- | --- |
| 1 | A | NPP = 1,800−700 = 1,100; units match area and time. |
| 2 | C | 100×1,800/12,000 = 15%; no fixed 10% assumption. |
| 3 | B | 20,000×0.10×0.20 = 400 after two specified transfers. |
| 4 | D | Nutrient cycling does not restore energy dispersed as heat. |
| 5 | C | 240+35+12−20−7 = 260; all four options are now distinct plausible population counts. |
| 6 | A | 0.15×200 = 30 individuals/day, an instantaneous rate rather than next population size. |
| 7 | D | 0.50×200×(1−200/1,000) = 80 individuals/year. |
| 8 | B | Positive fixed r and K make rN(1−N/K) maximal at N = K/2. Model assumptions are supplied. |
| 9 | A | Sixty births balance sixty deaths in the closed population; reproduction continues. |
| 10 | D | Higher density with fixed food is consistent with competition reducing per-capita survival. |
| 11 | B | Lower herbivory can permit algae to increase under the stated fixed conditions. No universal food-web claim. |
| 12 | C | Random assignment, matched conditions, and replicated nitrogen-only treatment isolate nitrogen better than multiple changed variables. |

All 12 cards reviewed: C1 energy versus matter; C2 NPP subtraction; C3 productivity ratio; C4 incomplete consumption/assimilation and respiration; C5 decomposition without energy recycling; C6 population accounting; C7 growth-rate units; C8 logistic factor; C9 context-dependent carrying capacity; C10 density effects; C11 net versus gross demographic events; C12 conditional trophic cascade.

Notes: the worked rate is 0.40×100×(1−100/500) = 32 individuals/year, not an exact discrete increment. The maximum logistic-rate statement was checked algebraically from derivative r(1−2N/K), with negative second derivative for positive r and K. The tank exercise distinguishes a reduced-grazing mechanism from nutrient addition, proposing nutrient-only controls and matched conditions. No uncertainty or mechanism is falsely inferred from means alone.

## Local verification and publication boundary

- Exactly 12 cards and 12 questions per pack; exactly four distinct options per question and three keys in each A–D position. Final key sequences are irregular: signaling `CADBACBDCBDA`, selection `BDACDBCABCAD`, ecology `ACBDCADBADBC`. Root review requested this option-order refinement; correct answer text, explanations, and stable IDs were preserved. Independent History review then refined selection Q11 to name the reproducing plants, and replaced unrelated distractors in signaling Q5, selection Q5, and ecology Q11. The same keys, correct-answer text, explanations, and UUIDs remain; the updated options were rechecked for one defensible answer.
- UUIDv5 namespace `c57929c6-f7c1-5fb2-a9c0-a7123ac7b3d2`, name `<pack-id>/<card|question>/<1-based index>`. These 72 IDs are stable and unique. A snapshot across all then-present library files found 366 item IDs and no collisions; the root task repeats this after other authors finish.
- All three passed the existing publisher CLI `validate` with Node 22.16.0. Each returned `dryRun: true`, `writes: 0`, and `validated-locally`; no Firebase initialization occurred.
- Twenty-four independent arithmetic comparisons passed, plus three 1,001-point logistic maximum checks. The latter supplement the analytic reasoning, not replace it.
- Exact native chat serialization includes notes, every card, every option, each answer letter, and every explanation, joined as `PublicStudyPack.chatContext` specifies. Character/UTF-8 byte counts are equal because these authored payloads use ASCII: signaling 10,776; selection 10,656; ecology 10,237. All are below the 11,800 editorial ceiling and 12,000 app cap.
- No application code, model configuration, tests, credentials, deployment, or production content was changed by this author. Publication and independent peer review are coordinated by the parent task.

Author-review source file SHA-256 values:

| File | SHA-256 |
| --- | --- |
| `ap-biology-cell-signaling-cell-cycle.json` | `5d09eb3b46e9ed9e299e0fe0950ffd98ad3e2e665188ff8f5351d1bb3830dafd` |
| `ap-biology-natural-selection-populations.json` | `e79d94be05b35b3da1baef2cf4b6a2327deb4ed610ffc8f97537f6edee1026bb` |
| `ap-biology-ecology-energy-populations.json` | `fc49aeddc8875f45fe7fafca7372346e96e2f5f6d53103a12115d6f8f4bbdc1b` |

Coverage intentionally omits full intracellular pathway catalogs, meiosis beyond comparisons, chi-square hypothesis tests, phylogenetic trees, speciation, complete biogeochemical cycles, and full biodiversity/disruption units. The material is concise supplemental practice, with no claims about measured learning gains or official exam difficulty.
