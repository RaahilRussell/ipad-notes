import Foundation
import Testing
@testable import NotesCore

struct VideoTests {
    private func id(_ s: String) -> String? { if case .youTube(let i)? = VideoLink(text: s)?.kind { i } else { nil } }

    @Test func youTubeLinks() {
        for s in ["https://www.youtube.com/watch?v=aircAruvnKk", "https://youtu.be/aircAruvnKk?si=x1", "youtube.com/watch?app=desktop&v=aircAruvnKk&utm_source=chatgpt.com", "https://m.youtube.com/shorts/aircAruvnKk",
                  "https://www.youtube.com/live/aircAruvnKk?feature=share", "https://www.youtube-nocookie.com/embed/aircAruvnKk", " http://YOUTUBE.com/watch?v=aircAruvnKk\n",
                  "https://www.google.com/url?sa=E&q=https%3A%2F%2Fwww.youtube.com%2Fwatch%3Fv%3DaircAruvnKk"] { #expect(id(s) == "aircAruvnKk", "\(s)") }
        #expect(VideoLink(text: "https://youtu.be/aircAruvnKk?t=1m30s")?.start == 90)
        #expect(VideoLink(text: "https://youtu.be/aircAruvnKk?t=90")?.address.absoluteString == "https://www.youtube.com/watch?v=aircAruvnKk&t=90s")
        #expect(VideoLink.seconds("1h2m3s") == 3723)
        for s in [nil, "", "abc", "m", "-4", "99999999999999"] { #expect(VideoLink.seconds(s) == 0) }
    }
    @Test func otherLinksStayLinks() {
        for s in ["https://www.youtube.com/", "https://www.youtube.com/@3blue1brown", "https://www.youtube.com/playlist?list=PL123", "https://www.youtube.com/results?search_query=limits", "https://www.youtube.com/watch?v=short",
                  "https://www.youtube.com/watch?v=\"><script>x", "https://notyoutube.com/watch?v=aircAruvnKk", "https://youtube.com.evil.com/watch?v=aircAruvnKk", "https://vimeo.com/features", "https://en.wikipedia.org/wiki/Limit",
                  "https://claude.ai/new", "file:///x/a.mp4", "javascript:alert(1)", "https://www.google.com/url?q=https://www.google.com/url?q=x", "https://www.google.com/search?q=youtube", "https://x.com/.mp4", "https://zoom.us/j/123", "",
                  "Watch https://youtu.be/aircAruvnKk now", "limits"] { #expect(VideoLink(text: s) == nil, "\(s)") }
    }
    @Test func otherSites() {
        #expect(VideoLink(text: "https://vimeo.com/76979871/abc123?t=5")?.address.absoluteString == "https://player.vimeo.com/video/76979871?h=abc123#t=5s")
        #expect(VideoLink(text: "https://vimeo.com/channels/staffpicks/76979871")?.address.absoluteString == "https://player.vimeo.com/video/76979871")
        for s in ["https://school.hosted.panopto.com/Panopto/Pages/Viewer.aspx?id=1-2", "https://school.zoom.us/rec/share/abc", "https://www.loom.com/share/abc", "https://www.khanacademy.org/math/a/b/v/limits", "https://www.ted.com/talks/some_talk"] {
            #expect(VideoLink(text: s)?.kind == .page(isWide: false), "\(s)")
        }
        #expect(VideoLink(text: "http://school.edu/lecture%201.MP4")?.address.absoluteString == "https://school.edu/lecture%201.MP4")
    }

    private func layout(_ w: Double, _ h: Double, keyboard: Double = 0, beside: Bool = false, wide: Bool = true, chat: Bool = false, share: Double? = nil) -> VideoLayout {
        VideoLayout(room: (w, h - 72 - keyboard), window: (w, h), wantsBeside: beside, isWide: wide, hasChat: chat, share: share)
    }
    @Test func placeOfVideo() {
        // Upright, the video keeps its shape, and more than half is left.
        let up = layout(1032, 1376)
        #expect(up.video == 581 && !up.isBeside)
        #expect(1376 - 72 - up.video - VideoLayout.bar > 640)
        // On its side the notes keep their part, and it can go beside them. Upright it cannot.
        #expect(1032 - 72 - layout(1376, 1032).video - VideoLayout.bar >= 360)
        let side = layout(1376, 1032, beside: true)
        #expect(side.isBeside && side.width == 688 && side.video == 387)
        #expect(!layout(1032, 1376, beside: true).isBeside)
        #expect(!layout(800, 600, beside: true).isBeside)
        // The keyboard takes from the video first.
        #expect(1376 - 72 - 400 - layout(1032, 1376, keyboard: 400).video - VideoLayout.bar >= 360)
        #expect(layout(1376, 1032, keyboard: 460).video == 200)
        #expect(layout(1376, 1032, keyboard: 460, beside: true, chat: true).video == 200)
        #expect(layout(1376, 1032, beside: true, chat: true).video == 387)
    }
    @Test func neverTooSmallOrLarge() {
        for w in stride(from: 320.0, through: 1400, by: 27) { for h in stride(from: 480.0, through: 1400, by: 31) { for share in [nil, 0, 0.3, 0.9, 5] { for beside in [false, true] { for wide in [false, true] { for chat in [false, true] {
            let l = layout(w, h, beside: beside, wide: wide, chat: chat, share: share)
            #expect(l.video >= 200)
            if l.isBeside { #expect(l.width >= 340 && w - l.width - VideoLayout.strip >= 400 && l.video <= max(h - 72 - VideoLayout.bar, 200)) }
            else { #expect(l.video <= max(200, h - 72 - VideoLayout.bar - 360)) }
        } } } } } }
    }
    @Test func snaps() {
        #expect(VideoLayout.share(height: 590, width: 1032, window: 1376) == nil)
        #expect(VideoLayout.share(height: 344, width: 1032, window: 1376) == 0.25)
    }
}
