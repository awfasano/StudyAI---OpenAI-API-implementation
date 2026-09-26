# StudyAI: features to test with AP students

## Additional ideas — September 25, 2026

These are product hypotheses for a later update, not promises about the 3.1 release or findings from student research. The current submission adds the public library reader.

| Idea | Additional student value | Small first version |
| --- | --- | --- |
| Practice variations | Find out whether a student understands the concept after reviewing a mistake. | After a missed question, offer one new problem with different details, explain it, and compare the attempts. Keep the original question and answer key intact. |
| Handwritten solution coach | Get feedback on a worked solution without retyping every line. | Add a photo to the existing typed free-response coach, let the student verify the transcription, and show the first step needing attention before revealing a solution. |
| AP exam countdown | Turn existing short review sessions into a plan across several weeks. | Use the student's entered exam date and weekly time budget, then reschedule missed sessions and prioritize weak topics. |
| Teach it back | Discover a gap by explaining an idea rather than selecting an answer. | Carlisle asks one follow-up question at a time about a selected pack; start with text and consider voice later. |
| Study partner challenges | Give classmates a concrete shared activity after joining a library. | Invite-only, asynchronous five-question rounds with opt-in sharing of explanations and results. |
| Teacher collections | Help students find a coherent sequence for their actual class. | Curated pack collections organized by course and unit, with clear authorship and correction history; only claim teacher review when it occurred. |

Suggested order: practice variations first, followed by the handwritten solution coach. Both build on existing practice and feedback flows. Ask students to try a small prototype and observe whether they can explain and solve a different problem afterward. New content for the current three supported courses can also expand the public library without building another app feature.

The seven requested priorities now have working local implementations; see [STUDY_FEATURES.md](STUDY_FEATURES.md) for current behavior and remaining limits. Teach-it-back remains a future idea. The rationale below records product hypotheses, not findings from interviews or usage data. The strongest direction is a short loop: bring class material, practice, understand a mistake, then know what to do next.

| Priority | Feature | What the student gets | First useful version |
| --- | --- | --- | --- |
| 1 | Weak-spot review | “Here are the three topics you should work on today.” | Save quiz attempts, tag missed questions by AP unit, and offer a short review queue that also remembers confidence. |
| 2 | Free-response coach | Feedback on an explanation, essay, or worked solution, followed by another attempt. | Start with one course and one question type. Show which practice criteria the response satisfies, quote supporting parts of the student's answer, explain missing reasoning, and give a hint before a model answer. |
| 3 | A realistic daily plan | A useful session even when the student has only ten minutes. | Ask for the course, target date, and available time; mix weak topics with scheduled reviews. Let students reschedule without losing progress. |
| 4 | Show where an explanation came from | A way to check an AI answer against their own notes. | Let students opt to retain source pages; attach page/paragraph references to explanations and flag material the AI could not read. |
| 5 | Make a test for this week's class | Practice matched to the actual upcoming unit test. | Combine several note sets, select units and difficulty, choose question types/count, and offer timed or untimed mode. |
| 6 | Class study packs | A useful shared collection classmates can improve together. | Build on the existing private libraries: named packs with notes, cards, and quizzes; invite links; saved versions; and a way to flag a questionable answer. |
| 7 | Resume and study offline | The same study session is still there after a bus ride or lost connection. | Download a saved set, retain quiz answers and progress locally, and sync completed attempts after reconnecting. |
| 8 | Teach it back | A chance to explain an idea in their own words and discover gaps. | Start with typed explanations. Carlisle asks one follow-up question at a time and checks reasoning; voice can follow once the interaction proves useful. |

Free-response practice is particularly relevant to this audience: College Board provides released questions, scoring guidelines, and sample responses in its [AP exam practice resources](https://apstudents.collegeboard.org/ap-exams-what-to-know/practice-for-exams). A coach should present its output as practice feedback, with course-specific criteria and uncertainty, rather than claiming official scoring or a predicted AP result.

## Keep the fun connected to learning

Let progress decorate Carlisle's study space, unlock course-themed stickers, or complete an optional small-group challenge. Reward finishing a review and improving understanding. Missed days should not erase earned progress. Keep these touches out of the way during an exam-style session.

## What to build first

The saved-progress foundation, weak-spot reviews, daily sessions, and initial coach are now implemented. The next product step is to test the connected flows with students and refine the feedback and scheduling based on actual use before expanding the course catalog.

Validate with a small group of students: watch them bring material from a real class, finish a session, and return later. Ask what they expected to happen next and which screen they would open the night before a unit test. Measure completed sessions, return visits, and whether students can correct their earlier mistakes; treat feature votes as supporting evidence, not proof of usefulness.
