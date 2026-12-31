import Foundation

public enum PaperStyle: String, Codable, Sendable, CaseIterable { case blank, lined, grid, dotted, cornell, music }
public enum PaperColor: String, Codable, Sendable, CaseIterable { case cream, white, grey, dark }
public struct Paper: Hashable, Codable, Sendable {
    public var style = PaperStyle.lined, color = PaperColor.cream
    /// Distance between lines, in millimetres.
    public var spacing = 8.0
    public init(style: PaperStyle = .lined, color: PaperColor = .cream, spacing: Double = 8) {
        self.style = style; self.color = color; self.spacing = spacing
    }
}

public struct PageSize: Hashable, Codable, Sendable {
    public var width, height: Double
    public init(width: Double, height: Double) { self.width = width; self.height = height }
    public static let letter = PageSize(width: 816, height: 1056)
    public static let a4 = PageSize(width: 794, height: 1123)
    public static let a5 = PageSize(width: 559, height: 794)
    public var turned: PageSize { PageSize(width: height, height: width) }
}

/// One page of an imported PDF. The PDF itself is never changed.
public struct PDFBackground: Hashable, Codable, Sendable {
    public var file: FileID, page: Int
    public init(file: FileID, page: Int) { self.file = file; self.page = page }
}

public enum PDFLinks {
    /// Only the web and email. A PDF can come from anyone, so nothing else is opened.
    public static func mayOpen(_ u: URL) -> Bool {
        switch u.scheme?.lowercased() {
        case "http", "https": u.host()?.isEmpty == false
        case "mailto": true
        default: false
        }
    }
}

public struct Page: Hashable, Codable, Sendable, Identifiable {
    public var id = PageID(), size: PageSize, paper: Paper, background: PDFBackground?, items: [Item] = []
    public init(size: PageSize = .letter, paper: Paper = Paper(), background: PDFBackground? = nil) {
        self.size = size; self.paper = paper; self.background = background
    }
}

/// Says which saved files make up a page.
public struct PageRef: Hashable, Codable, Sendable, Identifiable {
    public var id: PageID
    public var revision: Int
    /// The ink file to use. Nil means the page has no ink.
    public var ink: Int?
    public var bookmark: String?
    public init(id: PageID, revision: Int = 0, ink: Int? = nil, bookmark: String? = nil) {
        self.id = id; self.revision = revision; self.ink = ink; self.bookmark = bookmark
    }
}
public struct TrashedPage: Hashable, Codable, Sendable {
    public var page: PageRef, position: Int, date: Date
    public init(page: PageRef, position: Int, date: Date) { self.page = page; self.position = position; self.date = date }
}
public struct FileRef: Hashable, Codable, Sendable, Identifiable {
    public var id: FileID, type: String, name: String
    public init(id: FileID = FileID(), type: String, name: String) { self.id = id; self.type = type; self.name = name }
}

public struct Cover: Hashable, Codable, Sendable {
    public var color: RGBA, design: Int
    public init(color: RGBA = RGBA(hex: 0x553C63), design: Int = 0) { self.color = color; self.design = design }
}

/// The document's table of contents. Swapping this file is what makes a save count.
public struct Manifest: Hashable, Codable, Sendable, Identifiable {
    public static let currentFormat = 1
    public var format = Manifest.currentFormat
    public var id = DocumentID()
    public var revision = 0
    public var title: String
    public var cover = Cover()
    public var size = PageSize.letter
    public var paper = Paper()
    public var created: Date, modified: Date
    public var pages: [PageRef] = []
    public var trashed: [TrashedPage] = []
    public var files: [FileRef] = []
    /// Nil in documents from before there were recordings.
    public var recordings: [Recording]?
    public init(title: String, date: Date) { self.title = title; created = date; modified = date }
}
