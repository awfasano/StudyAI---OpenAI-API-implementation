# AP Biology editorial review — September 26, 2026

Three independently authored, focused practice packs. Each contains 12 flashcards, 12 four-option questions, plain-text notes, a worked reasoning example, one mini free-response prompt, and a model/self-check response. The data, scenarios, wording, and answer explanations are original. These are not official exam items, complete units, official rubrics, or a prediction of an AP score.

## Source and scope checks

Sources inspected September 26, 2026:

- [College Board course changes overview](https://apcentral.collegeboard.org/courses/how-ap-develops-courses-and-exams/course-changes-overview): identifies the Fall 2025 Biology framework for the 2026–27 school year.
- [Current AP Biology course framework](https://apcentral.collegeboard.org/media/pdf/ap-biology-course-and-exam-description.pdf): topic numbering checked in the unit tables and relevant topic pages. Used for scope mapping, not as an item bank.
- [Clarifications and corrections](https://apcentral.collegeboard.org/media/pdf/ap-biology-ced-clarifications-and-corrections.pdf): June 2026 updates concern resource locations and progress-check wording; no conflicting topic change identified for these packs.

Mappings below use current topic numbers. Topic descriptions are abbreviated editorial labels. Q and C are the one-based question/card positions in each JSON, not UUID values.

| Pack | Framework mapping | Items |
| --- | --- | --- |
| Membrane transport | 2.2: exchange geometry | Q9, C11 |
| | 2.3–2.4: bilayer and permeability | Q1–2, C1–2 |
| | 2.5–2.6: passive/protein-mediated transport | Q3, Q10, C3–4, C9 |
| | 2.7: water balance | Q5–8, C5–8, C10; worked example and FRQ |
| | 2.8: energy-dependent transport | Q4, Q12, C3–4 |
| | Experimental controls and quantitative reasoning | Q7–9, Q11, C10–12; notes and FRQ |
| Enzymes and cellular energetics | 3.1–3.2: catalysis and conditions | Q1–6, C1–5; FRQ |
| | 3.3: coupled energy transfer | C6–7, Q8 |
| | 3.4: photosynthetic processes | Q9–11, C10–12; worked example |
| | 3.5: respiration and fermentation | Q7–8, Q12, C7–9, C12 |
| Inheritance and expression | 5.1–5.2: meiotic segregation and recombination | Q6, C1–2, C6 |
| | 5.3: allele probabilities | Q1–2, C2–4; worked example |
| | 5.4: linked and non-simple dominance patterns | Q3–5, C5–7 |
| | 6.3: RNA synthesis/processing | Q7, Q11, C8–10 |
| | 6.4 and 6.7: codons and sequence changes | Q8, Q12, C9, C12 |
| | 6.5–6.6: expression and differentiation | Q9–10, C11; FRQ |

The library's four-option format is focused study practice, not an exact reproduction of the exam. There are no images or graphs required to interpret these items. Data are presented in short, accessible text.

## Membrane transport: independent answer and claim review

File: `ap-biology-membrane-transport.json`

| Q | Key | Reworked reasoning / uniqueness check |
| --- | --- | --- |
| 1 | C | Heads contact water; tails form the nonpolar interior. The other configurations contradict that arrangement. |
| 2 | A | O2 is small and nonpolar; both ions and a large protein cross a protein-free bilayer poorly. |
| 3 | D | Carrier-mediated, downhill glucose transport without energy input meets facilitated diffusion. |
| 4 | B | An uncharged solute moving into the higher-concentration compartment is uphill; ATP drives it. Charge ambiguity is explicitly removed. |
| 5 | B | Equal initial pressure plus impermeant 0.60 M exterior versus 0.20 M interior makes exterior water potential lower; water leaves. |
| 6 | D | Cell water potential = -0.70 + 0.50 = -0.20 MPa. Since -0.20 is greater than -0.40, initial net flow is outward. |
| 7 | A | 100*(11.5 - 10.0)/10.0 = +15%. The final-mass denominator gives the distractor near 13%. |
| 8 | C | 0.10 + (6/(6+4))*(0.30 - 0.10) = 0.22 M. This is fresh transfer data, not the worked-note numbers. |
| 9 | D | Ratios are 6/1 = 6 and 6/2 = 3 per micrometer; smaller/larger ratio = 2. |
| 10 | C | With the same driving difference, lower permeability gives slower initial water movement, not reversed direction. |
| 11 | B | Matched covariates and independent replicates isolate concentration and expose variation; other designs confound variables or omit baseline adjustment. |
| 12 | A | Removing the sodium electrochemical driving gradient reduces the energy available for uphill nutrient cotransport. |

Application/data items: Q3–12 (10). Key counts: A3, B3, C3, D3.

Flashcards reviewed individually: C1 orientation; C2 charge versus bilayer; C3 passive/active distinction; C4 concentration plus voltage; C5 total water potential and direction; C6 impermeant-solute hypertonicity; C7 dynamic equilibrium; C8 wall-mediated pressure; C9 permeability versus driving force; C10 0.8/8.0 = 10%; C11 doubling length halves 6/s; C12 controls and independent replication. No unsupported statistical-significance claim is made.

Notes check: 10.6 and 9.4 relative to initial 10.0 give +6% and -6%; the explicitly linear midpoint estimate is 0.30 M. With the explicitly stated no-reversal assumption, FRQ endpoint signs correctly identify outward/inward initial net water flow. Endpoint changes alone would not establish the initial direction if the flow had reversed. Exact intracellular concentration is deliberately not inferred when pressure is unknown. Notes do not treat aquaporins as ATP-powered pumps.

## Enzymes and cellular energetics: independent answer and claim review

File: `ap-biology-enzymes-cellular-energetics.json`

| Q | Key | Reworked reasoning / uniqueness check |
| --- | --- | --- |
| 1 | C | Catalysts change the barrier and kinetics, not overall reaction free energy or equilibrium. |
| 2 | A | Product/time = 24/3 = 8 micromoles per minute. |
| 3 | D | Nonzero rate plateau with increasing substrate and fixed enzyme is consistent with active-site saturation, not a stopped reaction. |
| 4 | B | With plentiful substrate and stated proportionality, doubling functional enzyme doubles initial rate. |
| 5 | B | Increased substrate can outcompete a reversible active-site inhibitor; the mechanism is specified. |
| 6 | D | Altered ionization or conformation is plausible; rate data alone do not prove irreversible denaturation or a universal pH optimum. |
| 7 | A | Terminal acceptance of electrons is oxygen's specified respiratory-chain role. |
| 8 | C | A proton leak bypasses ATP synthase, dissipating its driving gradient and reducing ATP made by that route. No claim that every ATP source stops. |
| 9 | D | Water supplies oxygen atoms released as O2 during the light reactions. |
| 10 | C | Removing light-reaction input deprives the Calvin cycle of ATP and NADPH as supplies run down. |
| 11 | B | Net = gross - respiration; gross = 8 + 3 = 11 units/min, with the light respiration assumption explicit. |
| 12 | A | Regenerated NAD+ supports continuing glycolysis and its substrate-level ATP production. |

Application/data items: Q2–6 and Q8–11 (9). Key counts: A3, B3, C3, D3.

Flashcards reviewed individually: C1 activation barrier versus equilibrium; C2 molecular recognition; C3 pH effects without proof of irreversibility; C4 saturation; C5 competition; C6 ATP coupling without creating energy; C7 correct mitochondrial proton-flow direction; C8 oxygen reduced to water; C9 NAD+ regeneration; C10 oxygen source; C11 ATP/NADPH use; C12 5 + 2 = 7 with respiration assumption.

Notes check: gross oxygen example is 7 + 2 = 9, distinct from Q11. FRQ rates are 24/3 = 8 and 9/3 = 3 micromoles/min. The molecular explanation is a hypothesis, not a proven structural result. Controls and replicate recommendation are appropriate. Plant respiration in light is explicitly acknowledged.

## Inheritance and expression: independent answer and claim review

File: `ap-biology-inheritance-gene-expression.json`

| Q | Key | Reworked reasoning / uniqueness check |
| --- | --- | --- |
| 1 | C | Each Aa parent contributes a with probability 1/2; product = 1/4. |
| 2 | A | Independent AB gamete frequency is 1/4; tester always contributes ab. Only AB yields AaBb. |
| 3 | D | Recombinants are 12 + 8 = 20; total is 90 + 90 + 12 + 8 = 200; frequency 10%. Parental phase is supplied. |
| 4 | B | RR:Rr:rr = 1:2:1 and all three phenotypes differ; equal viability is stated. |
| 5 | B | Among sons, half inherit the maternal X^a; 1/4 would instead require all-offspring denominator and equal sex probability. |
| 6 | D | Homolog segregation is division I; sister segregation is division II. Other events occur at different stages. |
| 7 | A | Template 3'-TAC GGA-5' yields 5'-AUG CCU-3'; bases and direction independently transcribed. |
| 8 | C | Both specified codons mean glutamate, so this position is unchanged. No indel means no reading-frame shift. |
| 9 | D | Reduced new RNA and equal decay support lower transcription. Activator binding is a hypothesis, not a demonstrated mechanism. |
| 10 | C | Differential expression explains cell specialization without requiring different genomes or codon meanings. |
| 11 | B | Joining alternative exon sets after transcription is alternative splicing; DNA replication/segregation do not perform it. |
| 12 | A | One inserted base inside the translated reading frame changes subsequent triplet grouping; exact protein effect is conditional on sequence. |

Application/data items: Q1–5 and Q7–12 (11). Key counts: A3, B3, C3, D3.

Flashcards reviewed individually: C1 division distinction; C2 unbiased segregation; C3 independence assumption; C4 dominance versus frequency/fitness; C5 incomplete dominance; C6 recombination denominator and parental classes; C7 conditional X-linked denominator, explicitly limited to affected sons when using all offspring as denominator; C8 explicit base-pair transcription; C9 transcription versus translation; C10 potential splice isoforms; C11 regulated expression; C12 substitution versus insertion. These use a standard XY model only where explicitly specified, without implying that all organisms have that system.

Notes check: expected double-heterozygote fraction 1/4 times 80 gives 20, but finite families need not match expectation. The FRQ gives 25/100 = 1/4 of original RNA; decrease is 75%. Identical coding sequence and equal RNA decay do not establish a particular regulator-binding mechanism; follow-up assays test it.

## Structural verification and limits

- UUIDv5 namespace `c57929c6-f7c1-5fb2-a9c0-a7123ac7b3d2`, name `<pack-id>/<card|question>/<1-based index>`. All 72 Biology item IDs are stable and unique. A snapshot duplicate check across all 10 then-present JSON files found 222 unique IDs and no collisions; repeat the check if another author changes the set.
- Direct normalized-payload equality checks confirmed no unsupported fields are discarded. All three answer-index histograms equal `[3, 3, 3, 3]`, and `git diff --check` passed.
- Three original files passed the existing Node 22 `scripts/public-library.js validate` CLI with 12 cards and 12 questions each, `dryRun: true`, `writes: 0`. No Firebase initialization, publication, AI API use, or native build was performed by this author.
- Chat context was serialized exactly as `PublicStudyLibrary.swift`: notes, numbered cards, numbered questions, A–D options, answer key, explanation, and blank-line separators. At this review: membrane 11,771 characters / 11,773 UTF-8 bytes; energetics 11,103 / 11,105; inheritance 10,937 / 10,941. All fit the 12,000-character / 48,000-byte material limit with the agreed 11,800-character editorial ceiling.
- Application counts describe editorial item types, not validated exam difficulty. Review included every question, explanation, card, worked example, FRQ model, and numerical value. Independent cross-review is coordinated by the parent task; this document records author checks only.
- Coverage gaps are intentional: these are targeted sets, not complete Unit 2, 3, 5, or 6 coverage. No evolution/ecology, full pathway memorization, pedigrees, chi-square tests, biotechnology, or official timed exam simulation is claimed. The mini FRQs are plain-text notes/self-checks rather than new interactive question types.
