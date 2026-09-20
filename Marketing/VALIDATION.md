# Marketing asset verification

Verified September 20, 2026. This work adds marketing files and a README link; it does not change native app behavior or the build submitted to Apple.

- Rendered and visually inspected all eleven PNG graphics on the contact sheet. Editable SVGs and their JSON copy source are included.
- Six carousel slides and one teaser are 1080 × 1350; three stories are 1080 × 1920; the US Letter handout is 1275 × 1650.
- Exported and inspected the 24-second vertical slideshow: H.264, 1080 × 1920, 30 fps, no audio. It contains original illustrated cards, not an app demonstration. The six live-demo scripts require recording separately.
- Apple Vision decoded the QR from the finished handout PNG as exactly `https://apps.apple.com/app/id6447424277`.
- Visually checked all three included native press screenshots. They contain no visible account identifiers or credentials. SHA-256 comparison confirms that each is byte-for-byte identical to its verified source capture; see `press/provenance.json`.
- App Store fields pass length checks: name 25/30, subtitle 26/30, promotional text 155/170, keywords 88/100, description 2254/4000. See `assets/copy-validation.json`.
- Product claims were reviewed against the submitted implementation: three AP starter courses, maximum 20 generated quiz questions, five generated flashcards, shared daily free AI allowance, preset typed-response coaching, and bounded offline behavior.
- The copy provides a pre-release teaser and identifies all other new-feature assets as materials for public version 3 availability. No public posting, messaging, ad spend, live website change, metadata change, pricing change, or review withdrawal occurred.
- This kit has not been audience-tested. It includes a manual measurement log; no campaign attribution or production marketing analytics was installed.

The original source-capture verification is in `artifacts/appstore-screenshots-3.0/VERIFICATION.md` in the app repository. Technical verification scratch files remain under `artifacts/marketing-2026-09-20/` and are not part of the public marketing assets.
