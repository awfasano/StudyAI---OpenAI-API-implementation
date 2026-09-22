# AIcademy: a $0 launch kit

**Execution update, September 21:** the [refreshed website](https://awfasano.github.io/aicademy-pages/) and [study article](https://awfasano.github.io/aicademy-pages/study-notes-to-practice.html) are now live. Social posting awaits the destination account handle. See [publishing status](PUBLISHING_STATUS.md) for what was completed and what remains. The notes below describe the original September 20 preparation checkpoint.

**Turn your notes into AP practice. Work on what you miss.**

This kit gives AIcademy a clearer reason to try it and enough material for two weeks of free promotion. Start with one social account, a few useful demonstrations, and teachers or tutors you already know. There is no ad spend or paid tooling in this plan.

Prepared September 20, 2026 for version **3.0 (6)**. That version has been submitted for App Review with manual release enabled. The campaign starts when it is publicly downloadable. These files are ready to use; no social posts, messages, website changes, or App Store metadata changes were published during this work. The submitted native app and subscription prices were unchanged.

## Open these first

- [Visual preview](assets/contact-sheet.png): six carousel slides, three story graphics, a pre-launch teaser, and a study handout.
- [24-second vertical launch video](assets/video/aicademy-v3-launch-24s.mp4): a finished, silent slideshow with the campaign text on screen. This is an illustrated product introduction; it contains no app recordings. Add your own voice or platform-cleared audio if desired.
- [Organic launch copy](ORGANIC_LAUNCH_KIT.md): six actual demo scripts to record, captions, profile bios, founder-disclosed outreach, and a 14-day schedule.
- [Website and press copy](WEBSITE_AND_PRESS_COPY.md): a clearer download path, website sections and FAQ, search/share copy, press blurb, and an evergreen article.
- [App Store copy](APP_STORE_COPY.json): proposed name, subtitle, promotional text, description, and search terms. Keep the existing review moving; apply editable copy at an appropriate release opportunity.
- [Claims and measurement](CLAIMS_AND_MEASUREMENT.md): what the product supports, what to measure, and a simple feedback log.

## What to post first

**Before release:** [the coming-soon graphic](assets/png/prelaunch-coming-soon.png) and the honest teaser in the launch kit. It explains that version 3 is submitted for review. Update the status wording if Apple’s status changes before posting.

**At release:** post the six-slide carousel below in order, or use the finished vertical video. Follow it with the notes-to-quiz demo from script 1. Use this caption:

> Your notes. Your next practice session. ✨
>
> I built AIcademy to help you turn photos or text into a study guide, flashcards, and a quiz—then work on the questions you missed. Ask Carlisle about the parts that still need an explanation.
>
> Version 3 has original starter practice for AP Biology, Calculus AB, and U.S. History. Try the free Biology sample without an account. AI tools require sign-in and have a shared daily allowance; optional Premium gives you more.
>
> Search AIcademy on the App Store.

**After that:** follow the 14-day schedule. Repeat the demonstration people find useful with another topic. Use actual replies and observed downloads to decide what to make next; the kit makes no growth or grade guarantees.

## Graphics ready to use

| Asset | Download | Use |
| --- | --- | --- |
| 1. Notes everywhere? | [PNG](assets/png/01-notes.png) | Carousel opener |
| 2. Your notes. Your practice. | [PNG](assets/png/02-practice.png) | Photos/text → quiz choice |
| 3. Stuck on “why?” | [PNG](assets/png/03-chat.png) | Carlisle follow-up questions |
| 4. Missed it? | [PNG](assets/png/04-review.png) | Review loop |
| 5. Big AP energy. | [PNG](assets/png/05-ap.png) | Three supported starter courses |
| 6. Try a little. | [PNG](assets/png/06-start.png) | Free sample CTA |
| Notes story | [PNG](assets/png/story-01-notes.png) | Story or vertical post |
| Test tomorrow story | [PNG](assets/png/story-02-tomorrow.png) | Planning use case |
| Missed question story | [PNG](assets/png/story-03-misses.png) | Weak-spot review use case |
| Coming soon | [PNG](assets/png/prelaunch-coming-soon.png) | Pre-release founder update |
| Study handout | [PNG](assets/png/class-study-handout.png) | Useful review routine, printable at US Letter size, with App Store QR |

Carousel/teaser: **1080 × 1350**. Stories/video: **1080 × 1920**. Handout: **1275 × 1650** (US Letter at 150 pixels per inch). Add the real App Store link using the platform’s link control where available; the drawn text is not a clickable link. Alt text is included in [campaign.json](source/campaign.json).

Use the diagrams as social illustrations. Use the [three real app captures](press/) for press or a website showing the product. Those PNGs are unchanged native captures, with [provenance](press/provenance.json). The social diagrams are not screenshots of an interface or evidence of a generated answer.

## The website improvement

The current public website’s hero sends visitors to **Get Support**, and its copy lists general tools without a strong first study task. The replacement copy puts **Find AIcademy on the App Store** first, then shows the notes → practice → review sequence. It also replaces the old 25-question statement with the implemented 5/10/15/20 options. This is prepared copy; the live website was not edited.

Use the public name **AIcademy** consistently. “StudyAI” remains an internal project name. Keep Carlisle as the study companion, and lead marketing with the student’s next useful action rather than the AI model name. The visual palette follows the app’s lavender, mint, peach, and purple, with yellow accents and large, direct headlines.

## Editing and export

The artwork is original vector layout, with editable text and shapes. Change [campaign.json](source/campaign.json), then regenerate:

```sh
node Marketing/scripts/render-assets.cjs
python3 Marketing/scripts/render-video.py
```

The image renderer requires Node and `sharp`; it can use the installed Codex runtime or `AICADEMY_NODE_MODULES`. The video renderer requires `ffmpeg` on PATH or `AICADEMY_FFMPEG`. SVGs and PNGs are both included, so these tools are not required to use the finished assets. The QR source encodes only `https://apps.apple.com/app/id6447424277`; it does not collect data or provide campaign attribution.

## Research behind the choices

The public [App Store page](https://apps.apple.com/us/app/aicademy/id6447424277) and [website](https://awfasano.github.io/aicademy-pages/) were read on September 20, 2026; the public listing still showed version 2.1. Product claims for version 3 were checked against the local implementation and release record.

[Apple’s product-page guidance](https://developer.apple.com/app-store/product-page/) supports concise, concrete descriptions, benefit-led real screenshots, a 30-character name/subtitle, 170-character promotional text, and 100-character keywords. The prepared metadata stays within these limits and avoids hard-coded regional prices. These are proposed relevant search terms, not measured search-volume or ranking results.

[TikTok’s short-video guidance](https://ads.tiktok.com/business/en/blog/tiktok-short-video-best-practice) recommends an early hook, clear product demonstration, and a specific call to action. The scripts apply those creative principles without assuming a particular algorithm outcome. The suggested 14-day schedule and time budgets are our working plan, not platform requirements or guaranteed results.


### September 21 execution update

Version 3.0 is publicly available. The [live website](https://awfasano.github.io/aicademy-pages/) now uses launch copy and links to a [first-session article](https://awfasano.github.io/aicademy-pages/aicademy-3.html). See [publishing status](PUBLISHING_STATUS.md) for verified deployment and Google Search Console results, and [domain/search handoff](DOMAIN_AND_SEARCH_SETUP.md) for the pending Cloudflare connection. These execution records supersede earlier preparation-only and coming-soon checkpoints; social posts and outreach still require destination accounts or recipients.
