import Foundation

/// The PDFs beside a library in a folder: one for each note, named by its title, in folders like the app's own.
/// Only files made here are ever moved, replaced or removed.
public struct PDFShelf: Sendable {
    public static let folder = "PDFs"
    static let record = "pdfs.json"
    struct Made: Hashable, Codable, Sendable { var path: String, sum: String, modified: Date }

    let disk: any Disk
    public init(disk: any Disk) { self.disk = disk }

    /// A title as a file name. Any title gives one that every system can read.
    public static func name(_ title: String) -> String {
        // Also characters that turn the reading direction around. The joiners inside emoji stay.
        let bad = CharacterSet(charactersIn: "/\\:?%*|\"<>\u{feff}\u{200e}\u{200f}").union(CharacterSet(charactersIn: "\u{0}"..."\u{1f}")).union(CharacterSet(charactersIn: "\u{7f}"..."\u{9f}"))
            .union(CharacterSet(charactersIn: "\u{2028}"..."\u{202e}")).union(CharacterSet(charactersIn: "\u{2066}"..."\u{2069}"))
        var s = title.precomposedStringWithCanonicalMapping.components(separatedBy: bad).joined(separator: " ")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        // A dot in front would hide it. One at the end, or a space, is dropped by some systems.
        let ends = CharacterSet(charactersIn: ". ")
        s = s.trimmingCharacters(in: ends)
        // A file name can hold 255 bytes, and one letter can be several.
        while s.utf8.count > 180 { s.removeLast() }
        s = s.trimmingCharacters(in: ends)
        return s.isEmpty ? "Untitled" : s
    }
    /// Files treats big and small letters as the same.
    private static func key(_ path: String) -> String { path.precomposedStringWithCanonicalMapping.lowercased() }

    /// Where each note's PDF belongs. Two with the same name get a number, and one that has its place already keeps it.
    static func places(_ l: Library, now: [DocumentID: String] = [:], taken: Set<String> = []) -> [DocumentID: String] {
        var used = Set(taken.map(key)), out: [DocumentID: String] = [:], folders: [FolderID?: String] = [nil: folder]
        func free(_ start: String, _ name: String, _ end: String) -> String {
            var n = 1, path = "\(start)/\(name)\(end)"
            while !used.insert(key(path)).inserted { n += 1; path = "\(start)/\(name) \(n)\(end)" }
            return path
        }
        var next: [FolderID?] = [nil]
        while let p = next.popLast() {
            for f in l.folders(in: p) where folders[f.id] == nil {
                folders[f.id] = free(folders[p]!, name(f.name), "")
                next.append(f.id)
            }
        }
        let notes = l.entries.values.filter { $0.trashed == nil }.sorted { ($0.created, $0.id.description) < ($1.created, $1.id.description) }
        var left: [Entry] = []
        for e in notes {
            let start = folders[e.folder] ?? folder, stem = "\(start)/\(name(e.title))"
            if let p = now[e.id], p.hasPrefix(stem), p.hasSuffix(".pdf") {
                let middle = p.dropFirst(stem.count).dropLast(4)
                if middle.isEmpty || (middle.first == " " && Int(middle.dropFirst()) != nil), used.insert(key(p)).inserted { out[e.id] = p; continue }
            }
            left.append(e)
        }
        for e in left { out[e.id] = free(folders[e.folder] ?? folder, name(e.title), ".pdf") }
        return out
    }

    private func made() throws -> [DocumentID: Made] { try disk.readIfPresent(Self.record).flatMap { try? Coding.decode([DocumentID: Made].self, $0) } ?? [:] }
    private func save(_ m: [DocumentID: Made]) throws { try disk.swapIn(try Coding.file(m), at: Self.record) }
    /// Every file in the PDF folder, ours or not.
    private func here() throws -> Set<String> {
        do { return Set(try LibraryMerge.files(in: Self.folder, on: disk)) } catch DiskError.missing { return [] }
    }
    /// Someone may have written on a PDF in another app. Then it is theirs, and stays.
    private func isOurs(_ m: Made) throws -> Bool { try disk.readIfPresent(m.path).map { SHA256.text($0) == m.sum } ?? false }

    /// Moves PDFs of renamed notes and removes those of trashed ones. Returns the notes that need a new PDF, the newest first.
    public func tidy(_ l: Library) throws -> [DocumentID] {
        let old = try made(), here = try here(), mine = Set(old.values.map(\.path))
        var all = old.filter { here.contains($0.value.path) }
        let places = Self.places(l, now: all.mapValues(\.path), taken: here.subtracting(mine))
        var moving: [(DocumentID, Made, Data)] = [], left: Set<String> = []
        for (id, m) in all where places[id] != m.path {
            all[id] = nil
            left.insert(Self.parent(m.path))
            guard try isOurs(m) else { continue }
            // Out of the way first, because two notes may swap names.
            if places[id] != nil { moving.append((id, m, try disk.read(m.path))) }
            try disk.remove(m.path)
        }
        for (id, m, data) in moving {
            let to = places[id]!
            // One that was written on may still be in the way. The new PDF then gets another name.
            guard try disk.readIfPresent(to) == nil else { continue }
            try disk.swapIn(data, at: to)
            all[id] = Made(path: to, sum: m.sum, modified: m.modified)
        }
        if all != old { try save(all) }
        for f in left.sorted(by: { $0.count > $1.count }) { try removeIfEmpty(f) }
        return l.entries.values.filter { $0.trashed == nil && all[$0.id]?.modified != $0.modified }.sorted { $0.modified > $1.modified }.map(\.id)
    }
    private static func parent(_ path: String) -> String { path.split(separator: "/").dropLast().joined(separator: "/") }
    private func removeIfEmpty(_ folder: String) throws {
        guard folder != Self.folder, folder.hasPrefix(Self.folder + "/"), let names = try? disk.list(folder), names.allSatisfy({ $0 == ".DS_Store" }) else { return }
        try disk.remove(folder)
        try removeIfEmpty(Self.parent(folder))
    }

    /// Puts a new PDF in its place. `modified` is the note's date when the PDF was made.
    public func put(_ data: Data, for id: DocumentID, modified: Date, in l: Library) throws {
        guard l.entries[id].map({ $0.trashed == nil }) == true else { return }
        var all = try made(), here = try here()
        if let m = all[id], here.contains(m.path) {
            if try isOurs(m) { here.remove(m.path) } else { all[id] = nil }
        }
        let others = all.filter { $0.key != id }
        let places = Self.places(l, now: all.mapValues(\.path), taken: here.subtracting(others.values.map(\.path)))
        guard let path = places[id] else { return }
        // Another note's PDF may be there until the next tidying.
        guard !others.values.contains(where: { Self.key($0.path) == Self.key(path) }) else { return }
        let old = all[id]?.path
        try disk.swapIn(data, at: path)
        all[id] = Made(path: path, sum: SHA256.text(data), modified: modified)
        try save(all)
        if let old, old != path { try disk.remove(old) }
    }
}
