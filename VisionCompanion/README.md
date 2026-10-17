# Anatomy Space — visionOS prototype

The October 17 pivot turns the active visionOS app into **Anatomy Space**, a working title for an introductory anatomy explorer. It is a local prototype, version **0.2 (1)**. The existing iPhone app and its published content are unchanged.

## What is implemented

- Twelve selectable structures across five systems: brain; trachea and both lungs; heart; liver, stomach, small and large intestines; both kidneys and bladder.
- A native SwiftUI study desk and a separate movable RealityKit volume. Filter by system, select an organ by its model or ordinary picker, rotate front/back, toggle labels, or isolate a structure.
- Original explanations of location, function, connections, and a memorable fact, linked to the relevant OpenStax Anatomy & Physiology 2e sections.
- Fifteen multiple-choice checks with explanations and links back to the relevant model.
- Device-local practice that saves answers and position, restores after relaunch, and creates a frozen review round from previously missed questions. A later correct retry removes a question from the missed list. Starting a new round resets that attempt and retains the latest results.
- All content, geometry, and practice work offline. The anatomy flow makes no backend or AI calls.

## Scope and model accuracy

The current audience assumption is high-school and introductory anatomy students. This is a stylized teaching model, not a complete anatomical atlas. Procedural geometry intentionally simplifies surfaces and proportions. Twelve selected structures do not represent the full nervous, cardiovascular, digestive, respiratory, or urinary systems; most vessels, ducts, nerves, and small structures are omitted. The kidneys sit behind the abdomen and are easier to inspect in back view or in isolation.

Anatomical left and right refer to the represented person's own sides. In front view, their left appears on the viewer's right. Labels, ordinary controls, and textual descriptions supplement color and spatial selection. Detailed licensed anatomical meshes, further systems, and specialist-level curriculum require a separate content and accuracy pass.

The content sources are recorded in [`AnatomyCatalog.swift`](../Packages/StudySpatialCore/Sources/StudySpatialCore/AnatomyCatalog.swift), and can also be opened from the app. No textbook figures or external 3D assets are bundled.

## Open and run

Open [`AIcademyVision.xcodeproj`](AIcademyVision.xcodeproj), select **AIcademyVision**, choose an Apple Vision Pro simulator, and run. The retained technical project and bundle names avoid disrupting the existing local setup; the displayed app name is Anatomy Space. Bundle ID: `com.waitedco.StudyAI.vision`.

The deployment target is visionOS 2.0. The development environment uses Xcode 27 and the visionOS 27 simulator. Older-runtime and physical-headset validation remain outstanding. Device signing and distribution have not been exercised.

From the repository root:

```sh
xcodebuild -project VisionCompanion/AIcademyVision.xcodeproj \
  -scheme AIcademyVision -configuration Debug \
  -destination 'generic/platform=visionOS Simulator' \
  -derivedDataPath artifacts/anatomy-local/DerivedData \
  CODE_SIGNING_ALLOWED=NO build
xcrun swift test --package-path Packages/StudySpatialCore
bash VisionCompanion/Tests/run-anatomy-checks.sh
```

The state harness compiles the real app state and core library on macOS. It tests filtering, isolation, navigation, repeat answers, saved positions, corrupt/obsolete content, and weak-spot correction without network requests. Automated checks do not substitute for hand/gaze, comfort, accessibility, and complete native interaction testing.

October 17 verification: Debug and Release simulator builds passed; all 20 core tests (including five new anatomy checks) and 12 anatomy state checks passed. Main explorer, floating model, urinary back view, and practice screens were inspected in the visionOS 27 simulator. Evidence is in [`artifacts/anatomy-pivot-2026-10-17/`](../artifacts/anatomy-pivot-2026-10-17/). Screenshots use Debug launch state selection; they do not establish a completed gesture or native button-interaction test. Persisted-answer behavior was exercised through the real state implementation in the host harness.

Debug-only launch arguments support reproducible visual review:

| Argument | Initial state |
| --- | --- |
| `--part=heart` | Select a structure by its catalog case name. |
| `--system=urinary` | Filter to a system. |
| `--rotation=180` | Rotate to the back view. |
| `--isolate=true` | Show the selected structure alone. |
| `--volume=true` / `--volume=false` | Open or close the model volume. |
| `--screen=practice` | Show the saved practice round. |

These arguments are ignored by Release builds. They do not answer quiz questions or fabricate progress.

## Architecture and preservation

`AnatomyDeskView`, `AnatomySceneView`, and `AnatomyState` implement the active anatomy app. The Foundation-only `StudySpatialCore` package supplies the anatomy catalog and retains the earlier public-library and AP lesson code. Practice uses a versioned local UserDefaults record; question text, option order, and answer keys are checked before restoring prior answers.

The earlier AP companion source remains in Git at tag `vision-companion-prototype-2026-10-16`; its original documentation is preserved in [the October 16 prototype record](AP_PROTOTYPE_2026_10_16.md). Legacy AP views remain source-only and are not reachable from the anatomy root. The anatomy root does not create or refresh the public-library store.

## Before distribution

This prototype is not submitted to Apple. Next release work includes physical Vision Pro and minimum-version testing, final app icons and naming, model/content review, complete interaction and accessibility checks, signing, and App Store Connect setup. Account sync, AI chat, and medical education accreditation are not implemented or claimed.
