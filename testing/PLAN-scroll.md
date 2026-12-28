# Scrolling through pages

Options > Scroll Through Pages. One page at a time stays the default and keeps its code path. The idea of one live canvas for each visible page, pictures elsewhere, and a zoom that is applied when the pinch ends comes from OwlLuna's architecture notes (MIT). No code was copied.

- **Which page owns what.** A canvas is made for one page and never shows another. When its page goes off screen it hands over its ink and is thrown away. So ink cannot land on the wrong page through reuse. A page that is being written on, or whose last stroke may still arrive, keeps its canvas.
- **Which canvases are alive.** Only pages on screen, at most 4. A canvas that just left the screen may stay while there is room. All other pages near the screen show a picture, made away from the main thread. A page that is loading, damaged or unreadable gets no canvas, so nothing can be written on it.
- **Zoom.** One outer scroll view owns the zoom and the place. A pinch enlarges what is there. When it ends, each canvas gets the new zoom and draws its ink sharply. A canvas is never bigger than the screen: it is a window that slides over its page.
- **The session.** `DocumentSession.seen` lists pages on screen. They stay in memory. Scrolling changes `current` without moving anything. `jumps` counts requests to go to a page, from the panel, search, page buttons or undo. Undo on a page that is clearly on screen does not scroll.
- **Sizes.** A page that was never loaded is assumed to have the document's usual size. When the real size is known, the page being read stays where it is.
- **New page.** Pulling past the end by 90 points, starting at the end, adds a page if the last one has something on it.

Not in this version: a lasso across two pages, a hint while pulling, written answers in the pictures of far pages.
