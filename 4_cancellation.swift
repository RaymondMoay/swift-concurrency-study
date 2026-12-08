import Foundation

/*
Exercise 4 – Cancellation

A farmer has a helper. The helper is a Task.
To say "stop", the farmer raises a RED FLAG. That is `cancel()`.

The red flag does NOT stop the helper. It does only 2 things:
  1. The flag is up.          -> `Task.isCancelled` becomes true.
  2. Any nap ends at once.    -> `Task.sleep` throws `CancellationError`.

The helper must LOOK UP at the flag. Nobody forces them to.
This is called "cooperative" cancellation.

  Part 1 – Headphones on:   never looks up. Works to the end.
  Part 2 – Picking apples:  looks up, stops, KEEPS the apples.  (isCancelled)
  Part 3 – Baking a pie:    looks up, stops, THROWS it away.    (checkCancellation)
  Part 4 – Earplugs:        `try?` blocks the nap alarm. Never stops.
*/

// MARK: Setup

let start = ContinuousClock.now

func say(_ msg: String) {
    let d = start.duration(to: .now)
    let ms = Int(Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15)
    print(String(format: "%5dms  %@", ms, msg))
}

@inline(never) func burn(_ n: Int) -> Double {
    var acc = 0.0
    for i in 1...n { acc += (Double(i) * 1.0000001).squareRoot() }
    return acc
}

/// One piece of hands work. ~100ms. Never pauses, never looks up.
func work() { _ = burn(1_300_000) }

// MARK: The Farm

/// Start the helper on a job. After 250ms, raise the red flag.
/// Then print what the helper hands back.
func raiseFlagAfter250ms(_ job: @escaping @Sendable () async throws -> String) async {
    let helper = Task { try await job() }
    try? await Task.sleep(for: .milliseconds(250))
    say("Farmer: RED FLAG UP!")
    helper.cancel()
    do {
        say("Helper: \(try await helper.value)")
    } catch {
        say("Helper: threw \(error). Hands back nothing.")
    }
}

// MARK: - 1. Headphones on — never looks up

func digHoles() -> String {
    for hole in 1...10 {
        work()                                   // no check. No `await`.
        say("  dug hole \(hole)")
    }
    return "dug all 10 holes. Never saw the flag."
    // A loop with no `await` and no check CANNOT be stopped.
    // Only your own check can stop it.
}

say("--- 1. headphones on ---")
await raiseFlagAfter250ms { digHoles() }

// MARK: - 2. Picking apples — stop and KEEP what you have

func pickApples() -> String {
    var basket = 0
    for _ in 1...10 {
        if Task.isCancelled { break }            // look up at the flag
        work()
        basket += 1
        say("  picked apple \(basket)")
    }
    return "stopped. Here are \(basket) apples."
    // 3 apples are still useful. Partial work has value.
    // Use this for UI: show what loaded so far.
}

// say("--- 2. picking apples ---")
// await raiseFlagAfter250ms { pickApples() }

// MARK: - 3. Baking a pie — stop and THROW it away

func bakePie() throws -> String {
    for step in ["mix", "roll", "fill", "bake", "cool"] {
        try Task.checkCancellation()             // look up. Flag up? THROW.
        work()
        say("  pie: \(step)")
    }
    return "pie is ready."
    // Half a pie is useless. Throw, so the caller knows it is NOT done.
    // Use this as the default: callers cannot mistake half for whole.
}

say("--- 3. baking a pie ---")
await raiseFlagAfter250ms { try bakePie() }


// MARK: - 4. Earplugs — `try?` blocks the alarm

func takeNaps() async -> String {
    var naps = 0
    for _ in 1...8 {                             // capped at 8 so the demo ends.
        try? await Task.sleep(for: .milliseconds(100))   // <-- earplugs
        naps += 1
        say("  nap \(naps) over")
    }
    return "took \(naps) naps. Ignored the flag."
    // After the flag: every nap throws AT ONCE. `try?` eats the alarm.
    // So the naps take 0ms, and the helper loops at full speed.
    // With `while true`, this never stops.
    //
    // Fix: drop the `?`.  `try await Task.sleep(...)`
    // The alarm then throws out of the loop.
}

// say("--- 4. earplugs ---")
// await raiseFlagAfter250ms { await takeNaps() }
