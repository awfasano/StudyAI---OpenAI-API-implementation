# Calculus editorial record — October 10, 2026

Three original, focused AP Calculus AB packs add 36 flashcards, 36 four-option questions, three study guides, and three short written exercises with model self-checks. They extend the earlier library into composite/implicit/inverse derivatives, differential equations, and area/volume. They are supplemental practice, not official AP questions, complete units, official rubrics, or predicted scores. All questions can be attempted without a calculator; exact forms are retained.

This record describes authoring and local checks. It does not claim production publication. No existing pack, application code, version, credential, or deployment was changed by this authoring task.

## Scope and sources

The [current AP Calculus AB course page](https://apcentral.collegeboard.org/courses/ap-calculus-ab) and its linked [course and exam description](https://apcentral.collegeboard.org/media/pdf/ap-calculus-ab-and-bc-course-and-exam-description.pdf) were checked on October 10, 2026. The course page says the 2026–27 clarifications do not change course content. The [Fall 2026 clarifications](https://apcentral.collegeboard.org/media/pdf/ap-calculus-ab-bc-course-and-exam-description-clarifications.pdf) were also checked, including the Unit 7 wording about the possible multiplicity of solutions. No claim that every differential equation has infinitely many solutions appears here.

| Pack | Selected scope mapping |
| --- | --- |
| `ap-calculus-ab-chain-implicit-inverse` | Unit 3: chain, implicit, inverse, and inverse-trigonometric derivatives; choosing differentiation rules; second derivatives (3.1–3.6). |
| `ap-calculus-ab-differential-equations-modeling` | Unit 7: rate models, solution verification, slope-field interpretation, separation, initial values, and exponential models (7.1–7.4, 7.6–7.8). Local tangent approximation also connects to 4.6. |
| `ap-calculus-ab-integration-area-volume` | Unit 6: basic antiderivatives and substitution (6.8–6.9). Unit 8: areas in x or y and crossings (8.4–8.6), specified cross sections (8.7–8.8), disks and washers including a shifted axis (8.9, 8.11–8.12). |

Mappings are editorial judgments, not College Board approval. Euler’s method, logistic models, integration by parts, partial fractions, improper integrals, shell methods, and arc length are not used. The older linked [Course at a Glance](https://apcentral.collegeboard.org/media/pdf/ap-calculus-ab-bc-course-at-a-glance.pdf) was consulted for topic labels only; none of its older timing or exam-weight information is reproduced. No released exam item was copied. The mathematical examples, numbers, distractors, and explanations were authored for these packs and recomputed from the stems.

## Answer and ambiguity checks

A–D correspond to indices 0–3. Each quiz has three of each correct-answer letter, four distinct options per item, and one correct answer. Domain and sign assumptions, slice direction, radius/diameter wording, and unit labels were reviewed alongside the arithmetic. The notes identify this as original, focused practice and point to the official course page for scope.

### Chain reaction

| Question | Key | Recomputed answer |
| --- | --- | --- |
| 1 | C | Outer factor 4 times inner derivative 6x gives `24x(3x^2 + 2)^3`; confirmed by polynomial expansion. |
| 2 | A | `5cos(5x)` at zero is 5, with radians explicit. |
| 3 | D | Logarithm requires `x > -1/2`; slope at 1 is `2/(2+1) = 2/3`. |
| 4 | B | Chain derivative `2x*e^(x^2-1)` at 1 gives 2. |
| 5 | A | `(1,2)` satisfies the relation; implicit slope `-(2x+y)/(x+2y)` is `-4/5`. |
| 6 | C | `(2,3)` lies on the circle; `y′=-x/y=-2/3`, used with the original point. |
| 7 | B | Inverse input 5 corresponds to original input 2; reciprocal slope is `1/4`. |
| 8 | D | The inverse sends 3 to -1; chain factor 2 gives `2/(-2)=-1`. |
| 9 | C | `4/(1+16x^2)` at `1/4` equals 2. |
| 10 | B | `2/sqrt(1-4x^2)` at zero equals 2; zero is in the derivative domain. |
| 11 | D | Table composition gives `f′(3)*g′(1)=5*(-2)=-10`. |
| 12 | A | Twice differentiating `(x^2+1)^3` gives value 6 at zero; confirmed by expansion. |

Key string: `CADBACBDCBDA`.

Notes/card review: the worked implicit point `(1,1)` yields slope -1; the written point `(2,1)` yields -5/4 rather than the swapped-coordinate -4/5. Tangent lines contain their specified points. The card circle point `(1,3)` satisfies the equation and has slope -1/3. Product plus chain rules in `xy^2` give `y^2+2xy*y′`. The logarithm and arcsine cards state real-domain restrictions; the arcsine endpoints are distinguished from its derivative domain. The inverse cards explicitly distinguish inverse and reciprocal functions. The expanded second derivative of `(x^2+2)^2` is `12x^2+8`. No inference of a vertical tangent is made solely from a zero denominator.

### Rate detectives

| Question | Key | Recomputed answer |
| --- | --- | --- |
| 1 | B | At `(2,-1)`, `x-y=3`. |
| 2 | D | `2y` is constant along a horizontal row; it vanishes at `y=0` and has the sign of y. |
| 3 | A | `3e^(2x)` differentiates to twice itself and is 3 at zero; both conditions hold. |
| 4 | C | Separation gives `ln|y+1|=x^2/2+C`; the initial value gives `y=3e^(x^2/2)-1`. |
| 5 | D | `M=50e^(-0.4t)` gives `50e^-2` grams at 5 hours. |
| 6 | B | `e^(6k)=1/2` implies `k=-ln(2)/6` per hour. |
| 7 | C | Integration gives `y^2=2x^3+C`; initial data gives C=2 and the positive root. The stated interval `x>-1` keeps the denominator nonzero. |
| 8 | A | `y=4` satisfies the original equation but is excluded by division by `y-4`. |
| 9 | B | At `(3,4)`, slope `4(2-3)=-4`; positive function value does not imply positive derivative. |
| 10 | C | Slope at `(0,1)` is 1; tangent line is `y=1+x`, identified as a local approximation. |
| 11 | A | Two-day factor 4 gives a one-day factor 2; `80*2^3=640`. |
| 12 | D | `y″=2y+2xy′`; `y′(1)=6`, hence `y″(1)=6+12=18`. |

Key string: `BDACDBCABCAD`.

Notes/card review: the shifted worked solution `3e^(x^2)-2` has the required derivative and value 1 at zero, while the excluded equilibrium `y=-2` is discussed separately. The separable reciprocal example differentiates back to `y′=xy^2`, with the zero solution separately retained. The initial value -3 selects the negative root in the square-root card. Continuous proportional growth of 0.03 per day is not described as exactly 3% discrete daily growth. Every physical rate identifies time and amount units. The written decay exercise distinguishes positive k in `M′=-kM` from the signed coefficient in `P′=kP`; it gives `k=ln(2)/4` per hour, 15 grams at hour 12, and `-15ln(2)` grams/hour at hour 4. A single horizontal segment is not called an equilibrium without checking the full equation.

### Slice it up

| Question | Key | Recomputed answer |
| --- | --- | --- |
| 1 | A | Substitute `u=x^2+2`, bounds 2 and 3, to integrate `3u^2`; answer 19. Direct expansion agrees. |
| 2 | C | `2ln(e)-2ln(1)=2` on the positive integration interval. |
| 3 | B | Intersections 0 and 2; integrate `2x-x^2` to obtain `4/3` square units. |
| 4 | D | Curves change order at zero; two positive pieces each contribute `1/4`, total `1/2`. |
| 5 | C | Horizontal width `4-y^2` on `[-2,2]` integrates to `32/3` square units. |
| 6 | A | Disk area `pi*(x+1)` on `[0,3]` gives `15pi/2` cubic units. |
| 7 | D | Washer area `pi*(9-x^2)` on `[0,2]` gives `46pi/3`. The gap-squared distractor gives `26pi/3`, a different value. |
| 8 | B | Shifted radii `x+1` and 1 give `pi*(x^2+2x)`; volume `20pi/3`. |
| 9 | A | Square area `(2-x)^2` on `[0,2]` integrates to `8/3`. |
| 10 | D | Diameter `2sqrt(x)` gives radius `sqrt(x)`; semicircle area `pi*x/2` integrates to `4pi`. |
| 11 | B | Specified equal legs x give triangle area `x^2/2`; volume `4/3`. |
| 12 | C | Horizontal disk radius `y^2` gives `pi*y^4`; volume `pi/5`. |

Key string: `ACBDCADBADBC`.

Notes/card review: the substitution note gives `7/2`; the area note gives `1/6`; the disk and washer worked examples give `8pi` and `11pi/3`. Differentiating the card antiderivative `(x^2+1)^4/2` returns `4x(x^2+1)^3`. New substitution bounds are 3 and 11. The shifted-axis card measures distances from `y=-2`, giving radii `x+2` and 2. The written example has intersections 0 and 3, area `9/2`, and washer volume `162pi/5`. Each result uses the correct square/cubic units. Semicircle diameters, triangle legs, and square sides are explicit. Notes caution that an axis passing through a region may remove the proposed washer hole; all quiz regions have the cross sections asserted in their explanations.

## Verification

An ad hoc Python checker completed **85 arithmetic/algebra and numerical sanity checks** across questions, notes, cards, and written self-checks. Polynomial derivatives, expansions, definite integrals, and rational quantities used `fractions.Fraction`; two supplementary exponential/logarithm checks used numerical tolerances. These are arithmetic support, not a replacement for the domain, geometric, and conceptual review above. No paid model call or Firebase operation was performed.

The existing Node 22 publisher validator returned `validated-locally`, 12 cards, 12 questions, `dryRun: true`, and `writes: 0` for each JSON file:

```sh
artifacts/node22/node_modules/node/bin/node Backend/functions/scripts/public-library.js validate Backend/public-library/ap-calculus-ab-chain-implicit-inverse.json
artifacts/node22/node_modules/node/bin/node Backend/functions/scripts/public-library.js validate Backend/public-library/ap-calculus-ab-differential-equations-modeling.json
artifacts/node22/node_modules/node/bin/node Backend/functions/scripts/public-library.js validate Backend/public-library/ap-calculus-ab-integration-area-volume.json
```

| Pack | File bytes | Content JSON bytes | Notes characters | Full native chat characters / bytes |
| --- | ---: | ---: | ---: | ---: |
| Chain reaction | 11,788 | 9,516 | 2,942 | 7,677 / 7,799 |
| Rate detectives | 12,967 | 10,685 | 3,289 | 8,879 / 8,971 |
| Slice it up | 13,584 | 11,314 | 3,359 | 9,535 / 9,603 |

Chat totals reproduce `PublicStudyPack.chatContext`: notes, numbered cards, numbered questions, lettered options, correct-answer letters, and explanations, joined by blank lines. Each complete body fits beneath the 11,800-character editorial target and 12,000-character app limit. All text is ordinary plain text and requires no new renderer or schema.

All 72 new item IDs are stable UUIDv5 values using namespace `3de68502-0245-5753-b286-68178f2e6536`, derived from `https://aicademy.app/public-library/original-calculus-october-2026`. Names combine the pack slug, `card` or `question`, and one-based item number. At author validation time, all 366 item IDs across the pack files then present were globally unique; the root task should repeat this aggregate check after all authors finish.

Author-validated JSON SHA-256 values:

- Chain reaction: `edd14b23ccb53b4032e6d67240aeea21d7c8e6067ceb7d6123c0b7562f600834`
- Rate detectives: `32949380af61a2c8efa337f2cfda4bcba4350cbe75a95e468c3c9c1168eb97c5`
- Slice it up: `e2311450631ddcf890fe0d8791478af2dfb765f7c5234cfe7aa81eb18351fa0d`

Independent cross-review is to be recorded by the root task before publication. If review changes any JSON, revalidate that file and bind the final review to its new hash.
