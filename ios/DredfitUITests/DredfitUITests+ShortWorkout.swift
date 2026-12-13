//
//  The short workout from its button to its rating, and the plan opened from
//  inside a workout. Both are about what the flow shows of a session, so they
//  share the walks the other extensions use.
//

import XCTest

extension DredfitUITests {

    private func planRows(_ status: String) -> Int {
        app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@ AND label ENDSWITH %@",
                        AX.workoutPlanRowPrefix, ", \(status)")).count
    }

    /// Opens the plan, hands it to `read`, and closes it again.
    private func readPlan(opening: () -> Void, _ read: () -> Void) {
        opening()
        let done = app.buttons[AX.workoutPlanDone]
        XCTAssertTrue(done.waitForExistence(timeout: 5), "the plan did not open")
        read()
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5), "the plan did not close")
    }

    private func tapPlan() { coordinateTap(app.buttons[AX.workoutPlan]) }

    /// The bar carries no element of its own — VoiceOver has the button — so
    /// it is found from the line under it: 10 pt of gap, half of its 4.
    private func tapBar() {
        app.staticTexts[AX.timeLeft].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
            .withOffset(CGVector(dx: 0, dy: -12)).tap()
    }

    // MARK: - The short workout

    func testAShortWorkoutRunsThreeExercisesToTheRating() {
        seed("--uitest-fast")
        app.launch()
        XCTAssertTrue(app.buttons[AX.startShort].waitForExistence(timeout: 5),
                      "Today must offer the short version under Start")
        startWorkout(short: true)
        XCTAssertTrue(app.staticTexts["Short workout · 1 / 3"].waitForExistence(timeout: 5),
                      "the work screen must say which workout this is")
        readPlan(opening: tapPlan) {
            XCTAssertEqual(planRows("Now") + planRows("Ahead"), 3, "the plan of a short workout is its three")
            XCTAssertTrue(app.staticTexts[AX.workoutPlanOmitted].exists, "and one line about the others")
        }

        driver.completeWorkout(skipCooldown: true)
        XCTAssertEqual(app.staticTexts.matching(
            NSPredicate(format: "label ENDSWITH %@", ", skipped")).count, 3,
            "the rating must list the three left out as skipped")
        rate()
    }

    func testAShortWorkoutComesBackShortAfterTheAppDies() {
        let relaunch = relaunchOnAnInterruptedWorkout(short: true)
        XCTAssertTrue(relaunch.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "of 3")).firstMatch.exists,
            "the card must count the workout that was interrupted, not the session")
        XCTAssertFalse(relaunch.buttons[AX.startShort].exists,
                       "there is one question up already: continue, or not")
        relaunch.buttons[AX.resumeContinue].tap()
        let skipRest = relaunch.buttons[AX.skipRest]
        XCTAssertTrue(skipRest.waitForExistence(timeout: 5))
        WorkoutDriver(app: relaunch).coordinateTap(skipRest)
        XCTAssertTrue(relaunch.staticTexts["Short workout · 1 / 3"].waitForExistence(timeout: 5),
                      "continuing must not turn it into the full one")
    }

    // MARK: - The plan inside the workout

    /// By the button and by the bar, over a block and over the work.
    func testThePlanOpensFromTheWarmUpTheWorkAndTheRest() {
        app.launch()
        app.buttons[AX.startWorkout].tap()
        let begin = app.buttons[AX.warmupStart]
        XCTAssertTrue(begin.waitForExistence(timeout: 5))
        readPlan(opening: tapPlan) {
            XCTAssertEqual(planRows("Ahead"), 6, "nothing has started on the warm-up's offer")
            XCTAssertTrue(app.staticTexts[AX.workoutPlanTimeLeft].exists)
        }
        begin.tap()
        XCTAssertTrue(app.buttons[AX.skipWarmup].waitForExistence(timeout: 5))
        readPlan(opening: tapPlan) {
            XCTAssertEqual(planRows("Ahead"), 6, "the warm-up is not an exercise")
            XCTAssertTrue(app.staticTexts[AX.workoutPlanTimeLeft].exists)
        }
        XCTAssertTrue(driver.skip(control: AX.skipWarmup))

        let done = app.buttons[AX.exerciseDone]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        readPlan(opening: tapBar, {
            XCTAssertEqual(planRows("Now"), 1)
            XCTAssertEqual(planRows("Ahead"), 5)
        })

        coordinateTap(done)
        XCTAssertTrue(app.buttons[AX.skipRest].waitForExistence(timeout: 5))
        readPlan(opening: tapPlan) {
            XCTAssertEqual(planRows("Now"), 1, "between its sets an exercise is still the one under way")
        }
        XCTAssertTrue(app.buttons[AX.skipRest].exists, "and the rest is where it was")
    }

    /// Not while a hold is under way, by the button or by the bar: the sheet
    /// would cover a clock that is on the person, as the technique sheet
    /// would, and the technique button is gone for the same reason. The hold
    /// is the corridor's longest, so the taps land well inside it.
    func testThePlanStandsDownWhileAHoldIsUnderWay() {
        launchIntoSession2AndReachPlank("--uitest-hold-long")
        let plan = app.buttons[AX.workoutPlan]
        XCTAssertTrue(plan.isEnabled, "the premise: before the hold the plan is offered")
        coordinateTap(app.buttons[AX.holdStartExercise])
        XCTAssertTrue(app.buttons[AX.holdStop].waitForExistence(timeout: 12),
                      "the count-in never handed over to the hold")
        XCTAssertFalse(plan.isEnabled, "the button stands down with the technique one")
        tapPlan()
        tapBar()
        XCTAssertFalse(app.buttons[AX.workoutPlanDone].waitForExistence(timeout: 2),
                       "the plan opened over a running hold")
        XCTAssertTrue(app.buttons[AX.holdStop].exists, "and the hold runs on")
    }

    // MARK: - The largest text size

    /// At the accessibility text sizes the work screen came out taller than
    /// the phone and was centred on it, so the header — Exit and Plan — went
    /// up under the status bar and then past the top edge, out of reach, and
    /// Done went down past the bottom. At the largest size the rest screen
    /// outgrows the phone as well.
    ///
    /// Frames, not `isHittable` or `.tap()`: inside the workout's cover those
    /// fail on the CI simulator (`WorkoutDriver.coordinateTap`).
    func testAtTheLargestTextSizeTheWorkScreenKeepsItsHeaderAndItsButton() {
        seed("-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL")
        app.launch()
        startWorkout(short: true)
        let done = app.buttons[AX.exerciseDone]
        XCTAssertTrue(done.waitForExistence(timeout: 5), "the work screen did not open")
        let exit = app.buttons[AX.workoutExit], plan = app.buttons[AX.workoutPlan]
        // A null frame has an infinite origin, and "at or below 0" would pass on it.
        XCTAssertTrue(driver.settled(exit) && driver.settled(plan), "the header must have finished laying out")
        let headerTop = exit.frame.minY
        XCTAssertGreaterThanOrEqual(min(headerTop, plan.frame.minY), 0, "Exit and Plan must stay on the screen")

        scrollUp(toReach: done)
        XCTAssertLessThanOrEqual(done.frame.maxY, app.frame.maxY, "Done must be within reach by scrolling")
        XCTAssertEqual(exit.frame.minY, headerTop, accuracy: 1, "the header does not scroll with the screen")
        coordinateTap(done)
        XCTAssertTrue(app.buttons[AX.skipRest].waitForExistence(timeout: 5), "Done must log the set")
        XCTAssertEqual(exit.frame.minY, headerTop, accuracy: 1,
                       "the rest screen keeps the header where the work screen has it")
    }

    /// A screen that moves on in place kept the scroll the last one was left
    /// at, and the controls that move it on are at the bottom: a skip opened
    /// the next set or exercise with its name above the header, and a hold
    /// started from the bottom of its intro ran with its name up there — on a
    /// smaller phone its count too — while the person was on the floor.
    func testAtTheLargestTextSizeAScreenThatMovesOnOpensAtItsTop() {
        app.seedLaunchArguments("--uitest-session2", "--uitest-hold-long", "-UIPreferredContentSizeCategoryName",
                                "UICTContentSizeCategoryAccessibilityXXXL")
        app.launch()
        startWorkout()
        let header = app.staticTexts[AX.timeLeft], name = app.staticTexts[AX.exerciseName]
        let start = app.buttons[AX.holdStartExercise]
        XCTAssertTrue(app.buttons[AX.exerciseSkip].waitForExistence(timeout: 10), "the work screen did not open")
        // The premise each time: the control is reached by scrolling the name away.
        func reachFromTheBottom(_ control: XCUIElement) {
            scrollUp(toReach: control)
            XCTAssertLessThan(name.frame.minY, header.frame.maxY, "the premise: the control is past the name")
        }

        reachFromTheBottom(app.buttons[AX.exerciseSkipSet])
        XCTAssertTrue(driver.skip(control: AX.exerciseSkipSet), "the set skip never asked its question")
        let secondSet = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "set 2 of")).firstMatch
        XCTAssertTrue(secondSet.exists, "the premise: a set skip stays on the exercise")
        XCTAssertGreaterThanOrEqual(name.frame.minY, header.frame.maxY, "the next set must open with the name in view")
        for _ in 0..<6 where !start.exists {
            reachFromTheBottom(app.buttons[AX.exerciseSkip])
            XCTAssertTrue(driver.skip(control: AX.exerciseSkip), "the exercise skip never asked its question")
            XCTAssertGreaterThanOrEqual(name.frame.minY, header.frame.maxY,
                                        "the next exercise must open with its name under the header")
        }
        XCTAssertTrue(start.exists, "the walk never reached a hold")
        reachFromTheBottom(start)
        coordinateTap(start)
        XCTAssertTrue(app.buttons[AX.holdStop].waitForExistence(timeout: 12), "the count-in never handed over")
        XCTAssertGreaterThanOrEqual(name.frame.minY, header.frame.maxY,
                                    "the hold must run with its name and its count under the header")
    }

    /// Swipes until the element's bottom is on the screen, at most three times.
    private func scrollUp(toReach element: XCUIElement) {
        for _ in 0..<3 where element.frame.maxY > app.frame.maxY { app.swipeUp() }
    }
}
