import Foundation

/// A web address that leads to one video. Any other link is nil here, so that a normal link never moves the page.
public struct VideoLink: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        /// YouTube's own player, which fills its place.
        case youTube(String)
        /// The website itself. `isWide` if it shows nothing but the video.
        case page(isWide: Bool)
    }
    public let kind: Kind
    /// Where the video is on the web, for opening it elsewhere or when the player refuses it.
    public let address: URL
    /// Seconds from the beginning, if the link names a moment.
    public let start: Int

    /// Something that was copied: only if it is one link and nothing else.
    public init?(text: String) {
        let s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard s.count < 3000, !s.contains(where: \.isWhitespace), let u = URL(string: s.contains("://") ? s : "https://" + s) else { return nil }
        self.init(u)
    }
    public init?(_ url: URL) {
        guard let c = URLComponents(url: url, resolvingAgainstBaseURL: true), ["http", "https"].contains(c.scheme?.lowercased()), let host = c.host?.lowercased() else { return nil }
        let site = ["www.", "m.", "music."].reduce(host) { $0.hasPrefix($1) ? String($0.dropFirst($1.count)) : $0 }
        let path = c.path.split(separator: "/").map(String.init)
        func query(_ n: String) -> String? { c.queryItems?.first { $0.name == n }?.value }

        // Google puts its own address in front of links in answers.
        if site == "google.com", path == ["url"] {
            guard let to = (query("q") ?? query("url")).flatMap(URL.init), to.host()?.lowercased() != host, let v = VideoLink(to) else { return nil }
            self = v
            return
        }
        let start = Self.seconds(query("t") ?? query("start") ?? c.fragment.flatMap { $0.hasPrefix("t=") ? String($0.dropFirst(2)) : nil })
        let here = { (isWide: Bool) in (Kind.page(isWide: isWide), Self.secure(c) ?? url) }
        let found: (Kind, URL)?
        switch site {
        case "youtube.com", "youtube-nocookie.com", "youtu.be":
            let id: String? = if site == "youtu.be" { path.first }
                else if path == ["watch"] { query("v") }
                else if path.count >= 2, ["shorts", "live", "embed", "v"].contains(path[0]) { path[1] } else { nil }
            // It goes into the player's page, so nothing but a real one passes.
            guard let id, id.count == 11, id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }) else { return nil }
            found = (.youTube(id), URL(string: "https://www.youtube.com/watch?v=\(id)" + (start > 0 ? "&t=\(start)s" : ""))!)
        case "vimeo.com", "player.vimeo.com":
            guard let i = path.firstIndex(where: { $0.count >= 6 && $0.allSatisfy { $0.isASCII && $0.isNumber } }), i == 0 || ["video", "channels", "groups"].contains(path[0]) else { return nil }
            // An unlisted video needs its second part too.
            let key = query("h") ?? (i + 1 < path.count ? path[i + 1] : nil)
            var p = URLComponents(string: "https://player.vimeo.com/video/\(path[i])")!
            if let key, key.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) { p.queryItems = [URLQueryItem(name: "h", value: key)] }
            if start > 0 { p.fragment = "t=\(start)s" }
            found = (.page(isWide: true), p.url!)
        case "loom.com": found = path.count == 2 && ["share", "embed"].contains(path[0]) ? here(false) : nil
        case "khanacademy.org": found = path.contains("v") && path.last != "v" ? here(false) : nil
        case "ted.com": found = path.count >= 2 && path[0] == "talks" ? here(false) : nil
        case "coursera.org": found = path.contains("lecture") && path.last != "lecture" ? here(false) : nil
        default:
            let last = path.last?.lowercased() ?? ""
            if site.hasSuffix(".panopto.com") || site.hasSuffix(".panopto.eu") { found = ["viewer.aspx", "embed.aspx"].contains(last) && query("id") != nil ? here(false) : nil }
            else if site == "zoom.us" || site.hasSuffix(".zoom.us") { found = path.count >= 3 && path[0] == "rec" && ["play", "share"].contains(path[1]) ? here(false) : nil }
            else { found = [".mp4", ".m4v", ".mov", ".webm", ".m3u8"].contains { last.hasSuffix($0) && last.count > $0.count } ? here(true) : nil }
        }
        guard let found else { return nil }
        (kind, address) = found
        self.start = start
    }
    /// The system refuses pages without a safe connection.
    private static func secure(_ c: URLComponents) -> URL? { var c = c; c.scheme = "https"; return c.url }

    /// "90", "90s", "1m30s" or "1h2m3s".
    static func seconds(_ s: String?) -> Int {
        guard let s, s.count < 12 else { return 0 }
        var total = 0, n = ""
        for ch in s.lowercased() {
            if ch.isASCII, ch.isNumber { n.append(ch); continue }
            guard let v = Int(n), let by = ["h": 3600, "m": 60, "s": 1][ch] else { return 0 }
            total += v * by
            n = ""
        }
        return min(total + (Int(n) ?? 0), 360_000)
    }

    /// Only the video shows, so its place has a video's shape.
    public var isWide: Bool { if case .page(let w) = kind { w } else { true } }
    /// The website that answers when the player refuses a video.
    public var asPage: VideoLink { VideoLink(kind: .page(isWide: false), address: address, start: start) }
    private init(kind: Kind, address: URL, start: Int) { (self.kind, self.address, self.start) = (kind, address, start) }
}

/// Where the video goes: above the notes, or beside them when the iPad is on its side. All in points.
public struct VideoLayout: Hashable, Sendable {
    /// The row under the video, with its buttons. Above the notes it is also what one drags.
    public static let bar = 44.0, strip = 20.0
    /// YouTube's rules ask for at least 200 by 200.
    public static let least = 200.0
    /// So much is always left to write on, unless the keyboard takes it.
    static let notes = 360.0

    public let isBeside: Bool
    /// The video alone.
    public let video: Double
    /// Beside the notes: the whole column, without the strip that one drags.
    public let width: Double

    public static func mayBeBeside(_ w: Double, _ h: Double) -> Bool { w > h && w >= 900 }
    /// `room` is what is free now, `window` the whole one, which the keyboard does not change.
    /// `share` is the part of the window that the person chose, or nil for the video's own shape.
    public init(room: (width: Double, height: Double), window: (width: Double, height: Double), wantsBeside: Bool, isWide: Bool, hasChat: Bool, share: Double?) {
        isBeside = wantsBeside && Self.mayBeBeside(window.width, window.height)
        if isBeside {
            width = min(max((share ?? 0.5) * window.width, 340), max(340, room.width - Self.strip - 400)).rounded()
            let all = max(room.height - Self.bar, Self.least)
            // A website fills the column. The chat comes in below the video, so that no notes are covered.
            video = (isWide ? min(max(width * 9 / 16, Self.least), all) : hasChat ? max(all * 0.45, Self.least) : all).rounded()
        } else {
            width = room.width
            let own = room.width * 9 / 16, most = max(Self.least, room.height - Self.bar - Self.notes)
            let wanted = share.map { $0 * window.height } ?? min(own, window.height * 0.5)
            video = min(max(wanted, Self.least), most, isWide ? max(own, Self.least) : .infinity).rounded()
        }
    }
    /// What to remember after a drag to this height. Near the video's own shape it snaps there, which is nil.
    public static func share(height: Double, width: Double, window: Double) -> Double? {
        abs(height - width * 9 / 16) < 28 ? nil : height / max(window, 1)
    }
}
