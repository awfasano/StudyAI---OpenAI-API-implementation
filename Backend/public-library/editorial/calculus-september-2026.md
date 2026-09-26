# Calculus editorial review — September 26, 2026

Three original, focused AP Calculus AB packs were authored for the public library. Each has 12 recall flashcards, 12 four-option questions with explanations, worked examples, a short written response with model reasoning, and common mistakes. All can be attempted without a calculator. They are supplemental practice, not complete units, released AP questions, official scoring rubrics, or a predicted AP score.

This report records local authoring and validation. It does not claim publication. The existing polynomial-derivatives sample was not edited.

## Scope and primary sources

The [current AP Calculus AB course page](https://apcentral.collegeboard.org/courses/ap-calculus-ab) confirms the current eight-unit structure and explains that the 2026–27 clarifications do not change course content. The [student course outline](https://apstudents.collegeboard.org/courses/ap-calculus-ab) was also checked for the selected concepts. Scope mappings are editorial judgments, not College Board approval of these items.

The [official topic outline](https://apcentral.collegeboard.org/media/pdf/ap-calculus-ab-bc-course-at-a-glance.pdf) supplied topic numbers. That linked outline carries older exam-weight information; no such weights or exam-timing claims are included in these packs. The [Fall 2026 clarifications](https://apcentral.collegeboard.org/media/pdf/ap-calculus-ab-bc-course-and-exam-description-clarifications.pdf) specifically clarify the Extreme Value Theorem. The derivative pack states its closed-interval continuity hypothesis and guarantees at least one minimum and maximum. No wording from released exam items was copied.

| Pack | Selected topic mapping |
| --- | --- |
| `ap-calculus-ab-limits-and-continuity` | Unit 1: interpreting limits and tables (1.2–1.4), algebra (1.5–1.7), squeezing (1.8), continuity/discontinuities (1.10–1.13), infinite limits and behavior at infinity (1.14–1.15), IVT (1.16). |
| `ap-calculus-ab-derivative-applications-motion` | Unit 4: rates/motion (4.1–4.2), related rates (4.4–4.5), approximation (4.6). Unit 5: MVT/EVT (5.1–5.2), monotonicity/extrema (5.3–5.5), concavity/second-derivative test (5.6–5.7), optimization (5.10–5.11). |
| `ap-calculus-ab-accumulation-definite-integrals` | Unit 6: change and sums (6.1–6.3), FTC/accumulation (6.4–6.5), integral properties/evaluation (6.6–6.7), antiderivatives/substitution (6.8–6.9). Unit 8: average value (8.1), motion/net change (8.2–8.3). |

The pack notes each link the current course page and state that the material is independently authored. No BC-only integration techniques are used.

## Independent answer review

Answers below were solved from the stems, before comparison with the stored answer index. A–D correspond to indices 0–3. Every pack has exactly three of each key. Distractors were checked for duplicate/equivalent valid answers, unit mismatches, accidental subinterval answers, and failure to state theorem hypotheses. The numerical table question explicitly asks for an estimate rather than a proof.

### Limits and continuity

| Question | Key | Independent reasoning/check |
| --- | --- | --- |
| 1 | A | Factor to `x + 4` away from 4; limiting value 8. |
| 2 | C | Unequal one-sided limits 2 and 5 preclude a two-sided limit regardless of the point value. |
| 3 | B | Quotient simplifies to `x + 1`; continuity requires value 2 at 1. |
| 4 | D | Conjugate gives `1/(sqrt(x+9)+3)`; limit 1/6. |
| 5 | C | Factor 5 from the standard radian limit `sin(5x)/(5x)`; result 5. |
| 6 | A | Equal polynomial degrees give leading-coefficient ratio 4/2 = 2. |
| 7 | D | Left of -1, `x+1` is negative and tends to zero; reciprocal tends to negative infinity. |
| 8 | B | Closed-interval continuity and -4 < 0 < 6 guarantee at least one interior zero. They do not imply uniqueness or increasing behavior. |
| 9 | A | Both bounds tend to zero; squeeze gives zero irrespective of `g(0)`. |
| 10 | D | Domain begins at 1; the right-hand limit and endpoint value are both zero. |
| 11 | B | The sampled nearby values suggest 4. No finite-table proof or claim based on `f(2)=9` is made. |
| 12 | C | Match `2a+1` with the right-hand value 3; `a=1`. |

Key string: `ACBDCADBADBC`.

Cards/notes checked separately: the quotient at 3 has limit 6; conjugate example has limit 1/4; equal-degree rational example has limit 3/2; squared reciprocal diverges positively on both sides; squeeze bounds are valid because the multiplier is nonnegative; square-root domain is exactly [-3,3] with one-sided endpoint continuity. Written response: limiting value and required `m` are 4; endpoint values on [1,3] are 3 and 5; the IVT hypotheses hold, and `c=2.5` solves the requested value 4.5. Jump and removable-discontinuity cards distinguish changing a point from changing nearby behavior.

### Derivative applications and motion

| Question | Key | Independent reasoning/check |
| --- | --- | --- |
| 1 | B | Differentiate position to `3t^2-6t+2`; at t=1 velocity is -1 m/s. Position there is 0 m. |
| 2 | D | Product `(t-1)(t-3)` is negative exactly between its roots, so negative motion is on (1,3). |
| 3 | A | Negative velocity gives direction; same-sign velocity/acceleration increases speed. Speed itself is nonnegative. |
| 4 | C | Derivative sign sequence is +, -, + across -2 and 1; local minimum at 1. Differentiability on the real line supplies continuity. |
| 5 | D | At -2, -1, 1, 2 the values are -2, 2, -2, 2; maximum 2 occurs at both -1 and 2. |
| 6 | B | `6x-12 < 0` exactly for x<2. The stem asks for the largest open interval, avoiding the subset distractor ambiguity. |
| 7 | C | `x^4` has minimum 0; `12x^2` is positive on both sides of 0, so no inflection. |
| 8 | A | Secant slope `(25-1)/4=6`; solving `2c=6` gives c=3 within (1,5). |
| 9 | B | At 16, square-root value is 4 and derivative is 1/8. Increment 0.8 produces approximate value 4.1. |
| 10 | A | Differentiate `A=pi*r^2` in time: coefficient `2*3*2=12`, so 12*pi cm²/s. |
| 11 | D | Area `10x-x^2` for 0<x<10 peaks at x=5 with area 25 m²; it tends to zero at both boundaries. |
| 12 | C | Stationary point with negative second derivative gives a local maximum, without a global or function-value conclusion. |

Key string: `BDACDBCABADC`.

Cards/notes checked separately: the worked position has velocity `3(t-1)(t-3)`, acceleration `6t-12`, and values (-3,0) at t=2; the speed statements on (1,2) and (2,3) follow from these signs. For `x^2-2x`, values at the endpoint/critical candidates 0,1,3 are 0,-1,3. The square-root note/card approximation is 3.1 at 9.6. The related-rate identity contains the radius rate. Critical points require membership in the domain. First-derivative-test notes/card explicitly require continuity at the candidate. MVT and EVT hypotheses are stated separately.

Written response: `s=t^3-3t^2`, `v=3t(t-2)`, `a=6(t-1)`; negative motion on (0,2), increasing speed on (0,1) and (2,3), decreasing speed on (1,2). Signs were checked at 0.5, 1.5, and 2.5. The answer uses open intervals to avoid claims at stops/sign boundaries.

### Accumulation and definite integrals

| Question | Key | Independent reasoning/check |
| --- | --- | --- |
| 1 | C | Antiderivative `x^3+x` has endpoint difference 10. |
| 2 | A | Unequal widths 1,2,1 give left sum `2+10+1=13` liters. |
| 3 | D | Trapezoids give `3.5+6+2.5=12` liters. |
| 4 | B | FTC differentiates the accumulation to `x^2-4x`; the lower bound is constant. |
| 5 | A | FTC plus chain rule gives `2x*sqrt(1+x^2)`; the integrand is continuous over all encountered integration intervals. |
| 6 | C | `A′=f` changes from positive to negative at 2, hence A has a local maximum. `A(2)` is positive, not zero. |
| 7 | B | Net change `[6t-t^2]` over [0,3] is 9 liters; initial 25 plus 9 gives 34. |
| 8 | D | Integral 1→4 is 7−2=5, so 4→1 is -5. |
| 9 | C | Integral of `x^2` over [0,3] is 9; dividing by length 3 gives average 3. |
| 10 | B | Split at t=2. Negative-velocity distance is 2 m; positive-velocity distance is 9/2 m; total 13/2 m. Signed displacement is 5/2 m. |
| 11 | D | Substitution `u=x^2+2` gives bounds 2,3 and value `(27-8)/3=19/3`. Expanding to `2x^5+8x^3+8x` independently gives the same integral. |
| 12 | A | Width 3/n and sample `3k/n` identify [0,3], with sampled function `1+x^2`. |

Key string: `CADBACBDCBDA`.

Cards/notes checked separately: the 20-liter tank gains a net 3 liters by t=3; at t=2 it holds 24 liters, its maximum. Positive-net-rate change is 4 liters and negative-net-rate change is -1 liter. The written question explicitly asks for net gain/loss because a net rate cannot identify separate simultaneous inflow/outflow. The three-value table gives left 10, right 16, trapezoidal 13. The note/card motion example has signed displacement 3/2 m and distance 5/2 m. The note/card substitution with `x^2+1` gives 7/3. Differentiating the polynomial antiderivatives and the upper-bound accumulation formula checks the reverse-calculus steps. Rate/time units multiply to accumulated units.

## Verification and compatibility

A separate temporary Python checker used exact `fractions.Fraction` polynomial arithmetic for derivatives, integrals, rates, signs, candidate values, and sum estimates. It completed **53 arithmetic/numerical sanity assertions**. The nonexact sanity checks were `sin(5e-6)/1e-6` within 1e-9 of 5 and the negative-side reciprocal sign near -1; these supplement, rather than replace, the algebraic limit proofs above. The conceptual answers were reviewed using theorem hypotheses and counterexamples rather than represented as numerical proofs.

Final local validation used the existing Node 22 CLI (one invocation per file):

```sh
/Users/awfasano/StudyAI/artifacts/node22/node_modules/node/bin/node Backend/functions/scripts/public-library.js validate Backend/public-library/ap-calculus-ab-limits-and-continuity.json
/Users/awfasano/StudyAI/artifacts/node22/node_modules/node/bin/node Backend/functions/scripts/public-library.js validate Backend/public-library/ap-calculus-ab-derivative-applications-motion.json
/Users/awfasano/StudyAI/artifacts/node22/node_modules/node/bin/node Backend/functions/scripts/public-library.js validate Backend/public-library/ap-calculus-ab-accumulation-definite-integrals.json
```

All three returned `validated-locally`, 12 cards, 12 questions, `dryRun: true`, and `writes: 0`. No Firebase connection or paid AI API was used by this authoring task.

| Pack | File bytes | Content JSON bytes | Notes characters | Full chat characters / bytes |
| --- | ---: | ---: | ---: | ---: |
| Limits | 14,430 | 12,156 | 3,320 | 10,349 / 10,389 |
| Derivative applications | 15,209 | 12,932 | 3,570 | 11,088 / 11,166 |
| Accumulation | 14,972 | 12,688 | 3,577 | 10,886 / 10,938 |

The chat totals use the actual `PublicStudyPack.chatContext` formatting, including numbered cards/questions, A–D options, the correct-answer letter, and explanations, joined with blank lines. Every pack stays below the 11,800-character editorial target and the app's 12,000-character/48,000-byte bounds, so no trailing question is lost to context truncation. The content/file sizes are far below the publishing limits. The validator also checked individual text-field bounds and four distinct options.

All 72 new item IDs are stable UUIDv5 identifiers derived from namespace `9b867034-7c36-53cd-a47d-36dc34a31eaa`, pack ID, item kind, and one-based item number. Global uniqueness passed against all 222 card/question IDs across the files present during the check (including other authors' new packs and the existing sample).

Final JSON SHA-256 values:

- Limits: `f1718dee4b1493af591d5de66e403faab98ac6231cd96be44a1d345723d1137e`
- Derivative applications: `f1b0ed4ab8fe0f11eab8ebd4387302a48680120e60e561f3218b29cc7246646f`
- Accumulation: `1af6d536476c3da01a91e507ed7cc992fb4f0af56dad200c9f067e149c8c55fa`

Root cross-review prompted the largest-interval wording, the explicit continuity assumption, fresh transfer numbers in selected quiz items, and precise net-rate language. A second independent reviewer also prompted explicit time/rate units and a standalone table prompt for accumulation card 7. Those corrections are included in the hashes above. No application implementation, project versions, existing pack, or shared publishing guide was changed.
