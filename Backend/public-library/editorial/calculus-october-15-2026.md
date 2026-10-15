# Calculus editorial record — October 15, 2026

Three original, focused AP Calculus AB packs add 36 flashcards, 36 four-option questions, three study guides, and three short written exercises with model self-checks. This authoring record does not claim publication. No existing pack, app source, deployment, credential, or release version was changed by this task.

## Scope and source checks

Checked the current [College Board AP Calculus AB course page](https://apcentral.collegeboard.org/courses/ap-calculus-ab), its linked [Course and Exam Description](https://apcentral.collegeboard.org/media/pdf/ap-calculus-ab-and-bc-course-and-exam-description.pdf), and the [Fall 2026 clarifications](https://apcentral.collegeboard.org/media/pdf/ap-calculus-ab-bc-course-and-exam-description-clarifications.pdf) on October 15, 2026. The course page identifies the 2026–27 clarifications as leaving course content unchanged. No exam timing, item-count prediction, score prediction, official endorsement, official rubric, or copied exam item appears in these packs.

| Pack | Editorial scope mapping |
| --- | --- |
| `ap-calculus-ab-derivative-definition-rules` | Unit 2: derivative definition and notation, finite derivative and continuity, basic differentiation rules, product, quotient, and trigonometric derivatives (especially 2.2–2.4 and 2.7–2.10). |
| `ap-calculus-ab-theorems-justification` | Unit 1: IVT (1.16). Unit 5: MVT, EVT, and derivative-based reasoning (5.1–5.3). Rolle’s theorem is explicitly the equal-endpoint case of MVT, not an additional separately named CED topic. |
| `ap-calculus-ab-related-rates-optimization` | Unit 4: related-rate models and interpretations (4.4–4.5). Unit 5: optimization models, feasible domains, and justified extrema (5.10–5.11). |

Mappings are editorial judgments. Everything uses real single-variable AB calculus. No BC-only methods appear. The guide statements, examples, cards, and questions were newly written rather than taken from College Board practice material. Calculus identities are derived directly, not accepted merely because a source lists a key.

## Distinction from prior packs

All seven existing Calculus packs and their 75 cards/questions were inspected. The new definition pack adds difference-quotient recognition and scaling, differentiability at joins, product/quotient table data, and trig rules that the tiny polynomial starter does not cover. The theorem pack requires checking hypotheses, treating endpoint differentiability correctly, distinguishing at-least-one from exactly-one, applying derivative bounds, and explaining failures with counterexamples. The applied pack develops ladder, sphere, cone, changing rectangle, perpendicular travel, shadow, spotlight, open-box, cylinder, nearest-point, and profit models; it does not repeat the old changing-circle or four-side-fence questions with new numbers. Core concepts necessarily recur, but these are different reasoning tasks rather than copies of old items. One familiar polynomial `x^3-3x` is used to investigate two Rolle points, a different task from the earlier closed-interval extremum example.

## Structural and native compatibility checks

Each pack contains 12 unique cards and 12 four-option questions. The answer patterns below have three keys in each position and are not cyclic. All 72 new UUIDs are deterministic UUIDv5 values keyed by new pack ID, item kind, and item ordinal; all IDs in the current local library are distinct. Options within each item are distinct, with one defensible answer after checking the full stem assumptions. Existing publisher `validate` accepted all three files locally with zero remote writes. One initial local draft failed the plain-text guard because adjoining `<`/`>` comparisons resembled an HTML tag across the notes; adding spaces around comparison operators fixed it before freezing the source.

The exact `PublicStudyLibrary.swift` chat-body assembly (notes + numbered cards + numbered questions + options + keys + explanations) was reproduced to check size. Every full body fits under the existing 12,000-character cap, with at least 2,000 characters of headroom. The timestamp here uses the user-facing date, October 15, 2026.

| Pack suffix | Chat-body characters | Key pattern (A–D) | Raw file SHA-256 |
| --- | ---: | --- | --- |
| `derivative-definition-rules` | 7,428 | CADBACBDCBDA | `416acf4345097ac1f187d7111b954471a2a564201366ce9ed13d2691656f1828` |
| `theorems-justification` | 9,998 | BDACDBCAACBD | `3b8e62c00d13feab3cc6341958d311a4d6c1e55b9cb10237ae631f1b1ef4c16e` |
| `related-rates-optimization` | 9,164 | DBACBDCACADB | `682562bbcabb39e3f1b36a3c3e2442692f1d53b69daaa79fde20183906233ab1` |

The machine-readable record is `artifacts/public-library-expansion-2026-10-15/calculus-author-checks.json`. Its 79 independent arithmetic, identity, sign, and domain checks were recomputed from the stems using Python’s standard library, exact fractions where applicable, and a tolerance of 1e-10 for trigonometric/root calculations. These are author checks, not a claim of independent peer review. The table below records the symbolic and logical review not established by numerical samples alone.

## Definition and rules: every key and alternative reviewed

| Q | Key | Derivation and rejected alternatives |
| --- | --- | --- |
| 1 | C | Expand the cubic before taking the limit: `12+6h+h^2→12`; 8 is a value, 6 is not the coefficient, and 0 would incorrectly substitute before dividing. |
| 2 | A | This is `sin′(pi/6)=cos(pi/6)=sqrt(3)/2` in radians; 1/2 is the function value, the negative sign is incorrect, and 1 is the slope at zero. |
| 3 | D | Actual input change is `2h`, so the limit is `2f′(3)=-8`; -4 drops scaling, -2 reverses scaling, and 8 reverses sign. |
| 4 | B | Value matching gives `a+b=1`; derivative matching gives `a=2`, hence `b=-1`. Only that pair satisfies both equations. |
| 5 | A | Left and right slopes are -1 and 1, respectively. The function is continuous, neither differentiable with slope zero nor infinitely sloped. |
| 6 | C | The quotient is `h^(-2/3)` and tends to positive infinity on both sides, so no finite derivative exists. Function limits agree at 0, and the value is defined. This is a vertical tangent, distinct from the corner in Q5. |
| 7 | B | Product rule gives `(-2)(-4)+3(5)=23`; -10 multiplies derivatives, 7 incorrectly combines signs, and -23 reverses the result. |
| 8 | D | Quotient rule gives `[6(2)-(-1)(-3)]/4=9/4`; 15/4 adds the numerator terms, -9/4 reverses their order, and -2 divides derivatives. |
| 9 | C | `p′=cos x-x sin x`, so `p′(pi/2)=-pi/2`; all other options omit a factor or reverse a sign. |
| 10 | B | `sec^2(pi/4)+1=2+1=3`; 1, 2, and 0 are distinct errors, not equivalent expressions. |
| 11 | D | On the stated positive domain, `q′=(1-ln x)/x^2`; at e this is zero. The other nonzero options omit terms or use a single factor. |
| 12 | A | `sec(pi/3)tan(pi/3)=2sqrt(3)`; sqrt(3), 4, and -2sqrt(3) are distinct and incorrect. |

Every card was separately checked against its limit or derivative rule. The guide’s table product is 2 and quotient 5/2. In the written response, continuity gives `b=0`, slope matching gives `a=2`, and scaling by `3h` gives limit 6; direct left-branch substitution gives `9h+6→6`, and the right branch gives exactly 6. Domain, radians, and “finite derivative” qualifications are explicit.

## Theorems: every key and alternative reviewed

| Q | Key | Justification and rejected alternatives |
| --- | --- | --- |
| 1 | B | IVT on two disjoint open intervals guarantees at least two distinct roots, not exactly two; the middle listed value is -3, not zero. |
| 2 | D | The function’s only values are -1 and 1, and the jump at 0 violates continuity. The interval is closed, the signs differ, and IVT does not require differentiability. |
| 3 | A | EVT applies despite the corner. MVT lacks differentiability at 2; no sign change is supplied; extrema may be endpoints or nondifferentiable. A translated absolute-value example supplies a counterexample to the proposed derivative guarantee. |
| 4 | C | `1/x≥1/2` for `0<x≤2`, with equality at 2. Values become arbitrarily large near 0, so there is no maximum. A bounded domain alone is insufficient, and an open boundary does not remove the existing minimum. |
| 5 | D | Secant slope is 2 and `3c^2-1=2` yields ±1. The left endpoint -1 is excluded, leaving only 1. Neither 0 nor sqrt(3) has derivative 2. |
| 6 | B | sqrt(x) meets continuity on the closed interval and differentiability in the interior, despite its endpoint vertical tangent. Solving `1/(2sqrt(c))=1/3` gives `9/4`, not 3. The derivative at 9 is finite. |
| 7 | C | `|x|` has side derivatives ±1 and no derivative at the corner. There is no interior zero derivative; equal endpoints and continuity alone do not suffice. |
| 8 | A | Both endpoint values are zero; `3c^2-3=0` yields two interior points ±1. Zero is not stationary, and the endpoints are neither eligible nor stationary. |
| 9 | A | MVT yields `f(4)-3≥2(3)=6`, hence `f(4)≥9`. Equality is not required; examples with larger constant slope reject the upper-bound option. The option permitting values below 9 is false. |
| 10 | C | Differentiability gives continuity; IVT establishes existence and strictly positive derivative establishes strict increase. Thus exactly one root, not zero, multiple, or indeterminate uniqueness. |
| 11 | B | The affine function is increasing and has maximum 5 at endpoint 2 while its derivative is 2. The stationary interior condition does not apply at the endpoint. Value 1 is the minimum. |
| 12 | D | MVT on [2,3] gives zero change, so f(3)=7. The condition holds at every interior input, not merely one stationary point. |

All theorem cards distinguish sufficient conditions from necessary conditions. Failed hypotheses are called inconclusive, not proof of a failed conclusion. MVT guarantees existence without uniqueness or a midpoint location. The constant-function card specifies an open interval. The guide’s secant example is 3; the written response obtains one root from IVT plus strict increase, and an interior derivative 2 from MVT. No claim requires the root and derivative point to coincide.

## Rates and optimization: every key and alternative reviewed

| Q | Key | Recomputed model, domain, and rejected alternatives |
| --- | --- | --- |
| 1 | D | Pythagoras gives y=12 m; `y′=-xx′/y=-10/12=-5/6 m/s`. The positive answer has the wrong direction; -12/5 swaps geometry; -2 assumes equal rates. |
| 2 | B | `V′=4pi*r^2*r′` gives `36pi=36pi*r′`; r′=1 cm/s. The other options incorrectly use powers or coefficients. |
| 3 | A | Similarity gives r=h/3. `V=pi*h^3/27`, so `V′=pi*h^2*h′/9`; h=6 yields h′=1 m/min. The other values drop the similarity or derivative factors. |
| 4 | C | Product rule with signed rates gives `(-1)(4)+6(2)=8 cm^2/s`, not rate product -2, wrong-sign sum 16, or reversed sign -8. |
| 5 | B | Perpendicular geometry yields d=5 km and `d′=(3*40+4*30)/5=48 km/h`; neither sum 70 nor speed-vector magnitude 50 is the line-of-separation rate. |
| 6 | D | `6s=2(x+s)`, hence s=x/2 and s′=1.5 m/s. Tip speed is 4.5 m/s, an intentionally distinct alternative. Neither person speed 3 nor 9 is the shadow-length rate. |
| 7 | C | `A=x(60-2x)` for 0<x<30 has derivative `60-4x`. It changes + to - at x=15; remaining side is 30 and area 450 m². Other proposed areas do not maximize this three-sided fence model. |
| 8 | A | `V=216x-60x^2+4x^3` for 0<x<6. Roots of `V′=12(x^2-10x+18)` are `5±sqrt(7)`. Only the smaller is feasible and it changes + to -. Boundary limits are zero; 6 is degenerate and 3 is not stationary. |
| 9 | C | With r>0 and h=54/r², closed area is `S=2pi*r^2+108pi/r`. The derivative’s sign is that of r³-27, so r=3 cm is the unique global minimizer. Height is 6, a distractor rather than the radius. |
| 10 | A | `D²=x²+(x²-3)²=(x²-5/2)²+11/4`. Minimum 11/4 occurs at x=±sqrt(5/2). Derivative `2x(2x²-5)` confirms the two minima and stationary maximum at 0; 9 is the squared distance at 0 and 5/2 is x², not distance². |
| 11 | D | Profit is `40q-q²/2-100`, 0≤q≤100. Derivative 40-q changes + to - at q=40. Profit there is 700 versus endpoint values -100 and -1100. Quantity 50 maximizes revenue instead. |
| 12 | B | Radian chain rule gives `10 sec²(pi/4)(0.2)=4 m/s`. Other choices omit the trig or angular-rate factor. Geometry and sign convention are supplied in the stem. |

The guide’s separate cone example gives depth rate 3 m/min. For the written open-top cylinder, one circular base yields `S=pi*r²+32pi/r`; `S′=2pi(r³-16)/r²`, so `r=cube_root(16)>0` is a global minimum by a complete derivative-sign argument and `h=16/r²=r`. A closed cylinder would have different area and is explicitly distinguished. Independent peer feedback identified that the general minimum-sign-test card also needed continuity at the candidate, to exclude jumps. Card 11 now explicitly assumes continuity on an interval and differentiability away from the interior candidate; its ID is unchanged. All geometric quantities are positive where required, bounded cut domains are stated, squared distance is minimized over real x, profit output has its domain, and rate units are attached.

## Freeze and peer review

The three file hashes above identify the complete authored versions for independent review. Source changes after this record require regenerating the checks and updating the hashes. Publication and independent cross-review are managed separately by the root task; this file records neither as already completed.
