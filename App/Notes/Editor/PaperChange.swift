import NotesCore
import PencilKit
import SwiftUI

/// On dark paper, light and dark are swapped so that black ink can be read. White ink from light paper would then be black,
/// so it is stored as a black of its own, which shows as white there and is known again when the paper gets light.
enum WhiteInk {
    static let onDark = RGBA(0, 0, 3.0 / 255)
    static func moved(_ c: RGBA, toDark: Bool) -> RGBA? {
        if toDark { return min(c.red, c.green, c.blue) > 0.95 ? RGBA(onDark.red, onDark.green, onDark.blue, c.alpha) : nil }
        let isOurs = abs(c.red - onDark.red) < 0.002 && abs(c.green - onDark.green) < 0.002 && abs(c.blue - onDark.blue) < 0.002
        return isOurs ? RGBA(1, 1, 1, c.alpha) : nil
    }
}

extension DocumentSession where Drawing == PKDrawing {
    /// One step, and white things stay white.
    func setPaperColor(_ new: PaperColor, on id: PageID) {
        guard let page = editor.page(id), page.paper.color != new else { return }
        let toDark = new == .dark
        guard toDark != (page.paper.color == .dark) else { return change { $0.edit(id) { $0.paper.color = new } } }
        var isNew = false
        let strokes = (drawing(id)?.strokes ?? []).map { s -> PKStroke in
            guard let c = WhiteInk.moved(RGBA(Color(uiColor: s.ink.color)), toDark: toDark) else { return s }
            isNew = true
            return s.colored(c)
        }
        let edit: (inout Page) -> Void = { p in
            p.paper.color = new
            for n in p.items.indices {
                let c: RGBA? = switch p.items[n] { case .text(let t): t.color; case .shape(let s): s.color; default: nil }
                if let c, let to = WhiteInk.moved(c, toDark: toDark) { p.items[n] = p.items[n].colored(to) }
            }
        }
        if isNew { setDrawing(PKDrawing(strokes: strokes), on: id, items: edit) } else { change { $0.edit(id, edit) } }
    }
}
