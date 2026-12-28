# Feature Comparison: OpenLeaf vs Notability vs Goodnotes

*Evaluated 28 Dec 2026 from code, specs, and reviews; no app was run. OpenLeaf is judged on App Store **1.1.4**, noting unreleased **1.1.5** additions.*

## 1. Verdict

1. **Goodnotes (7.2.4)** — Best core note-taking: handwriting editing, math, templates, and multi-board whiteboards, with strong value at $11.99/yr (Essential) and $35.99/yr (Pro).
2. **Notability (16.16.2)** — Best for audio study, PDF margins, measuring, presenting, and AI flashcards/podcasts, but gates top AI at $79.99–$99.99/yr and trails in ink editing.
3. **OpenLeaf (1.1.4)** — Best zero-cost, zero-tracking basics (PencilKit ink, tape, 14 covers, any-folder auto-backup), but misses shapes, text boxes, audio, AI, sharing, and PDF text selection.

*(Judgment, High confidence on specs; feel, latency, and stability need live testing.)*

---

## 2. Contests

*Labels: **F** = documented fact, **R** = reviewer/user report, **J** = judgment.*

| Contest | Winner | Why | Runner-up | Confidence | Evidence |
|---|---|---|---|---|---|
| **Pens & ink** | Goodnotes | **F/J:** Per-tool 12-color slots, tip/pressure sliders, dashed/dotted ink, and pen gestures beat Notability's 3-size tray; OpenLeaf 1.1.5's 2 extra pens don't alter this. | Notability | High | `spec-goodnotes.md` §6; `spec-notability.md` §6; `spec-openleaf.md` §6 |
| **Highlighter** | Tie (Notability / Goodnotes) | **F/J:** Notability's PDF word-snap + behind-text ink ties Goodnotes' always-straight toggle, 3 widths, and 12 slots; OpenLeaf 1.1.4 is yellow-only (1.1.5 adds 5 colors, 1 width). | OpenLeaf | Medium | `spec-notability.md` §6; `spec-goodnotes.md` §6; `spec-openleaf.md` §6 |
| **Eraser** | Goodnotes | **F/J:** Erase Filter (Pen/Pencil/Highlighter/Tape), 3 modes, Auto-Deselect, and Scribble to Erase beat Notability's stroke-splitting partial eraser. | Notability | High | `spec-goodnotes.md` §6; `spec-notability.md` §6 |
| **Lasso** | Goodnotes | **F/J:** Type filters plus ink editing, recoloring, and layer-order beat Notability's dual lasso buttons; OpenLeaf selects ink only. | Notability | High | `spec-goodnotes.md` §7; `spec-notability.md` §7; `spec-openleaf.md` §6 |
| **Shapes & diagrams** | Notability | **F/J:** Ink Fill, Edit Points, polygons/stars, 5 arrowheads, and connector labels (Cloud) beat Goodnotes' faster Quick Diagramming; OpenLeaf has none. | Goodnotes | Medium | `spec-notability.md` §6; `spec-goodnotes.md` §6; `spec-openleaf.md` §22 |
| **Ruler & measuring** | Notability | **F/J:** Angle reading, 45°/90° snaps, line stamp, and calibrated length/area measuring (Cloud, iPad) beat Goodnotes' numeric ruler and OpenLeaf's Apple ruler. | Goodnotes | High | `spec-notability.md` §6; `spec-goodnotes.md` §6; `spec-openleaf.md` §6 |
| **Study tape** | Notability | **F/J:** 12 sizes, 9 patterns, eye toggle, and PDF export exclusion beat Goodnotes (opaque in PDFs) and OpenLeaf (no patterns, though box-drag & 38% export are smart). | Goodnotes | Medium | `spec-notability.md` §6; `spec-goodnotes.md` §6; `spec-openleaf.md` §6 |
| **Handwriting to text** | Notability | **F/J:** On-page conversion in 23 languages including Arabic/Hebrew RTL; Goodnotes works cross-platform without RTL; OpenLeaf 1.1.4 has none (1.1.5 copy-only). | Goodnotes | Medium | `spec-notability.md` §7–8; `spec-goodnotes.md` §7, §12 |
| **Editing handwriting** | Goodnotes | **F/J:** Word selection, text-like reflow, alignment, in-handwriting spellcheck (8 langs), and free Restyle (Apple) are unmatched. | Notability | High | `spec-goodnotes.md` §7; `spec-notability.md` §7 |
| **Math & graphs** | Goodnotes | **F/J:** Free Math Assist, Wolfram Solve/Teach Me ($11.99/yr), matrices, and live 2D graphs (Apple) beat Notability's static 2-function Cloud graphs and Pro math chat. | Notability | High | `spec-goodnotes.md` §7, §14; `spec-notability.md` §6, §9 |
| **Typed text & docs** | Notability | **F/J:** Checklists, quotes, 25-lang code blocks, RTL, TTS, and 3 saved styles work inside ink notes; Goodnotes separates tables/blocks into no-ink Text Docs. | Goodnotes | Medium | `spec-notability.md` §8; `spec-goodnotes.md` §8 |
| **Images** | Notability | **F/J:** Captions, text wrap, rounded corners, flip, 10-photo insert, and image-to-ink beat Goodnotes (no flip); OpenLeaf lacks crop/rotate and blackens transparent PNGs. | Goodnotes | High | `spec-notability.md` §7, §9; `spec-goodnotes.md` §9; `3-openleaf-reconciled-findings.md` |
| **Stickers & stickies** | Goodnotes | **F/J:** Collapsible rich-text stickies, Elements collections, and GIFs beat Notability's lined stickies; OpenLeaf has plain stickies only. | Notability | High | `spec-goodnotes.md` §9; `spec-notability.md` §9; `spec-openleaf.md` §7 |
| **Whiteboards** | Goodnotes | **F/J:** Multi-board files, minimap, and notebook conversion (iOS) beat Notability's single-board limit (despite dot-snapping); OpenLeaf is fixed 2400×1800. | Notability | High | `spec-goodnotes.md` §15; `spec-notability.md` §15; `spec-openleaf.md` §4 |
| **PDF markup** | Notability | **F/J:** Extra side margins, page-range import, dark invert, and word-snap highlighter solve real pain; Goodnotes wins on links/Define; OpenLeaf 1.1.5 adds TOC/links only. | Goodnotes | Medium | `spec-notability.md` §11; `spec-goodnotes.md` §11; `spec-openleaf.md` §10 |
| **Audio & replay** | Notability | **F/J/R:** Unlimited recording, stroke jumps, trim/split/Voice Boost, and MP3/MP4/M4A import (**R:** 100+ hr reliability) beat Goodnotes' 20-min free cap and no import. | Goodnotes | High | `spec-notability.md` §13; `online-notability.md` (S33); `spec-goodnotes.md` §13 |
| **Transcripts** | Notability | **F/J/R:** Post-hoc transcripts (imported audio too), speaker labels, ~109 langs beat Goodnotes' live-only 3-hr cap—**R/F:** WhistleOut failed and bugs are listed. | Goodnotes | Medium | `spec-notability.md` §13; `online-notability.md` (S31, S34); `spec-goodnotes.md` §13 |
| **AI** | Goodnotes | **F/J:** Handwriting AI (free Restyle/Spellcheck/Math Assist), page-editing Create Mode, clear credits, and ChatGPT/Claude docs beat Notability's opaque Plus limits and $79.99/yr Pro gate. | Notability | Medium | `spec-goodnotes.md` §14; `spec-notability.md` §14; `online-notability.md` |
| **Flashcards & quizzes** | Notability | **F/J/R:** AI quizzes (Folder Study, matching, blanks) and spaced-repetition flashcards + Anki import (**R:** Paperless X preferred them); Goodnotes Study Sets are manual/CSV. | Goodnotes | High | `spec-notability.md` §14; `spec-goodnotes.md` §14; `online-goodnotes.md` |
| **Sharing & live edit** | Notability | **F/J/R:** Live editing without a Pro paywall + Comments beat Goodnotes' Pro host gate ($35.99/yr), pending sync (**R:** Android Police noted manual refresh). | Goodnotes | Medium | `spec-notability.md` §16; `online-notability.md` (S32); `spec-goodnotes.md` §16 |
| **Presenting** | Notability | **F/J:** Hides library browsing from audience, picks split-view side, works on Mac, and adds laser tails; Goodnotes lacks Mac Presentation Mode. | Goodnotes | High | `spec-notability.md` §6, §10; `spec-goodnotes.md` §16, §20 |
| **Templates & covers** | Goodnotes | **F/J:** Per-page templates, page-1 covers, Dynamic Templates, and synced custom templates beat Notability's 1-per-note cap; OpenLeaf 1.1.5 adds un-synced templates. | Notability | High | `spec-goodnotes.md` §4; `spec-notability.md` §4; `spec-openleaf.md` §4 |
| **Export** | Notability | **F/J:** No free watermark, `.ntb` + audio `.zip` + RTF backup, page ranges, and tape exclusion beat Goodnotes' free watermark and disputed off-Apple native export. | Goodnotes | Medium | `spec-notability.md` §17; `spec-goodnotes.md` §17; `online-goodnotes.md` |
| **2026 additions** | Notability | **F/J:** Android app, Business/live collab, Classic return, calligraphy, measuring, Whiteboards, podcasts, and MCP AI; Goodnotes added Restyle, Layers, Quick Diagramming. | Goodnotes | High | `online-notability.md`; `online-goodnotes.md`; `online-openleaf.md` |
| **Value: Free ($0)** | OpenLeaf | **F/J:** Unlimited notes, iCloud sync, auto-backup, and search with zero ads/watermark (if audio/shapes/text aren't needed); Notability caps 5 notes vs Goodnotes' 3-file/watermark limits. | Notability | High | `spec-openleaf.md` §21; `spec-notability.md` §22; `spec-goodnotes.md` §22 |
| **Value: ~$12/yr** | Goodnotes | **F/J:** Essential ($11.99/yr) adds unlimited docs, conversion, Wolfram math, public links, and Family Sharing; Notability Lite ($11.99 sale/$14.99) drops conversion, AI, and Family Sharing. | Notability | High | `spec-goodnotes.md` §22; `spec-notability.md` §22 |
| **Value: One-time** | Goodnotes | **F/J:** Special Edition ($35.99) includes Family Sharing, Restyle, and math on Apple; Notability Classic ($39.99 web/$49.99 Store) costs more without Family Sharing (cross-platform). | Notability | Medium | `spec-goodnotes.md` §22; `spec-notability.md` §22 |
| **Value: Top plan** | Goodnotes | **F/J:** Pro ($35.99/yr) unlocks cross-platform sync, 50-user live edit, Create Mode, Layers, and 3 hrs/mo transcripts under half Notability Pro ($79.99 sale/$99.99), though Notability offers unlimited AI. | Notability | Medium | `spec-goodnotes.md` §22; `spec-notability.md` §22 |

---

## Standout features

| Feature | App | Only this app? | Why it matters | Plan needed |
|---|---|---|---|---|
| Ink reflow, spellcheck & Restyle | Goodnotes | Yes | Edit ink like text, fix typos in your hand, and neaten strokes locally | Free (Apple; reflow cross-platform) |
| Math Assist & Wolfram Solve/Teach Me | Goodnotes | Yes | Flags algebra errors live and explains step-by-step solutions | Assist: Free (iOS); Solve: Essential ($11.99/yr) |
| Page Layers (up to 5) | Goodnotes | Yes | Toggle or export tracing/answer layers over base PDFs | Pro ($35.99/yr; iPad/Mac) |
| Block Text Docs + mergeable tables | Goodnotes | Yes | Structured `/`-block docs alongside handwritten notebooks | Free (3-file cap); Essential+ unlimited |
| Multi-board Whiteboards + Minimap | Goodnotes | Yes | Navigate huge canvases easily and group related boards | Free (3-file cap) |
| Audio import + trim/Voice Boost | Notability | Yes (replay isn't) | Import MP3/M4A lectures, clean audio, jump via strokes | Free / Starter (5-note cap; Lite+ unlimited) |
| Calibrated length & area tool | Notability | Yes | Calibrate a plan once to measure real distances and areas | Free (Cloud, iPad to create) |
| Extra PDF margins & word-snap highlight | Notability | Yes | Add blank note space beside slides; snap highlights to text | Free / Starter |
| Read-only Claude/ChatGPT MCP link | Notability | Yes | Query your full library and transcripts in external AI | Plus ($15.99/yr) or Pro |
| AI flashcards, Folder Study & podcasts | Notability | Podcasts & AI cards: Yes | Turn folders into quizzes, Anki decks, or 6–15 min recaps | Quizzes/cards: Classic/Plus/Pro; Podcasts: Pro |
| Version history (7–90 days) | Notability | Yes | Restore overwritten pages or ink as a separate copy | Free 7d; Plus 30d; Pro 90d (Cloud) |
| GPL-3.0 open-source + any-Files backup | OpenLeaf | Yes | Auditable code, zero tracking, Drive/Nextcloud/USB backup | Free ($0) |
| Diagonal-box tape + 38% export | OpenLeaf | Yes | Cover paragraphs in one drag; keep ink readable in PDFs | Free ($0) |

---

## 3. What each app does better than both others

* **Goodnotes:** Handwriting intelligence (reflow, spellcheck, Restyle, Math Assist), flexible layouts (per-page templates, page-1 covers, Layers, multi-board whiteboards), and $11.99–$35.99/yr value.
* **Notability:** Audio study (import, trim, Voice Boost, post-hoc transcripts, AI flashcards/podcasts), PDF/measuring tools (margins, Smart Highlighter, length/area), secret presenting, and version history.
* **OpenLeaf:** Zero-cost privacy—unlimited notes, iCloud sync, any-Files backup, Seyès/exam templates, and smart tape with no account or ads.

## 4. What each app does worst

* **Goodnotes:** Gates cross-platform sync and live edit behind Pro ($35.99/yr), lacks version history, extra PDF margins, and audio import, and watermarks free exports.
* **Notability:** Expensive Pro AI ($79.99–$99.99/yr), opaque Plus quotas, forced Cloud move with elevated lost-note reviews (~11% of all sampled written reviews since September vs ~2% for Goodnotes), no Cloud note lock, and ad data sharing.
* **OpenLeaf:** No shapes, text boxes, audio, AI, sharing, PDF text selection, or nested folders; Mac/Vision Pro run only the iPad app; 1.1.4 ships a PIN bypass with fixes unmerged.

## 5. Best ideas to combine

* **Goodnotes:** Ink reflow/spellcheck/Restyle, Math Assist, per-tool 12-color palettes + Erase Filter, Layers, multi-board whiteboards + minimap, per-page templates/covers.
* **Notability:** Stroke-synced audio with import/transcripts, PDF margins + word-snap highlighter, calibrated measurement, AI quizzes/flashcards, version history, secret presenting.
* **OpenLeaf:** Zero-account GPL-3.0 storage, free any-Files backup, diagonal-box tape with translucent PDF export, realistic covers.

## 6. Mistakes found in the existing files

1. [spec-openleaf.md](file:///C:/Users/Raahil%20Russell/.t3/projects/notes/audit/spec-openleaf.md#L590) lists `Mac` under `Not in the app`, contradicting line 3 and [online-openleaf.md](file:///C:/Users/Raahil%20Russell/.t3/projects/notes/audit/online-openleaf.md#L13) (the iPad app runs on M1+ Macs and Vision Pro via App Store; only a native Mac build is absent).
2. [5-three-way-comparison.md](file:///C:/Users/Raahil%20Russell/.t3/projects/notes/audit/5-three-way-comparison.md#L131) restricts Goodnotes transcripts to "newer Apple devices", missing Dec 11, 2026 offline English transcription on eligible HP AI Windows PCs ([online-goodnotes.md](file:///C:/Users/Raahil%20Russell/.t3/projects/notes/audit/online-goodnotes.md#L17-L18)).
3. [5-three-way-comparison.md](file:///C:/Users/Raahil%20Russell/.t3/projects/notes/audit/5-three-way-comparison.md#L106-L112) omits Goodnotes' **Restyle**, **Scribble to Erase / Circle to Lasso**, and **Erase Filter** ([spec-goodnotes.md](file:///C:/Users/Raahil%20Russell/.t3/projects/notes/audit/spec-goodnotes.md#L194-L271)), understating its ink lead.
4. [5-three-way-comparison.md](file:///C:/Users/Raahil%20Russell/.t3/projects/notes/audit/5-three-way-comparison.md#L18) picks Notability for "Live group work" without noting Android Police's Aug 2026 test ([online-notability.md](file:///C:/Users/Raahil%20Russell/.t3/projects/notes/audit/online-notability.md#L139)) showing manual refresh was needed.
5. [online-goodnotes.md](file:///C:/Users/Raahil%20Russell/.t3/projects/notes/audit/online-goodnotes.md#L11) quotes `spec-goodnotes.md` §23 as listing `graph plotting` missing, though [spec-goodnotes.md](file:///C:/Users/Raahil%20Russell/.t3/projects/notes/audit/spec-goodnotes.md#L608-L617) already removed it.

## 7. Can't tell without using the apps

* **Ink latency, Pencil feel, and palm rejection:** No controlled benchmarks exist; user reports conflict.
* **AI & transcription accuracy:** Notability has a reviewer transcription failure and listed bugs; Goodnotes' Math Assist and Restyle accuracy on messy ink is untested.
* **Live sync & collab reliability:** Whether Notability Cloud updates live, or Goodnotes Turbo Sync / OpenLeaf multi-window sync drop edits.
* **Large-PDF speed, battery drain, and VoiceOver quality** in daily study.
