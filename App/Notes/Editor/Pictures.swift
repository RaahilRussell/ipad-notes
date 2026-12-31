import ImageIO
import NotesCore
import PencilKit
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Pictures of open documents, made small enough for the screen and kept in memory.
@MainActor final class PictureStore {
    private let root: URL, cache = NSCache<NSString, UIImage>()
    private var loading: [FileID: Task<UIImage?, Never>] = [:]
    init(root: URL) { self.root = root; cache.totalCostLimit = 120_000_000 }

    func ready(_ f: FileID) -> UIImage? { cache.object(forKey: f.description as NSString) }
    func image(_ f: FileID, in s: Session) async -> UIImage? {
        if let i = ready(f) { return i }
        if let t = loading[f] { return await t.value }
        guard let ref = s.editor.files.first(where: { $0.id == f }) else { return nil }
        let url = root.appendingPathComponent(s.store.filePath(ref))
        let t = Task.detached(priority: .userInitiated) { () -> UIImage? in PictureFile.small(url, longest: 2400) }
        loading[f] = t
        let i = await t.value
        loading[f] = nil
        if let i { cache.setObject(i, forKey: f.description as NSString, cost: Int(i.size.width * i.size.height * i.scale * i.scale * 4)) }
        return i
    }
}

enum PictureFile {
    private static func small(_ s: CGImageSource, longest: Int) -> UIImage? {
        let o: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                  kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: longest]
        return CGImageSourceCreateThumbnailAtIndex(s, 0, o as CFDictionary).map { UIImage(cgImage: $0) }
    }
    static func small(_ url: URL, longest: Int) -> UIImage? { CGImageSourceCreateWithURL(url as CFURL, nil).flatMap { small($0, longest: longest) } }

    /// Turned upright and cut down to a sensible size, so a page of photos stays quick to save and share.
    static func prepare(_ data: Data) -> (data: Data, type: String, size: CGSize)? {
        guard let s = CGImageSourceCreateWithData(data as CFData, nil), let i = small(s, longest: 2400), let cg = i.cgImage else { return nil }
        let clear = ![.none, .noneSkipFirst, .noneSkipLast].contains(cg.alphaInfo)
        guard let out = clear ? i.pngData() : i.jpegData(compressionQuality: 0.85) else { return nil }
        return (out, clear ? "png" : "jpg", i.size)
    }
}

/// The pictures on a page. They lie under the ink, so you can write on them.
final class PicturesView: UIView {
    private(set) var views: [ItemID: UIImageView] = [:]
    /// Gives the picture now, or later through the closure.
    var load: ((FileID, @escaping (UIImage?) -> Void) -> Void)?

    func show(_ items: [Item]) {
        var here: Set<ItemID> = []
        for i in items {
            guard case .image(let p) = i else { continue }
            here.insert(p.id)
            let v = views[p.id] ?? {
                let v = UIImageView()
                v.contentMode = .scaleToFill
                v.isAccessibilityElement = true
                v.accessibilityLabel = "Picture"
                v.accessibilityTraits = .image
                views[p.id] = v
                load?(p.file) { [weak v] image in
                    v?.image = image
                    if image == nil { v?.backgroundColor = .systemGray5; v?.accessibilityLabel = "A picture that could not be read" }
                }
                return v
            }()
            addSubview(v)      // also brings it to its place, back to front
            if v.frame != p.frame.cg { v.frame = p.frame.cg }
        }
        for (id, v) in views where !here.contains(id) { v.removeFromSuperview(); views[id] = nil }
    }
}

/// The Image tool's choices.
struct PictureMenu: View {
    @Environment(AppState.self) private var app
    let session: Session
    var isUpright = false
    @State private var photo: PhotosPickerItem?
    @State private var choosing = false

    var body: some View {
        let row = isUpright ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 4))
        return row {
            PhotosPicker(selection: $photo, matching: .images) { label("Photos", "photo.on.rectangle") }
            Button { choosing = true } label: { label("Files", "folder") }
            PasteButton(supportedContentTypes: [.image]) { list in
                _ = list.first?.loadDataRepresentation(for: .image) { d, _ in Task { @MainActor in await app.addPicture(d, to: session) } }
            }.labelStyle(.iconOnly).tint(Theme.accent)
        }
        .padding(isUpright ? .vertical : .horizontal, isUpright ? 6 : 10).frame(width: isUpright ? 48 : nil, height: isUpright ? nil : 48).foregroundStyle(Theme.text)
        .onChange(of: photo) { _, new in
            guard let new else { return }
            photo = nil
            Task { await app.addPicture(try? await new.loadTransferable(type: Data.self), to: session) }
        }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.image]) { r in
            guard case .success(let u) = r else { return }
            Task {
                let data = await Task.detached { () -> Data? in
                    let ok = u.startAccessingSecurityScopedResource()
                    defer { if ok { u.stopAccessingSecurityScopedResource() } }
                    return try? Data(contentsOf: u)
                }.value
                await app.addPicture(data, to: session)
            }
        }
    }
    private func label(_ t: String, _ s: String) -> some View {
        Group { if isUpright { Image(systemName: s).accessibilityLabel(t).frame(width: 44) } else { Label(t, systemImage: s).padding(.horizontal, 10) } }.font(.callout).frame(minHeight: 44).contentShape(Rectangle())
    }
}

extension AppState {
    /// Whether something that took a while may still go on the page. The note may have been closed or read again meanwhile, and only its open copy may be changed.
    func mayAdd(to s: Session, _ p: PageID) -> Bool {
        let ok = model.sessions[s.id] === s && !s.isReadOnly && !isReading && s.editor.order.contains(p) && s.states[p]?.canEdit == true
        if !ok { tell("This page can't be changed now. Nothing was added") }
        return ok
    }
    /// Puts a picture in the middle of what is on screen, or where it was dropped, chosen, so it can be moved at once.
    func addPicture(_ data: Data?, to s: Session, on p: PageID? = nil, at place: CGPoint? = nil) async {
        let page = p ?? s.current
        guard let data, let ready = await Task.detached(operation: { PictureFile.prepare(data) }).value else { model.notice = "That picture could not be read."; return }
        guard mayAdd(to: s, page), let size = s.editor.page(page)?.size else { return }
        guard let file = await s.addFile(ready.data, type: ready.type, name: "Picture") else { model.notice = "That picture could not be saved."; return }
        guard mayAdd(to: s, page) else { return }
        let k = min(size.width * 0.6 / ready.size.width, size.height * 0.5 / ready.size.height, 1)
        let w = Double(ready.size.width) * k, h = Double(ready.size.height) * k, middle = place ?? canvas.canvas?.middle ?? CGPoint(x: size.width / 2, y: size.height / 3)
        let p = Picture(frame: Rect(x: min(max(Double(middle.x) - w / 2, 0), size.width - w), y: min(max(Double(middle.y) - h / 2, 0), size.height - h), width: w, height: h), file: file.id)
        s.change { $0.edit(page) { $0.items.append(.image(p)) } }
        if s.current == page { canvas.canvas?.items.select(p.id) }
    }
}

/// Reads handwriting for search, away from the screen.
enum HandwritingReader {
    static func text(_ ink: Data, _ page: Page) -> String? {
        autoreleasepool { (try? PKDrawing(data: ink)).flatMap { picture($0, page.size.cg) }.flatMap { read($0.image) } }
    }
    /// Where the words are on the page.
    static func places(of words: SearchWords, in ink: PKDrawing, size: CGSize) -> [CGRect] {
        autoreleasepool {
            guard let p = picture(ink, size) else { return [] }
            return places(of: words, in: p.image).map {
                CGRect(x: p.area.minX + $0.minX * p.area.width, y: p.area.minY + $0.minY * p.area.height, width: $0.width * p.area.width, height: $0.height * p.area.height)
            }
        }
    }
    /// The ink as black on white, and the part of the page it covers.
    static func picture(_ d: PKDrawing, _ page: CGSize) -> (image: CGImage, area: CGRect)? {
        guard !d.strokes.isEmpty else { return nil }
        let area = d.bounds.insetBy(dx: -24, dy: -24).intersection(CGRect(origin: .zero, size: page))
        guard area.width > 4, area.height > 4, !area.isNull else { return nil }
        let scale = min(2.5, 3000 / max(area.width, area.height))
        var picture: UIImage?
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            let f = UIGraphicsImageRendererFormat()
            f.scale = 1
            f.opaque = true
            let size = CGSize(width: area.width * scale, height: area.height * scale)
            picture = UIGraphicsImageRenderer(size: size, format: f).image { c in
                UIColor.white.setFill()
                c.fill(CGRect(origin: .zero, size: size))
                c.cgContext.scaleBy(x: scale, y: scale)
                c.cgContext.translateBy(x: -area.minX, y: -area.minY)
                // Not PencilKit's own picture, see `InkShapes.draw`. A little wider, because very thin writing was read worse without:
                // of 744 written words, 154 were misread from PencilKit's picture, 169 from the shapes and 148 from these.
                InkShapes.draw(d, in: area, dark: false, isPlain: true, wider: 0.3, c.cgContext)
            }
        }
        return picture?.cgImage.map { ($0, area) }
    }
}
