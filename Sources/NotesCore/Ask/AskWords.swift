import Foundation

/// A website that answers questions about a page.
public enum AskSite: String, Codable, Sendable, CaseIterable {
    case chatGPT, claude, gemini
    public var name: String {
        switch self {
        case .chatGPT: "ChatGPT"
        case .claude: "Claude"
        case .gemini: "Gemini"
        }
    }
    public var address: URL {
        switch self {
        case .chatGPT: URL(string: "https://chatgpt.com/")!
        case .claude: URL(string: "https://claude.ai/new")!
        case .gemini: URL(string: "https://gemini.google.com/app")!
        }
    }
    /// The app may paste and send there on a tap. Claude's terms forbid scripts, and Google refuses sign-in where one could run.
    public var sendsByItself: Bool { self == .chatGPT }
}

/// One of the buttons above the chat: a short name, and what it asks.
public struct AskPreset: Hashable, Codable, Sendable, Identifiable {
    public var id = UUID(), name: String, words: String
    public init(name: String, words: String) { self.name = name; self.words = words }

    public static let usual: [AskPreset] = [
        AskPreset(name: "Teach me", words: "Teach me what is on this page, step by step, at the level of my notes. Start with the main idea, then one short worked example. End with one question to check I understood."),
        AskPreset(name: "Check", words: "Check my work line by line. Tell me the first line that is wrong and why, but don't give the full solution. If it is all right, say so. If you can't read something, ask."),
        AskPreset(name: "Hint", words: "Give me one small hint for the next step. Don't give the answer."),
        AskPreset(name: "Quiz me", words: "Quiz me on this page. Ask one question at a time and wait for my answer."),
        AskPreset(name: "Summarize", words: "Summarize this page for studying. Answer in one code block with a title starting with #, short headings starting with ##, bullets starting with -, and each equation on its own line in LaTeX between $$ and $$. Use only what is on the page, and mark anything you can't read."),
    ]
    /// Saved ones, or the usual ones if there are none that can be read. An empty list was the person's own choice.
    public static func read(_ d: Data?) -> [AskPreset] { d.flatMap { try? JSONDecoder().decode([AskPreset].self, from: $0) } ?? usual }
}

/// Which pages go along with a question.
public enum AskPages {
    /// What can be chosen: none, the open page, or that one and those before it.
    public static let choices = 0...5
    public static func name(_ n: Int) -> String {
        switch n {
        case ..<1: "No page"
        case 1: "This page"
        default: "Last \(n) pages"
        }
    }
    /// Counts back from the open page, in the order of the note. A new page with nothing on it yet does not count as one of several.
    public static func pick(_ n: Int, of order: [PageID], from current: PageID, isBlank: Bool = false) -> [PageID] {
        guard n > 0, let i = order.firstIndex(of: current) else { return [] }
        let end = n > 1 && isBlank && i > 0 ? i - 1 : i
        return Array(order[max(0, end - n + 1)...end])
    }
}

public enum AskWords {
    /// The whole question, on one line, because a new line would send it early on some websites. Empty if nothing was asked.
    public static func question(_ words: String, isCircled: Bool, pages: Int = 1) -> String {
        let one = words.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        if one.isEmpty { return "" }
        if isCircled { return one + " Focus on the part inside the orange box. The rest of the page is for context." }
        return pages > 1 ? one + " The \(pages) pictures are pages of my notes, in order. The last one is where I am now." : one
    }
    /// Says where added words came from, also in PDFs.
    public static func label(_ site: AskSite, isSummary: Bool, date: Date, locale: Locale = .current, zone: TimeZone = .current) -> String {
        var f = Date.FormatStyle(locale: locale, timeZone: zone)
        f = f.day().month(.abbreviated)
        return "AI \(isSummary ? "summary" : "answer"), \(site.name), \(date.formatted(f))"
    }
}
