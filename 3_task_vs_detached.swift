import Foundation

/*
Exercise 3 – Task vs. Task.detached

A small shop. The boss works at the FRONT COUNTER and serves customers.
The front counter is the main actor. Customers are the UI.

The boss needs help, and can get it in two ways:

- `Task {}`          = an APPRENTICE.
  The apprentice copies the boss in 3 ways:
    1. Works at the SAME counter         (actor, e.g. the main actor)
    2. Works at the SAME speed           (priority)
    3. Wears the SAME name badge         (task-local values)

- `Task.detached {}` = a TEMP from an agency.
  Copies nothing. Works in the back room, normal speed, no badge.

Is `Task` unstructured or structured?
Can both stay after the boss leaves?

The ONLY difference?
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

// MARK: The Shop

enum Shop {
    /// The name badge. A task-local: it travels with the task.
    @TaskLocal static var badge = "no badge"
}

/// Who am I? Where do I work? How fast? Which badge?
func describe(_ who: String) {
    let place = Thread.isMainThread ? "front counter" : "back room"
    say("\(who.padding(toLength: 10, withPad: " ", startingAt: 0)) "
        + "\(place.padding(toLength: 14, withPad: " ", startingAt: 0)) "
        + "\(Task.currentPriority)  \(Shop.badge)")
}

/// Count every item on the shelves. ~300ms of hands work.
func stocktake() { _ = burn(4_000_000) }

/// The boss serves a customer every 50ms, 10 times.
/// Prints the longest a customer had to wait.
@MainActor
func serveCustomers() async {
    var last = ContinuousClock.now
    var worst = Duration.zero
    for _ in 0..<10 {
        try? await Task.sleep(for: .milliseconds(50))
        worst = max(worst, last.duration(to: .now))
        last = .now
    }
    say("Longest a customer waited: \(worst.formatted(.units(allowed: [.milliseconds])))")
}


// MARK: - 1. Who copies what?

@MainActor
func whoCopiesWhat() async {
    describe("Boss")

    let apprentice = Task {
        describe("Apprentice")   // same counter, same speed, same badge
    }
    let temp = Task.detached {
        describe("Temp")         // back room, normal speed, no badge
    }

    await apprentice.value
    await temp.value
}

// MARK: - 2. The apprentice does the stocktake — customers wait

@MainActor
func apprenticeStocktake() async {
    Task { stocktake() }         // at the FRONT COUNTER
    await serveCustomers()
    // Customers wait ~300ms. The apprentice blocks the counter.
    // In an app: the UI freezes.
}

// MARK: - 3. The temp does the stocktake — customers are happy

@MainActor
func tempStocktake() async {
    Task.detached { stocktake() }  // in the BACK ROOM
    await serveCustomers()
    // Customers wait ~50ms. The counter stays free.
    // But the temp has no badge. Logs and tracing lose the request ID.
}


// MARK: - 4. Best of both — the apprentice goes to the back room

/// `@concurrent` = "always run this in the background thread, no matter which actor calls it".
/// The caller keeps its badge and speed. Only the place changes.
@concurrent
func stocktakeInBackRoom() async {
    describe("Apprentice")
    stocktake()
}

@MainActor
func apprenticeInBackRoom() async {
    Task { await stocktakeInBackRoom() }
    await serveCustomers()
    // Customers wait ~50ms, AND the badge is kept.
    // This is the modern fix. You rarely need `Task.detached`.
}


// MARK: - Runner

@MainActor
func openTheShop() async {
    // say("--- 1. who copies what? ---")
    // await whoCopiesWhat()
    // say("--- 2. apprentice does stocktake ---")
    // await apprenticeStocktake()
    // say("--- 3. temp does stocktake ---")
    // await tempStocktake()
    // say("--- 4. apprentice in the back room ---")
    // await apprenticeInBackRoom()
}

// The boss: high priority, wearing a badge.
let boss = Task(priority: .high) {
    await Shop.$badge.withValue("badge: shop-7") {
        await openTheShop()
    }
}
await boss.value

// KEY points to remember:
//
// - Eventhough Task { } is a way to declare that I want parallel work
// it does not necessarily give me that. It depends on the context
// it was called in. Wrapping Task { } in @MainActor function thinking it
// is parallel is a common mistake.
//
// - Task.detached { } or @concurrent Task { } is a better way to write unstructured
// parallel work.
//
// Or...
//
// - We could do structured if you want to await for it.
