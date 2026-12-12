//
//  The rotation window as the app reads it: the order inside it is the one
//  thing a session does not show, and the short workout is built on it.
//

import XCTest
@testable import DredfitCore

private typealias Pattern = DredfitCore.Pattern

final class RotationWindowTests: XCTestCase {

    /// The window and the pull slot ARE the session, over two whole periods.
    func testTheWindowIsTheSessionWithoutItsPull() {
        for hasBar in [false, true] {
            for counter in 0..<16 {
                var state = EngineState.initial
                state.counter = counter
                state.hasBar = hasBar
                let trained = Engine.generateSession(state).exercises.map(\.pattern)
                let window = Engine.rotationWindow(counter: counter)
                XCTAssertEqual(window.count, 5)
                XCTAssertEqual(Set(window), Set(trained.filter { !Pattern.pullSide.contains($0) }),
                               "counter \(counter), bar \(hasBar)")
            }
        }
    }

    /// Written out, not computed: the two tests around this one read the order
    /// back from the window itself, so a window rolled by one or turned round
    /// passes them both. Eight rotating movements, a step of three.
    func testTheWindowOpensWhereTheRotationHasGot() {
        let anchors: [Pattern] = [.squat, .pushV, .coreRot, .pushH, .lunge, .calf, .hinge, .coreAntiExt]
        for (counter, anchor) in anchors.enumerated() {
            XCTAssertEqual(Engine.rotationWindow(counter: counter).first, anchor, "counter \(counter)")
        }
        XCTAssertEqual(Engine.rotationWindow(counter: 0), [.squat, .pushH, .hinge, .pushV, .lunge])
    }

    /// What nobody starving on short workouts rests on: the first of the
    /// window visits every rotating movement within any eight sessions.
    func testEveryRotatingPatternOpensTheWindowWithinAnyEight() {
        for start in 0..<16 {
            let anchors = (start..<(start + 8)).compactMap { Engine.rotationWindow(counter: $0).first }
            XCTAssertEqual(Set(anchors), Set(Pattern.ordered.filter { $0 != .pull }), "from counter \(start)")
        }
    }

    /// The counter comes off disk, and the product behind the window would
    /// trap near the ends of `Int`.
    func testAHostileCounterDoesNotTrap() {
        for counter in [Int.min, -1, Int.max] {
            XCTAssertEqual(Set(Engine.rotationWindow(counter: counter)).count, 5)
        }
        XCTAssertEqual(Engine.rotationWindow(counter: -1), Engine.rotationWindow(counter: 0))
    }
}
