# AIcademy marketing claims and measurement

Prepared September 20, 2026 for **version 3.0 (6)**. These are claims supported by the submitted build, not a statement that version 3 is publicly available. Launch posts and assets describing these features are for use **after public release**. App Review submission, approval, and public release are separate events; check [release status](../RELEASE_3_STATUS.md) before publishing.

The central promise is: **Turn your notes into AP practice. Work on what you miss.** Lead with an understandable study task and show the app doing it. A model name, test count, or successful purchase check is not evidence of better grades.

## Claim guardrails

| Use this claim | Keep this qualification | Implementation evidence |
| --- | --- | --- |
| Turn notes and photos into a study guide, flashcards, and a quiz. | Each generated set has five flashcards and a choice of 5, 10, 15, or 20 quiz questions. Inputs are bounded: three images, 12,000 combined text characters; PDFs up to 10 MB and 12 pages. Detailed notes are needed for useful longer quizzes. | [Source generation](../StudyAI/SourceStudy.swift), [imports](../StudyAI/StudySourceImport.swift) |
| Review the questions that tripped you up. | Missed and unanswered quiz questions enter review. Subsequent answers determine when those questions return. This does not diagnose every knowledge gap or predict mastery. | [Progress and review scheduling](../StudyAI/StudyProgress.swift) |
| Make ten minutes count. | Students choose 5, 10, or 20 minutes for an estimated review mix. It is not a guaranteed completion time or measured improvement in learning. | [Daily study interface](../StudyAI/StudyProgressViews.swift) |
| Get another explanation with Carlisle. | Chat discusses the selected study material. For generated sets, it receives generated study text, not an exhaustive search of every original note or PDF. Long context is bounded; chats last for the open session. | [Study-set chat entry](../StudyAI/SourceStudyView.swift), [chat context](../StudyAI/MaterialChat.swift) |
| Start with original AP practice. | Three courses: AP Biology, AP Calculus AB, and AP U.S. History. Six five-question mini-tests and 25 starter deck questions. Not full courses, full-length exams, official questions, or an exam simulator. | [AP course catalog](../StudyAI/APStudyCatalog.swift), [mini-tests](../StudyAI/APPracticeTests.swift) |
| Explain your reasoning, get feedback, and revise. | The coach has three authored prompts, one per course, with typed answers, hints, and model responses. It does not grade arbitrary uploaded FRQs, handwritten work, or unseen graphs. Criteria are independently authored practice guidance, not official scoring. | [Free-response prompts and limits](../StudyAI/FreeResponseCoach.swift) |
| Organize the time before your next test. | A guide, cards, quiz, and study blocks fit 15–180 selected minutes. The plan does not know what the teacher will ask or guarantee readiness. | [Test-prep plan](../StudyAI/TestPrep.swift) |
| Build class study packs together. | Invitation-code libraries support member contributions and content flags. Sharing requires an account and connection. Flagging content is not teacher verification or a guarantee of correctness. | [Shared library service](../StudyAI/SharedLibraryService.swift), [shared packs](../StudyAI/SharedStudyPack.swift) |
| Review saved material offline and keep your place. | Applies to bundled practice, downloaded sets, and local practice progress. AI generation, chat, feedback, and cloud sync require internet. The offline shelf holds 20 downloaded sets; coach drafts/history and retained source originals stay on their device. | [Progress behavior](../STUDY_FEATURES.md#study-progress-and-syncing), [progress implementation](../StudyAI/StudyProgress.swift) |
| Open source references to check an explanation. | Source links validate a location and, for text, an excerpt match. They do not prove the reasoning is correct. Reopening original material later requires choosing device-only source retention; originals are not synced with generated sets. | [Source viewer](../StudyAI/SourceEvidenceViews.swift), [source handling](../STUDY_FEATURES.md#sources-and-test-prep) |
| Try a sample—no account needed. | This describes the welcome sample and bundled practice. AI generation, chat, and feedback require sign-in. Do not imply every feature works without an account. | [Welcome sample and account scope](../README.md#open-and-run) |

Retain the existing disclosures where relevant: **AI can make mistakes; check important answers against notes and course resources. AIcademy is not affiliated with or endorsed by College Board.** Do not use unearned endorsements, testimonials, score guarantees, or statements such as “teacher approved,” “100% accurate,” “ace every exam,” or “official AP rubric.”

Privacy copy must describe the actual flow. Do not promise that material never leaves the device: AI requests send selected content with consent, and generated explanations may quote it. Original source retention, generated cloud history, shared content, and AI processing are different things. [Source handling](../STUDY_FEATURES.md#sources-and-test-prep) documents those distinctions.

Some older sections of [STUDY_FEATURES.md](../STUDY_FEATURES.md) retain pre-deployment wording. Use that document for the behavior linked above; use the current [release status](../RELEASE_3_STATUS.md) for deployment and submission status.

## Free and Premium wording

Use **“Start free. Upgrade for more AI study sessions.”** Basic AP practice and shared libraries must not be portrayed as Premium-only benefits.

| Tier | Supported description |
| --- | --- |
| Free | Three daily AI study uses shared across generation, chat, coaching, and plans, plus two grammar uses. A 100,000-token daily allowance also applies. |
| Premium | No daily session-count cap, with a 1,000,000-token daily fair-use allowance. Both monthly and annual plans have the same benefits. |

Daily limits reset at midnight UTC. Avoid “unlimited AI,” “three free quizzes plus unlimited chat,” or a promised number of quizzes per token allowance. Request size and images affect usage. The [server policy](../Backend/functions/lib/study-policy.js), [allowance contract](../Backend/SERVER_ALLOWANCE_AND_RETRIES.md#server-policy), and [paywall wording](../StudyAI/Subscriptions/Views/PayWallDescriptionView.swift) are the reference.

The live U.S. prices last verified for this release were **$4.99/month and $34.99/year**. The earlier $29.99 figure was a local test setting. No price change is part of this marketing kit. Prefer localized prices shown by the App Store; verify current pricing before using a price in a new asset. See [release documentation](../README.md#before-an-app-store-update).

## Organic measurement log

This is a **manual reporting template**, not installed analytics or a claim that these metrics are available. Copy a row per asset and observation window. Preserve a dashboard's exact metric label and record its source. Write **unknown** for unavailable or unobserved values; use **0** only when the source explicitly reports zero for that window.

| Asset ID / channel / hook | Published date and timezone | Observation window | Views | Profile visits | Outbound clicks | App Store product page views | First-time downloads | Meaningful feedback | Source / scope / caveats |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| TEMPLATE — replace with asset details | Not published | Not observed | unknown | unknown | unknown | unknown | unknown | unknown | Add dashboard/export/manual-note source and whether figures are asset-specific, channel-wide, or app-wide. |

Use these recording rules:

- Capture comparable windows, such as the same number of days after each post, and record the date retrieved. Do not compare a one-day total with a month-long total without labeling the difference.
- Views are exposure, not unique students or completed study sessions. Profile visits, clicks, and downloads are separate observations. Do not sum overlapping audiences into a unique-user total.
- Generic App Store links do not establish which post caused a download. If only app-wide product page views/downloads are available, record them as app-wide context, not attributed results for each post. A download increase after a post is a timing observation, not proof of causation.
- Do not calculate a conversion rate from unknown values or incompatible sources, windows, or scopes. Even a valid same-scope ratio is descriptive; it does not prove the creative caused an outcome.
- Meaningful feedback is a specific question, confusion, use case, reported result, or observed obstacle. Likes and generic praise belong in separate engagement notes. Distinguish a person's report from something observed directly.
- State the limits of small samples. There is no assumed industry benchmark or guaranteed target in this kit.

## First-session feedback is separate from analytics

The marketing work does not add or verify a production analytics funnel for sample starts, study-set generation, quiz completion, weak-spot review, retention, or paid conversion. Existing local progress records and unit tests are not a measured marketing funnel. An analytics claim needs a separately defined event, implemented instrumentation, and verified reporting before use.

For a voluntary pilot after version 3 is publicly available, record observed behavior or the participant's report using the table below. Use a participant code and synthetic or voluntarily supplied study material; raw student notes, account details, or answers are unnecessary in the marketing log. These observations should not be called app-wide activation or retention rates.

| Session / participant code | Course / task / app version | Evidence type | First useful result | Obstacle or confusing wording | Explanation or source issue | Chosen next action | Follow-up status |
| --- | --- | --- | --- | --- | --- | --- | --- |
| TEMPLATE | Planned, not run | unknown — mark directly observed or self-reported | unknown | unknown | unknown | unknown | unknown |

Useful prompts: “What were you trying to study?”, “Where did you hesitate?”, “Which explanation would you check with your teacher?”, and “What would make you open this again?” Record the answer, including negative feedback, rather than converting it into a testimonial.

## Warm teacher or tutor pilot

An exploratory pilot can start with two or three teachers or tutors who already know the owner and a small number of willing learners. This is a proposed learning exercise after public release; **no outreach, participation, endorsement, or result is claimed here**. Invitations and any later quoted testimonial require their own explicit authorization.

Suggested success criteria to agree before the pilot, not achieved results or market benchmarks:

- An educator can identify a concrete fit for one short activity in Biology, Calculus AB, or U.S. History and can explain the starter-content limits.
- A learner can reach a useful sample or note-based quiz, answer it, and find a missed question to revisit with little help. Record where help was needed.
- The learner can describe one point that became clearer and distinguish the AI explanation from an authoritative course answer. This is feedback, not a demonstrated grade improvement.
- The educator reviews the exact small set used, records ambiguities or errors, and sees no unresolved issue that would prevent using that particular exercise. This does not validate the entire app or model.
- Participants understand what is free, when AI requires internet, and why a source link may be unavailable on another device.
- At least one participant identifies a specific next study task they would choose the app for. An intention is not a return visit; record any later return separately as observed or self-reported.

Use the pilot to choose the next copy or product improvement. Publish only accurate descriptions of results actually recorded, with permission where another person's words or endorsement would be used.
