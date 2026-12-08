import Foundation

/*
Exercise 5 – Actor reentrancy

A bakery with ONE cashier. The cashier is an actor.

- The cashier serves one customer at a time.
  So the money never gets mixed up. (An actor stops data races.)

- But when the cashier WAITS for the oven (`await`), the cashier does not
  stand still. The cashier serves the next customer.
  This is REENTRANCY: at every `await`, the door opens for the next caller.

The bug: 5 customers want the same cake. Each one finds the shelf empty.
Each one orders a new cake. The oven bakes 5 cakes. We needed 1.

The fix: write "chocolate: in the oven" on the whiteboard BEFORE you wait.
The next customer reads the board and waits for the SAME cake.
*/

// MARK: Setup

let start = ContinuousClock.now

func say(_ msg: String) {
    let d = start.duration(to: .now)
    let ms = Int(Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15)
    print(String(format: "%5dms  %@", ms, msg))
}


// MARK: - 1. The naive bakery — bakes 5 cakes

actor NaiveBakery {
    private var shelf: [String: String] = [:]
    private(set) var cakesBaked = 0

    func buy(_ cake: String, customer: Int) async -> String {
        if let ready = shelf[cake] {                    // 1. check the shelf
            return ready
        }
        say("Customer \(customer): shelf empty. Bake a new one.")
        let fresh = await bake(cake)                    // 2. wait for the oven
                                                        //    <-- THE DOOR OPENS HERE.
                                                        //    The next customer walks in,
                                                        //    and the shelf is still empty.
        shelf[cake] = fresh                             // 3. put it on the shelf
        return fresh
    }

    private func bake(_ cake: String) async -> String {
        cakesBaked += 1
        say("  oven: baking \(cake) #\(cakesBaked)")
        try? await Task.sleep(for: .milliseconds(300))
        return "\(cake) cake"
    }
}

func naiveRush() async {
    let bakery = NaiveBakery()
    await withTaskGroup(of: Void.self) { g in
        for customer in 1...5 {
            g.addTask {
                _ = await bakery.buy("chocolate", customer: customer)
            }
        }
    }
    say("Cakes baked: \(await bakery.cakesBaked) for 5 customers.")
}

// say("--- 1. naive bakery ---")
// await naiveRush()


// MARK: - 2. The smart bakery — bakes 1 cake

actor SmartBakery {
    private var oven: [String: Task<String, Never>] = [:] // whiteboard
    private(set) var cakesBaked = 0

    func buy(_ cake: String, customer: Int) async -> String {
        if let baking = oven[cake] {                    // 1. read the board
            say("Customer \(customer): already in the oven. I will wait.")
            return await baking.value                   //    wait for the SAME cake
        }
        say("Customer \(customer): nothing in the oven. Start baking.")
        let baking = Task { await bake(cake) }          // 2. start baking
        oven[cake] = baking                             // 3. write on the board
                                                        //    BEFORE any `await`.
        return await baking.value                       // 4. NOW wait. The door opens,
                                                        //    but the board is already written.
    }

    private func bake(_ cake: String) async -> String {
        cakesBaked += 1
        say("  oven: baking \(cake) #\(cakesBaked)")
        try? await Task.sleep(for: .milliseconds(300))
        return "\(cake) cake"
    }
}

func smartRush() async {
    let bakery = SmartBakery()
    await withTaskGroup(of: Void.self) { g in
        for customer in 1...5 {
            g.addTask { _ = await bakery.buy("chocolate", customer: customer) }
        }
    }
    say("Cakes baked: \(await bakery.cakesBaked) for 5 customers.")
}


// MARK: - Runner
say("--- 2. smart bakery ---")
await smartRush()
