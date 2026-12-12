//
//  The rotation window as the app reads it: the order inside it is the one
//  thing a session does not show, and the short workout is built on it. Port
//  of RotationWindowTests.swift.
//

package com.dredfit.core

import kotlin.test.Test
import kotlin.test.assertEquals

class RotationWindowTest {

    /** The window and the pull slot ARE the session, over two whole periods. */
    @Test
    fun theWindowIsTheSessionWithoutItsPull() {
        for (hasBar in listOf(false, true)) for (counter in 0 until 16) {
            val state = EngineState.initial.also { it.counter = counter; it.hasBar = hasBar }
            val trained = Engine.generateSession(state).exercises.map { it.pattern }
            val window = Engine.rotationWindow(counter)
            assertEquals(5, window.size)
            assertEquals(trained.filter { it !in Pattern.pullSide }.toSet(), window.toSet(),
                         "counter $counter, bar $hasBar")
        }
    }

    /** Written out, not computed: the two tests around this one read the order
     *  back from the window itself, so a window rolled by one or turned round
     *  passes them both. Eight rotating movements, a step of three. */
    @Test
    fun theWindowOpensWhereTheRotationHasGot() {
        val anchors = listOf(Pattern.squat, Pattern.pushV, Pattern.coreRot, Pattern.pushH,
                             Pattern.lunge, Pattern.calf, Pattern.hinge, Pattern.coreAntiExt)
        for ((counter, anchor) in anchors.withIndex()) {
            assertEquals(anchor, Engine.rotationWindow(counter).first(), "counter $counter")
        }
        assertEquals(listOf(Pattern.squat, Pattern.pushH, Pattern.hinge, Pattern.pushV, Pattern.lunge),
                     Engine.rotationWindow(0))
    }

    /** What nobody starving on short workouts rests on: the first of the
     *  window visits every rotating movement within any eight sessions. */
    @Test
    fun everyRotatingPatternOpensTheWindowWithinAnyEight() {
        for (start in 0 until 16) {
            val anchors = (start until start + 8).map { Engine.rotationWindow(it).first() }
            assertEquals((Pattern.ordered - Pattern.pull).toSet(), anchors.toSet(), "from counter $start")
        }
    }

    /** The counter comes off disk, and the product behind the window would
     *  overflow near the ends of `Int` — into a negative index here, where
     *  Swift traps. */
    @Test
    fun aHostileCounterDoesNotTrap() {
        for (counter in listOf(Int.MIN_VALUE, -1, Int.MAX_VALUE)) {
            assertEquals(5, Engine.rotationWindow(counter).toSet().size)
        }
        assertEquals(Engine.rotationWindow(0), Engine.rotationWindow(-1))
        // The one that tells a clamp from a nonnegative modulo: the top end
        // is the last counter the engine itself can hold.
        assertEquals(Engine.rotationWindow(EngineConfig.countMax), Engine.rotationWindow(Int.MAX_VALUE))
    }
}
