import Foundation
import NotesCore

// Plays whole note-taking lives on the app's real core: write, save, quit, reopen, back up, restore, move, install again.
// After every trip, everything must be as it was written. See README.md.
//
//     tools/roundtrip.sh                     1,000 sessions
//     tools/roundtrip.sh --seed 42           one session again, with every step
//     tools/roundtrip.sh --play "newNote write quit write backUp olderIPad write backUp"      these steps, in 200 variations
//     --sessions 200   --steps 80   --first 0   --folders (real files instead of memory)

func option(_ name: String) -> Int? { CommandLine.arguments.firstIndex(of: "--" + name).flatMap { i in i + 1 < CommandLine.arguments.count ? Int(CommandLine.arguments[i + 1]) : nil } }
let steps = option("steps") ?? 60, only = option("seed"), first = only ?? option("first") ?? 0, sessions = only == nil ? option("sessions") ?? (CommandLine.arguments.contains("--play") ? 200 : 1000) : 1
let play = CommandLine.arguments.firstIndex(of: "--play").map { i in CommandLine.arguments.dropFirst(i + 1).prefix(1).flatMap { $0.split(separator: " ") }.map { w in Do(rawValue: String(w)) ?? { fatalError("There is no step called \(w). The steps: \(Do.allCases.map(\.rawValue).joined(separator: " "))") }() } }
/// Ways to lose notes that chance alone seldom finds. One session in eight starts with one of them.
let known: [[Do]] = [
    [.newNote, .write, .quit, .write, .backUp, .olderIPad, .write, .backUp],
    [.newNote, .folder, .moveNote, .star, .cutIntoFolder, .outOfFolder],
    [.folder, .newNote, .intoFolder, .removeFolder, .outOfFolder],
    [.newNote, .newNote, .intoFolder, .trashNote, .outOfFolder, .intoFolder, .deleteNote, .outOfFolder, .putNoteBack, .intoFolder],
]
func script(_ seed: Int) -> [Act] {
    var r = Dice(state: UInt64(seed))
    if let play { return play.map { Act(kind: $0, seed: r.next()) } }
    let random = Act.list(steps, seed: UInt64(seed))
    return seed % 8 == 7 ? known[seed / 8 % known.count].map { Act(kind: $0, seed: r.next()) } + random.dropLast(min(20, steps / 3)) : random
}
let usesFolders = CommandLine.arguments.contains("--folders"), scratch = FileManager.default.temporaryDirectory.appendingPathComponent("roundtrip-\(UUID().uuidString)")


/// Shows at once, also when it goes to a file.
func say(_ s: String) { FileHandle.standardOutput.write(Data((s + "\n").utf8)) }

struct Outcome: Sendable { var seed: Int, trips: [Do: Int], failed: (at: Int, why: String)? }

@MainActor func play(_ acts: [Act], seed: Int, tells: Bool = false) async -> Outcome {
    let room = scratch.appendingPathComponent(UUID().uuidString)
    defer { if usesFolders { try? FileManager.default.removeItem(at: room) } }
    let desk = await Desk {
        guard usesFolders else { return MemoryDrive() }
        let u = room.appendingPathComponent(UUID().uuidString)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return FolderDisk(root: u)
    }
    defer { desk.end() }
    func why(_ e: Error) -> String { (e as? Lost)?.why ?? "\(e)" }
    for (i, a) in acts.enumerated() {
        if tells { say("  \(i + 1). \(a.kind.words)") }
        do { try await desk.act(a) } catch { return Outcome(seed: seed, trips: desk.trips, failed: (i, why(error))) }
    }
    do { try await desk.finish() } catch { return Outcome(seed: seed, trips: desk.trips, failed: (acts.count - 1, "at the end, " + why(error))) }
    return Outcome(seed: seed, trips: desk.trips, failed: nil)
}
/// Leaves out steps while it still fails, so that the few that matter are left. For 20 seconds at most.
@MainActor func shortest(_ acts: [Act], seed: Int) async -> ([Act], String) {
    var best = acts, why = "", size = max(1, acts.count / 2)
    let end = Date() + 20
    while Date() < end {
        var i = 0, cut = false
        while i < best.count, Date() < end {
            var less = best
            less.removeSubrange(i..<min(i + size, best.count))
            if let f = (await play(less, seed: seed)).failed { best = Array(less.prefix(f.at + 1)); why = f.why; cut = true } else { i += size }
        }
        if size == 1, !cut { break }
        size = max(1, size / 2)
    }
    return (best, why)
}

let began = Date()
var all: [Outcome] = []
await withTaskGroup(of: Outcome.self) { g in
    var next = first
    func add() { let seed = next; next += 1; g.addTask { await play(script(seed), seed: seed, tells: only != nil) } }
    for _ in 0..<min(24, sessions) { add() }
    for await o in g { all.append(o); if next < first + sessions { add() } }
}
let failed = all.filter { $0.failed != nil }.sorted { $0.seed < $1.seed }
var trips: [Do: Int] = [:]
for o in all { trips.merge(o.trips, uniquingKeysWith: +) }
for k in Do.trips { say("TRIP | \(k.words) | \(trips[k] ?? 0)") }
say("DONE | \(sessions) sessions | \(trips.values.reduce(0, +)) trips | \(failed.count) failed | \(Int(Date().timeIntervalSince(began))) s")
// The same cause often fails many sessions, so only a few are looked into.
for o in failed.prefix(only == nil ? 3 : 1) {
    let f = o.failed!, acts = Array(script(o.seed).prefix(f.at + 1))
    say("LOST | seed \(o.seed) | \(f.why)")
    let (few, why) = await shortest(acts, seed: o.seed)
    say("  shortest way there: \(few.map(\.kind.words).joined(separator: " > "))\n  \(why.isEmpty ? "It did not happen again when repeated, so it depends on timing." : why)")
}
for o in failed.dropFirst(3) { say("LOST | seed \(o.seed) | \(o.failed!.why)") }
try? FileManager.default.removeItem(at: scratch)
exit(failed.isEmpty ? 0 : 1)
