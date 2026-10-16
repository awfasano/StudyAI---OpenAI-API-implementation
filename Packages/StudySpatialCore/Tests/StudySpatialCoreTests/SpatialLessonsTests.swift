import XCTest
@testable import StudySpatialCore

final class SpatialLessonsTests: XCTestCase {
    func testMeiosisCheckpointsPreserveDNAAfterReplication() {
        let stages = MeiosisStage.allCases
        XCTAssertEqual(stages.map(\.cellCount), [1, 1, 2, 4])
        XCTAssertEqual(stages.map(\.chromosomesPerCell), [4, 4, 2, 2])
        XCTAssertEqual(stages.map(\.chromatidsPerCell), [4, 8, 4, 2])
        XCTAssertEqual(stages.map(\.dnaContent), ["2C", "4C", "2C", "1C"])

        // After one replication, eight chromatid-sized DNA units are partitioned,
        // not copied again or destroyed during either normal division.
        for stage in stages.dropFirst() {
            XCTAssertEqual(stage.cellCount * stage.chromatidsPerCell, 8)
        }
        XCTAssertEqual(MeiosisStage.beforeReplication.ploidy, MeiosisStage.afterReplication.ploidy)
        XCTAssertEqual(MeiosisStage.divisionOne.ploidy, MeiosisStage.divisionTwo.ploidy)
        XCTAssertNotEqual(MeiosisStage.afterReplication.ploidy, MeiosisStage.divisionOne.ploidy)
    }

    func testTankModelMatchesWorkedExampleIncludingInitialAmount() {
        let times = [0.0, 1.0, 2.0, 3.0]
        XCTAssertEqual(times.map { CalculusLesson.rate(at: $0) }, [4, 2, 0, -2])
        XCTAssertEqual(times.map { CalculusLesson.amount(at: $0) }, [20, 23, 24, 23])
        XCTAssertEqual(times.map { CalculusLesson.netChange(at: $0) }, [0, 3, 4, 3])
        XCTAssertEqual(times.map { CalculusLesson.positiveArea(to: $0) }, [0, 3, 4, 4])
        XCTAssertEqual(times.map { CalculusLesson.negativeArea(to: $0) }, [0, 0, 0, -1])
    }

    func testRateIsDerivativeOfAmountAndSignedAreasSumToChange() {
        let step = 0.00001
        for time in stride(from: 0.05, through: 2.95, by: 0.05) {
            let slope = (CalculusLesson.amount(at: time + step) - CalculusLesson.amount(at: time - step)) / (2 * step)
            XCTAssertEqual(slope, CalculusLesson.rate(at: time), accuracy: 0.000001)
            XCTAssertEqual(
                CalculusLesson.positiveArea(to: time) + CalculusLesson.negativeArea(to: time),
                CalculusLesson.netChange(at: time), accuracy: 0.00000001
            )
            XCTAssertGreaterThanOrEqual(CalculusLesson.positiveArea(to: time), 0)
            XCTAssertLessThanOrEqual(CalculusLesson.negativeArea(to: time), 0)
            XCTAssertLessThanOrEqual(CalculusLesson.amount(at: time), 24)
        }
    }

    func testTimeBoundsKeepModelAndGeometryFinite() {
        XCTAssertEqual(CalculusLesson.boundedTime(-10), 0)
        XCTAssertEqual(CalculusLesson.boundedTime(100), 3)
        XCTAssertEqual(CalculusLesson.boundedTime(1.25), 1.25)
        XCTAssertEqual(CalculusLesson.boundedTime(.nan), 0)
        XCTAssertEqual(CalculusLesson.boundedTime(-.infinity), 0)
        XCTAssertEqual(CalculusLesson.boundedTime(.infinity), 3)
        for input in [-Double.infinity, -10, 0, 1.5, 3, 10, Double.infinity, Double.nan] {
            XCTAssertTrue(CalculusLesson.rate(at: input).isFinite)
            XCTAssertTrue(CalculusLesson.amount(at: input).isFinite)
            XCTAssertTrue(CalculusLesson.netChange(at: input).isFinite)
            XCTAssertTrue(CalculusLesson.positiveArea(to: input).isFinite)
            XCTAssertTrue(CalculusLesson.negativeArea(to: input).isFinite)
        }
    }

    func testTimelineOrderingDatesAndDuration() throws {
        let events = HistoryLesson.events
        XCTAssertEqual(events.count, 6)
        XCTAssertEqual(events.map(\.year), [1954, 1955, 1961, 1964, 1965, 1968])
        XCTAssertEqual(Set(events.map(\.id)).count, events.count)
        let boycott = try XCTUnwrap(events.first { $0.id == "montgomery-1955" })
        XCTAssertEqual(boycott.year, 1955)
        XCTAssertEqual(boycott.endYear, 1956)
        XCTAssertEqual(events.filter { $0.endYear != nil }.count, 1)
        for event in events {
            XCTAssertFalse(event.action.isEmpty)
            XCTAssertFalse(event.change.isEmpty)
            XCTAssertFalse(event.limitation.isEmpty)
            if let end = event.endYear { XCTAssertGreaterThanOrEqual(end, event.year) }
        }
    }

    func testLessonsLinkDistinctPacksAndUseValidPracticeKeys() {
        let lessons = SpatialLesson.allCases
        XCTAssertEqual(Set(lessons.map(\.sourcePackID)), [
            "ap-biology-meiosis-genetic-variation",
            "ap-calculus-ab-accumulation-definite-integrals",
            "ap-us-history-civil-rights-social-change"
        ])
        let checks = lessons.flatMap(\.checks)
        XCTAssertEqual(checks.count, 6)
        XCTAssertEqual(Set(checks.map(\.id)).count, 6)
        for lesson in lessons {
            XCTAssertEqual(lesson.checks.count, 2)
            XCTAssertFalse(lesson.modelNote.isEmpty)
            for check in lesson.checks {
                XCTAssertEqual(check.options.count, 4)
                XCTAssertEqual(Set(check.options).count, 4)
                XCTAssertTrue(check.options.indices.contains(check.correctOptionIndex))
                XCTAssertFalse(check.prompt.isEmpty)
                XCTAssertFalse(check.explanation.isEmpty)
            }
        }
        XCTAssertEqual(SpatialLesson.biology.checks.map(\.correctOptionIndex), [1, 3])
        XCTAssertEqual(SpatialLesson.calculus.checks.map(\.correctOptionIndex), [0, 2])
        XCTAssertEqual(SpatialLesson.history.checks.map(\.correctOptionIndex), [1, 3])
    }
}
