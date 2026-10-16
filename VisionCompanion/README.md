# AIcademy Vision companion

AIcademy Vision is a **native visionOS prototype, not a released app**. It starts with Biology and also includes Calculus AB and U.S. History. A study desk holds the explanation and controls; a separate movable volume gives the model room beside it. The prototype also reads the existing public AIcademy study collection.

Status on October 16, 2026: Debug and Release visionOS Simulator builds succeeded, 15 shared-core tests passed, and 8 asynchronous library-store checks passed. Rendered Biology, Calculus, History, floating Biology controls, live library, and live pack-guide states were inspected. The app loaded the 28-pack catalog and cached its related Biology pack. These results do not establish a complete automated UI pass or validation on a physical Apple Vision Pro.

## Open and run

Open [AIcademyVision.xcodeproj](AIcademyVision.xcodeproj), select the shared **AIcademyVision** scheme, choose an Apple Vision Pro simulator, and run. The project was built using Xcode 27.0 with the visionOS 27.0 simulator runtime. Deployment targets visionOS 2.0 and later; minimum-version runtime testing is still outstanding.

The project is independent of the existing iOS project and workspace. Its bundle identifier is `com.waitedco.StudyAI.vision`, with prototype version `0.1`, build `1`. Swift source files directly under `App/` are included by the synchronized project group. The only package dependency is the local `../Packages/StudySpatialCore` library.

From the repository root:

```sh
xcodebuild \
  -project VisionCompanion/AIcademyVision.xcodeproj \
  -scheme AIcademyVision \
  -configuration Debug \
  -destination 'generic/platform=visionOS Simulator' \
  -derivedDataPath artifacts/vision-companion-local/DerivedData \
  CODE_SIGNING_ALLOWED=NO \
  build
```

Simulator signing is disabled. The device configuration names the existing development team for automatic signing, but device provisioning, signing, installation, and distribution have not been verified for this companion.

## Three spatial lessons

| Course | Experience | Existing study material |
| --- | --- | --- |
| AP Biology | **Chromosome shuffle:** follow an invented `2n = 4` organism before and after replication, meiosis I, and meiosis II; compare chromosome, chromatid, ploidy, and DNA counts per cell; flip one pair's orientation. Crossing over is explicitly omitted. | [Meiosis and genetic variation](../Backend/public-library/ap-biology-meiosis-genetic-variation.json) |
| AP Calculus AB | **Rate → amount:** move time from 0 to 3 minutes to connect `R(t) = 4 − 2t`, signed area, and the tank's amount `A(t) = 20 + 4t − t²`. The initial 20 liters stays part of the explanation. | [Accumulation and definite integrals](../Backend/public-library/ap-calculus-ab-accumulation-definite-integrals.json) |
| AP U.S. History | **Rights in motion:** compare six selected civil-rights milestones from 1954–1968, distinguishing organizing, legal change, and remaining barriers. Timeline order does not imply direct causation. | [Civil rights and social change](../Backend/public-library/ap-us-history-civil-rights-social-change.json) |

Each experience includes concept checks, explanations, model limitations, and a link to its related public pack. Labels and on-desk controls supplement color and spatial selection.

These are three deliberately authored native scenes. The app **does not automatically turn every pack, uploaded image, or note into a 3D model**. Additional spatial lessons require their own content, geometry, controls, and accuracy review.

## Public library and practice

The library browser searches the shared collection by topic or course and offers **Refresh collection**. The same public guides, cards, and quizzes available to the iOS reader can be opened here; see the [public-library index](../Backend/public-library/README.md).

The reader includes a scrollable guide, flashcards with reveal and previous/next controls, and the full quiz supplied by a pack. Quizzes retain selected answers while navigating within the open reader, show explanations only after an answer, track progress and score, and allow a fresh attempt. There is no five-question cutoff.

The manifest and up to **20 most recently opened packs** can be cached on this Vision Pro. Cached editions must match the saved manifest. Connectivity failures may use an eligible saved copy; malformed responses, withdrawn or changed packs, and authorization errors do not silently fall back to old content. Saving can fail, so the UI reports cache failures rather than promising offline availability. The three built-in spatial lessons work without downloading a pack.

Quiz answers, card position, and practice progress are **session-only**: closing a pack resets them. They are not synced to the iPhone app or stored as an account history. This prototype has no sign-in, private notes, uploads, AI chat, subscriptions, or cloud progress synchronization.

## Architecture

- [`App/`](App/) contains SwiftUI windows, RealityKit scenes, lesson controls, the library store, and the study-pack reader.
- [`StudySpatialCore`](../Packages/StudySpatialCore/) contains the platform-independent lesson data and calculations, public-library DTO validation, anonymous HTTP client, and bounded disk cache.
- The HTTP client calls only the existing `publicStudyLibraryList` and `publicStudyPackGet` read endpoints. It does not contain the Firebase SDK, use account tokens, write to Firestore, or invoke an AI model.
- Opening and refreshing use cancellation and request identity checks to prevent an old request from presenting or overwriting a newer result.

The 3D views use Apple's [RealityView](https://developer.apple.com/documentation/realitykit/realityview) API. The separate model window follows the SwiftUI volumetric-window approach described in [Creating 3D models as movable windows](https://developer.apple.com/documentation/visionos/creating-a-volumetric-window-in-visionos). It opens beside the study desk rather than replacing the desk with an immersive environment.

## Checks and reproducible review states

Run the shared-core suite from the repository root:

```sh
xcrun swift test --package-path Packages/StudySpatialCore
```

Run the library-store reliability harness:

```sh
bash VisionCompanion/Tests/run-store-checks.sh
```

The second command checks the in-app library store using a temporary macOS harness and makes no network requests. The 8 checks cover overlapping requests, cancellation, refresh invalidation, eligible offline fallback and denied-content eviction, manifest regression/reset handling, detail validation, and the 20-pack recency bound. The 15 core tests cover lesson mathematics and biological counts, timeline structure, all repository pack fixtures, wire limits, malformed responses, cache validation, and public-client behavior.

For repeatable simulator screenshots, add arguments under **Edit Scheme → Run → Arguments Passed On Launch**. Each is a single argument:

| Argument | Result |
| --- | --- |
| `--lesson=biology`, `--lesson=calculus`, or `--lesson=history` | Select the initial subject. |
| `--stage=divisionTwo` | Start Biology after meiosis II. |
| `--time=3` | Start Calculus at three minutes; values are constrained to the model's valid interval. |
| `--volume=true` or `--volume=false` | Open the separate model automatically, or leave it closed initially. |
| `--pack=true` | Open the chosen lesson's related public pack when available. |
| `--screen=library` | Start at the public-library browser. |

For example, use `--lesson=calculus --time=3 --volume=true` to review the negative-rate, positive-net-change state. These preview arguments are compiled behind `DEBUG` and are **ignored by Release builds**. A Debug preview launch can perform the normal anonymous library reads; it does not publish content.

The available remote UI automation could not expose visionOS controls for a complete interaction run. Simulator builds, model/store checks, and inspection of rendered states therefore remain distinct evidence. Physical headset review is still needed for gaze and pinch interaction, model size and depth, window placement, readability, accessibility, and comfort.

Local evidence is in [`artifacts/vision-companion-2026-10-16/`](../artifacts/vision-companion-2026-10-16/), including screenshots, test logs, and `verification.json`. Visual review caught and corrected scene-depth clipping, a model drawing through the pack sheet, dim materials, and a truncated comparison heading. Source review corrected duplicate volume openings using a fixed presentation value and reset scrolling when moving between practice items. Full card/quiz navigation and repeated window actions still need interactive headset review.

## Release work remains

Publishing another JSON study pack can update the collection already understood by released readers. Adding a visionOS companion is different: it introduces a new native executable and platform-specific behavior, so users need a signed visionOS build distributed through TestFlight or an App Store release. Updating the database alone cannot install this app on Vision Pro.

Before distribution, finish headset and minimum-supported-version validation, complete interaction and accessibility checks, create final visionOS app-icon assets and store materials, and verify the companion's signing and App Store Connect distribution setup. This prototype has an accent-color asset but no final app icon or visionOS store listing, and it has not been submitted for review.
