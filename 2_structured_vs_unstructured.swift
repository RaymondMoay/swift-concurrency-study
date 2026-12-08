import Foundation

/*
Exercise 2 – Structured vs. Unstructured

A parent takes the kids to the mall.

- STRUCTURED   (`async let`, TaskGroup)
  The kid HOLDS YOUR HAND. You cannot leave the mall without them.

- UNSTRUCTURED (`Task {}`)
  You send the kid on an ERRAND with a phone. You can leave without them.
  The phone is the `Task` handle. Lose it, and you cannot call them back.

The one rule: can the kid still be out AFTER the parent leaves (the `}`)?
  No  -> structured.
  Yes -> unstructured.

Everything else follows from that rule:
  1. Waiting  — do you wait for the kid?
  2. Leaving  — when you leave early, does the kid come too?
  3. Bad news — if the kid has a problem, do you hear about it?
*/

// MARK: Setup

let start = ContinuousClock.now

func say(_ msg: String) {
    let d = start.duration(to: .now)
    let ms = Int(Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15)
    print(String(format: "%5dms  %@", ms, msg))
}

// MARK: The Mall

/// A kid goes shopping. Takes 300ms. Comes home early if called back.
func shop(_ kid: String) async {
    do {
        try await Task.sleep(for: .milliseconds(300))
        say("\(kid): bought ice cream")
    } catch {
        say("\(kid): called back, came home with nothing")
    }
}

// MARK: Examples

func holdingHands() async {
    async let amy: Void = shop("Amy")
    async let ben: Void = shop("Ben")
    _ = await (amy, ben) // wait for both
    say("Parent: everyone is back. Going home.")
}

// say("--- 1. holding hands ---")
// await holdingHands()

func sendOnErrand() async {
    Task { await shop("Cal") }          // Cal goes off alone
    say("Parent: going home.")
}

// say("--- 2. the errand ---")
// await sendOnErrand()
// try? await Task.sleep(for: .milliseconds(400))   // wait, so we can see Cal

func leaveEarly() async {
    let trip = Task {
        async let amy: Void = shop("Amy")
        Task { await shop("Cal") }
        await amy
    }

    try? await Task.sleep(for: .milliseconds(100))
    say("Parent: emergency! Everyone home!")
    trip.cancel()
    await trip.value

    // Amy comes home at once.
    // Cal keeps shopping. Nobody can reach him.
    // To call Cal back, you need his phone:
    //     let cal = Task { ... }  ...  cal.cancel()
}

// say("--- 3. leaving early ---")
// await leaveEarly()
// try? await Task.sleep(for: .milliseconds(400))   // wait, so we can see Cal
