import Foundation

// MARK: SETUP

let start = ContinuousClock.now

func ms() -> Int {
    let d = start.duration(to: .now)
    return Int(Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15)
}

@inline(never) func burn() -> Double {
    var acc = 0.0
    for i in 1...2_000_000 {
        acc += (Double(i) * 1.0000001).squareRoot()
    }
    return acc
}

// ~300ms of pure CPU work, never pauses.
// Chef does the work.
func chopOnion() {
    _ = burn()
}

// Waiting work. 300ms.
// Chef is free here and can do something while it boils.
func boilPasta() async {
    try? await Task.sleep(for: .milliseconds(300))
}

func cook(_ label: String, _ dish: () async -> Void) async {
    let t0 = ms()
    await dish()
    print("\(label.padding(toLength: 20, withPad: " ", startingAt: 0)) \(ms() - t0)ms")
}

// MARK: Dumb kitchen

func dumbKitchen() async {
    await boilPasta()
    chopOnion()
}

await cook("dumb kitchen", dumbKitchen)

// MARK: Smart Kitchen

func smartKitchen() async {
    async let pasta: Void = boilPasta()
    chopOnion()
    await pasta
}

await cook("smart kitchen:", smartKitchen)

// MARK: Four Chefs

func fourChefs() async {
    async let a: Void = chopOnion()
    async let b: Void = chopOnion()
    async let c: Void = chopOnion()
    async let d: Void = chopOnion()
    _ = await (a, b, c, d)
}

await cook("four chefs", fourChefs)

// MARK: Actors

actor CuttingBoard {
    func chop() {
        chopOnion()
    }
}

let chefs = ProcessInfo.processInfo.activeProcessorCount // assuming we have 10 cores = 10 threads = 10 chefs

func oneBoard() async {
    let board = CuttingBoard()
    await withTaskGroup(of: Void.self) { g in
        for _ in 0..<chefs {
            g.addTask {
                await board.chop()
            }
        }
    }
}

await cook("one board for all chefs", oneBoard)

// MARK: We have 1 board for each chef, but we need 3*chef onions!

func oneBoardPerChef() async {
    await withTaskGroup(of: Void.self) { g in
        for _ in 0..<chefs {
            g.addTask {
                chopOnion()
            }
        }
    }
}

await cook("one board per chef", oneBoardPerChef)

// MARK: We need 100 pasta, and we have 100 pots!

func dinnerRushPots() async {
    await withTaskGroup(of: Void.self) { g in
        for _ in 0..<100 {
            g.addTask {
                await boilPasta()
            }
        }
    }
}

await cook("100 pasta 100 pots", dinnerRushPots)
