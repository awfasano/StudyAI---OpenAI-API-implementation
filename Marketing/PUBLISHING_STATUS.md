# Marketing execution — September 21, 2026

> Newer launch and search setup is recorded at the end of this file. The earlier preview checkpoint below is retained for history.

## Published and verified

- [AIcademy website](https://awfasano.github.io/aicademy-pages/) now has a playful responsive design, a direct App Store download path, an explicitly labeled preview of version 3, and an expandable FAQ.
- [Five-step study article](https://awfasano.github.io/aicademy-pages/study-notes-to-practice.html) is live and linked from the homepage and navigation.
- Search and sharing metadata, a 1200 × 630 share image, robots.txt, and sitemap.xml were published. These make the site easier to share and crawl; indexing or ranking improvements are not claimed.
- Existing support and privacy pages were preserved byte-for-byte.

Website repository: `awfasano/aicademy-pages`, existing GitHub Pages hosting. Published commit: `9ba38e68bb393b0efe0a6f73e5d9f7ebc0827e2b`. [Deployment](https://github.com/awfasano/aicademy-pages/actions/runs/35560528908) succeeded; Pages reported `built` at 2026-09-21 04:19:51 UTC. The live homepage and article were verified in the browser. Local checks covered desktop and phone layout, no horizontal overflow, working article navigation, FAQ expansion, correct App Store links, loaded images, and 30 relative links/anchors. No ad spend, account creation, tracking, or subscription price change was involved.

The public App Store page still showed version 2.1 during this execution. All new AP and weak-spot features remain presented as coming in version 3. No App Review setting or app-release action was taken.

## Remaining campaign work

Social posts are not published. The requested missing information is **which platform and account handle to use**. No destination account has been selected by assumption. The pre-launch teaser is ready; version 3 launch posts are for actual public availability.

Teacher/tutor and class-group outreach remain drafts. No recipients were selected and no messages were sent. The owner can identify the contacts/groups to use before outreach is sent.

The original kit was prepared September 20. Its statements about material being unpublished describe that preparation checkpoint; this record is the newer execution status. Source files for the live website are preserved locally at `/Users/awfasano/aicademy-pages-marketing` and remotely in the website repository. The app source repository was not pushed as part of this website deployment.


## Live version 3 launch and search setup — September 21, 2026 (EDT)

- The public App Store listing now shows version **3.0**, independently verified before launch copy was published. No App Review or release action was taken in this execution.
- Published current feature messaging, a free Biology-sample entry point, refreshed FAQ, and the new [version 3 launch and first-session article](https://awfasano.github.io/aicademy-pages/aicademy-3.html). The homepage announcement and footer link to it.
- Website commit `391d74ff60738ed4634ba54a0dfddbbdecdd0980`; [deployment](https://github.com/awfasano/aicademy-pages/actions/runs/35680322127) succeeded. Live homepage, launch article, study article, and sitemap return HTTP 200.
- Added factual SoftwareApplication structured data and a Google ownership-verification tag. Sitemap contains five public pages. Root discovery is now live at [robots.txt](https://awfasano.github.io/robots.txt), published in `awfasano/awfasano.github.io` commit `1b13ce795257dfa8e18fd0b42fe11b009a63ad24`. Other origin pages are unchanged.
- Validation passed: 47 relative references and fragments, unique IDs, one H1 per marketing page, JSON-LD/metadata, sitemap XML, and desktop/390px phone layouts without horizontal overflow. App Store and launch navigation links work. Support/privacy content unchanged. Claim review found no material errors.
- Google Search Console ownership was verified by HTML tag for `https://awfasano.github.io/aicademy-pages/` in the existing owner account. Submission and indexing result are recorded below when confirmed.

The custom domain `theaistudytool.com` currently serves a separate “Hello World” placeholder through Cloudflare and is not assigned in GitHub Pages. Its DNS/canonical migration is not complete. Social posts and direct outreach remain unpublished because destination accounts/recipients have not been supplied. All work remains free promotion; no ads, new analytics, or pricing changes.

Google initially accepted the sitemap submission but its Sitemaps report showed “Couldn’t fetch.” The exact submitted URL is correct. A live URL Inspection test completed at September 21, 2026, 10:43:57 PM EDT: **Crawl allowed: Yes; Page fetch: Successful; Indexing allowed: Yes.** The public response is HTTP 200, `application/xml`, and byte-for-byte identical to the valid local sitemap. This successful live fetch does not itself mean the Sitemaps report has processed the file.

The sitemap was resubmitted once after the successful live test; submission was accepted, but its report still showed “Couldn’t fetch” / zero discovered pages immediately afterward. This remains a processing/fetch-report issue for a later check, not a confirmed sitemap Success.

The homepage's URL Inspection result independently reports **“URL is on Google”** and **“Page is indexed.”** This existing indexed state was observed, not attributed to this marketing work.

Google accepted the homepage refresh request: **“Indexing requested”**, with the URL added to its priority crawl queue. This is a recrawl request, not proof that Google has already replaced its stored copy.

The new launch article was not yet indexed when inspected. Google accepted its indexing request and added it to the priority crawl queue. No claim is made that this article is already indexed or ranked. The local preview server was stopped after validation. No recurring monitoring task was created.

Cloudflare login was requested after both Chrome profiles were checked and found signed out. The custom-domain work is pending login and the mapping preference; see [prepared domain and search handoff](DOMAIN_AND_SEARCH_SETUP.md).
