# OpenLeaf: online research addendum

Research date: **28 December 2026**. Supplements [spec-openleaf.md](file:///C:/Users/Raahil%20Russell/.t3/projects/notes/audit/spec-openleaf.md) and [3-openleaf-reconciled-findings.md](file:///C:/Users/Raahil%20Russell/.t3/projects/notes/audit/3-openleaf-reconciled-findings.md) (which reflect `main` commit `a822e67`, 12 December 2026).

Labels used below: **official** (developer/Apple/repo docs or code), **tested by reviewer** (directly queried/observed by this researcher on 2026-12-28), **user report** (unverified review or forum post; count of independent reports noted).

---

## 1. Corrections to the existing spec

| Old line (existing spec / audit) | New fact | Label | Source URL & date |
|---|---|---|---|
| `Version 1.1.5 (build 14), commit a822e67.` ([spec-openleaf.md](file:///C:/Users/Raahil%20Russell/.t3/projects/notes/audit/spec-openleaf.md#L3)) | **1.1.5 is unreleased.** The latest App Store version is **1.1.4** (released 2026-12-06). Build 14 was first set for 1.1.4 in PR #24 (`7cee4fa`), and `MARKETING_VERSION` was bumped to 1.1.5 in `project.pbxproj` while `CURRENT_PROJECT_VERSION` stayed `14`. | official | [App Store](https://apps.apple.com/us/app/openleaf-notes/id6832556915) (2026-12-06, checked 2026-12-28); [DEVELOPMENT_STATUS.md](https://github.com/biggypanda/openleaf/blob/gelistirme/faz-1/DEVELOPMENT_STATUS.md) (2026-12-18) |
| `iPad only, iPadOS 18+.` / `Not in the app: ... Mac ...` ([spec-openleaf.md](file:///C:/Users/Raahil%20Russell/.t3/projects/notes/audit/spec-openleaf.md#L3), [L590](file:///C:/Users/Raahil%20Russell/.t3/projects/notes/audit/spec-openleaf.md#L590)) | While the Xcode target is iPad-only (`TARGETED_DEVICE_FAMILY = 2`), Apple's App Store listing exposes the iPad app on **iPad (iPadOS 18.0+)**, **Mac (macOS 15.0+ with M1+)**, and **Apple Vision (visionOS 2.0+)**. | official | [App Store](https://apps.apple.com/us/app/openleaf-notes/id6832556915) (checked 2026-12-28); [project.pbxproj](https://github.com/biggypanda/openleaf/blob/main/OpenLeaf.xcodeproj/project.pbxproj) (2026-12-12) |
| `Setting a first PIN doesn't ask who you are, which is the bypass listed as finding 1.` ([spec-openleaf.md](file:///C:/Users/Raahil%20Russell/.t3/projects/notes/audit/spec-openleaf.md#L507); [reconciled findings #1](file:///C:/Users/Raahil%20Russell/.t3/projects/notes/audit/3-openleaf-reconciled-findings.md#L22)) | Not reported in any GitHub Issue and still present on `main` (`a822e67`) and App Store `1.1.4`, **but fixed on unmerged branch `gelistirme/faz-1`** (`1c82b64`): setting/changing a PIN requires auth, lock overlays live in a separate window (`CoverWindow.swift`), and locked-notebook rename/trash/delete/backup actions require unlocking. | official | [1c82b64](https://github.com/biggypanda/openleaf/commit/1c82b64) (2026-12-17); [SECURITY.md](https://github.com/biggypanda/openleaf/blob/gelistirme/faz-1/SECURITY.md) (2026-12-18) |
| Reconciled findings #2 (two-window ink loss), #5 (overwrite unreadable PDF), #7 (permanent delete without confirmation), #11 (locked titles in quick actions) ([3-openleaf-reconciled-findings.md](file:///C:/Users/Raahil%20Russell/.t3/projects/notes/audit/3-openleaf-reconciled-findings.md#L23-L35)) | All four are **addressed on `gelistirme/faz-1`** (unmerged/unreleased): single-window-per-notebook routing (`b0ca9b0`, untested on device), refusing to overwrite unreadable PDFs (`ac0b66d`), delete confirmation + lock check (`d77693c`, `1c82b64`), and hiding locked titles in widgets/quick actions/Shortcuts (`1c82b64`). Locked titles in the Library remain visible by design. | official | [CHANGELOG.md](https://github.com/biggypanda/openleaf/blob/gelistirme/faz-1/CHANGELOG.md) (2026-12-18); [DEVELOPMENT_STATUS.md](https://github.com/biggypanda/openleaf/blob/gelistirme/faz-1/DEVELOPMENT_STATUS.md) (2026-12-18) |
| `Eight standalone Mac scripts ... no CI.` ([3-openleaf-reconciled-findings.md](file:///C:/Users/Raahil%20Russell/.t3/projects/notes/audit/3-openleaf-reconciled-findings.md#L32)) | `gelistirme/faz-1` fixes `BackupEngineCheck` (broken since 1.1.4) and adds `Tests/IndexFileCheck` (**9** Mac check scripts total), plus a simulator benchmark (`Benchmark.swift`, `-OLBenchSeed`/`-OLBench`). Still no XCTest/UI tests and no CI (`.github/` absent). | official | [TESTING.md](https://github.com/biggypanda/openleaf/blob/gelistirme/faz-1/TESTING.md) (2026-12-18); [Repo root](https://github.com/biggypanda/openleaf/tree/main) (checked 2026-12-28) |
| `The website says iPad sync is coming; it has shipped.` ([3-openleaf-reconciled-findings.md](file:///C:/Users/Raahil%20Russell/.t3/projects/notes/audit/3-openleaf-reconciled-findings.md#L49)) | **Live website updated on 2026-12-18**: [openleafnotes.com](https://openleafnotes.com/) now documents iPad sync, notebook lock, PIN, vertical paging, and Seyès paper. However, the live site **still says "under eight covers"** (app has 14), and [yigittuccar.com](https://yigittuccar.com/) still says `Live on the App Store · v1.1.1`. | tested by reviewer / official | [openleafnotes.com](https://openleafnotes.com/) (2026-12-18, checked 2026-12-28); [yigittuccar.com](https://yigittuccar.com/) (checked 2026-12-28) |

---

## 2. Changes since commit `a822e67`

- **`main` branch has 0 new commits** since `a822e67` (2026-12-12). (**official**, [GitHub commits](https://github.com/biggypanda/openleaf/commits/main), checked 2026-12-28)
- **Branch `gelistirme/faz-1` adds 20 commits ahead of `main`**, committed 2026-12-17 to 2026-12-18 and pushed to GitHub on 2026-12-18T19:49:35Z (not yet merged or released). Note: `DEVELOPMENT_STATUS.md` in `475306a` describes `gelistirme/faz-1` as "local only", written 1 minute before the push. (**official**, [compare main...gelistirme/faz-1](https://github.com/biggypanda/openleaf/compare/main...gelistirme/faz-1), 2026-12-18)
  - **Data safety (`953c81e`–`ac0b66d`, 2026-12-17):** Protected mode + recovery UI when `index.json` or `folders.json` is unreadable (`IndexFile.swift`); move unreadable `.drawing` ink aside before saving; refuse overwriting unreadable `source.pdf`; fix `BackupEngineCheck` compilation. (**official**, [CHANGELOG.md](https://github.com/biggypanda/openleaf/blob/gelistirme/faz-1/CHANGELOG.md), 2026-12-18)
  - **Locks & PIN (`ea99950`–`1c82b64`, 2026-12-17):** Require auth to set/change PIN or turn off app lock; dedicated overlay window (`CoverWindow.swift`) above sheets/pickers; lock checks on rename/trash/delete/backups; 120-second local-only clipboard expiry for copied text from locked notebooks; keep locked whiteboard sync conflict copies locked; prevent auto-enabling folder backup after restore when locked notebooks exist. (**official**, [1c82b64](https://github.com/biggypanda/openleaf/commit/1c82b64), 2026-12-17)
  - **Backups (`8674c36`–`d77693c`, 2026-12-17):** Copy single notebook out of an automatic backup ("Kopya al"); refuse incomplete restores; off-main-thread manual `.openleafyedek` backup/restore with progress overlay; confirmation dialog on permanent delete; persistent save-failure warning banner. (**official**, [CHANGELOG.md](https://github.com/biggypanda/openleaf/blob/gelistirme/faz-1/CHANGELOG.md), 2026-12-18)
  - **Multi-window (`b0ca9b0`, 2026-12-18):** `OpenEditors.swift` registry opens each notebook in at most one window, flushes all editors on sync, and routes links/Shortcuts per window. Marked **untested on a real iPad**. (**official**, [b0ca9b0](https://github.com/biggypanda/openleaf/commit/b0ca9b0), 2026-12-18)
  - **Performance (`8e961b0`–`9a77e44`, 2026-12-18):** Coalesced index/folder writes and 0.4 s sync snapshot diffs; off-main-thread neighbor PDF prefetching with 0.3x quick previews; benchmark (`Benchmark.swift`) & signposts (`Perf.swift`). On a real M4 iPad Pro (45 notebooks, 1,234 pages, sync on): 20 saves dropped from **277 ms to 14.6 ms** (main-thread per save **13.6 ms to 0.03 ms**). (**official**, [DEVELOPMENT_STATUS.md](https://github.com/biggypanda/openleaf/blob/gelistirme/faz-1/DEVELOPMENT_STATUS.md), 2026-12-18)
  - **Website & docs (`bd2a346`–`475306a`, 2026-12-18):** Updated [openleafnotes.com](https://openleafnotes.com/) + JSON-LD + sitemap `lastmod` (live on 2026-12-18); added `ARCHITECTURE.md`, `CHANGELOG.md`, `DEVELOPMENT_STATUS.md`, `ROADMAP.md`, `SECURITY.md`, `TESTING.md`. (**official**, [475306a](https://github.com/biggypanda/openleaf/commit/475306a), 2026-12-18)
- **Live App Store listing metadata** was supplemented by developer replies to 4 US reviews on **2026-12-10** (signed `– The OpenLeaf team`). (**official**, [App Store](https://apps.apple.com/us/app/openleaf-notes/id6832556915), 2026-12-10)

---

## 3. Version timeline

First commit on `main`: `eb8fec9` (`2026-11-06T10:15:24Z`, originally named **Yaprak**; repo created `2026-11-07T03:58:20Z`; renamed to **OpenLeaf** in `6f29bec` on `2026-11-09`). Release rhythm was rapid: **9 App Store releases in 27 days** (Nov 10 – Dec 6, 2026), averaging one release every ~3 days, then a pause after 1.1.4 while 1.1.5 and Phase 1 stability work were built. (**official / tested by reviewer**, [GitHub commits](https://github.com/biggypanda/openleaf/commits/main), [App Store Version History](https://apps.apple.com/us/app/openleaf-notes/id6832556915), [CHANGELOG.md](https://github.com/biggypanda/openleaf/blob/gelistirme/faz-1/CHANGELOG.md), checked 2026-12-28)

| Version | Git date / tag | App Store release (UTC) | Key highlights | Label |
|---|---|---|---|---|
| 1.0 | 2026-11-09 (`b177e55`) | 2026-11-10 18:11 | Initial iPad release: PencilKit, partial eraser, sticky notes, images, PDF import/export, zoom, Pencil Pro radial menu, manual backup (EN/TR) | official |
| 1.0.1 (b4) | 2026-11-10 (`b02d73c`) | 2026-11-11 16:13 | Empty library on fresh install with Create / Import PDF buttons | official |
| 1.0.2 (b5) | 2026-11-11 (`16c56b8`) | 2026-11-11 21:58 | German localization; cover title auto-shrink | official |
| 1.0.3 (b6) | 2026-11-12 (`d0dac4a`) | 2026-11-13 20:17 | Tape tool, 7 study/planner templates, ruler, rating prompt, async PDF text extraction | official |
| 1.1 (b7–8) | 2026-11-17 (`b4dcf29`, `22f26e5`) | 2026-11-17 20:02 | Auto backup (iCloud / Files folder), top toolbar, light/dark themes, 6 holiday covers, custom pen colors, ES/FR/IT/PT-BR, tour | official |
| 1.1.1 (b9–10) | 2026-11-17 (`bfc8587`, `b6ae192`) | 2026-11-18 18:16 | Fix library long-press card-hang bug (from `r/OpenLeafNotes`), crash/save/corruption safeguards | official |
| 1.1.2 (b11) | 2026-11-20 (`0fe876f`) | 2026-11-21 19:50 | App Lock (Face ID/passcode), append PDF pages, bookmarks, go-to-page, drag/paste images, Home Screen quick actions | official |
| 1.1.3 (b12–13) | 2026-11-28 (`4ffc705`, tag `v1.1.3`) | 2026-11-30 00:14 | Bulk migration (ZIP/folder/PDFs from GoodNotes/Notability), rename notebook (#14), lock images, sharper PDF page turns | official |
| **1.1.4** (b14) | 2026-11-29 (`7cee4fa`) | **2026-12-06 16:22** | **Current live App Store version**: iCloud CKSyncEngine sync, Vision handwriting search, notebook lock (#18), 6-digit PIN (#19), vertical page turn (#13), Seyès paper | official |
| 1.1.5 (b14) | 2026-12-12 (`a822e67` on `main`) | *Not released* | Widgets, Control Center quick note, App Intents/`openleaf://`, custom templates, copy handwriting as text, PDF TOC/links, finger undo/redo, 6 highlighter colors, felt-tip/crayon pens, date stamp, in-app Privacy screen | official |
| Phase 1 (`gelistirme/faz-1`) | 2026-12-18 (`475306a`) | *Not merged / released* | Data safety, lock/PIN bypass fixes, multi-window support, backup safety, save/PDF performance, project docs | official |

---

## 4. Open issues and requests

All **3 open issues** on GitHub (out of 7 total non-PR issues; #14, #15, #18, #19 are closed) are feature requests; **no bug reports are open on GitHub**, and the lock bypass from `3-openleaf-reconciled-findings.md` was never filed as a public issue. (**official / tested by reviewer**, [GitHub Issues](https://github.com/biggypanda/openleaf/issues?q=is%3Aissue), checked 2026-12-28)

| # / Source | Title / Request | Status & notes | Label | URL & date |
|---|---|---|---|---|
| GitHub #13 | Add continuous vertical scrolling between notebook pages (by `s-ingale`) | **Open.** Partially addressed by pull-to-turn in PR #25 (v1.1.4); moved to Phase 2 of roadmap. | official | [Issue #13](https://github.com/biggypanda/openleaf/issues/13) (2026-11-24) |
| GitHub #30 | Make vertical page mode continuously scroll like Goodnotes/PDF readers (by `s-ingale`) | **Open.** Follow-up to #13 criticizing the 80 pt pull-to-turn threshold; planned for Phase 2 with 10–1000 page memory tests. | official | [Issue #30](https://github.com/biggypanda/openleaf/issues/30) (2026-12-07) |
| GitHub #28 | REQ/Wish: Nextcloud / Webdav sync / backup (by `psyca`) | **Open.** Wants editable note sync/backup to self-hosted Nextcloud without iCloud. Roadmap Phase 5 plans to test Nextcloud Files folder first. | official | [Issue #28](https://github.com/biggypanda/openleaf/issues/28) (2026-12-06) |
| Roadmap Phases 2–6 | Developer's own backlog (beyond open issues) | **Phase 2:** continuous scroll, image crop/rotate/opacity, highlighter opacity, PDF page rotation & range/layer export. **Phase 3:** text boxes, tags, nested folders, shapes, left-handed mode. **Phase 5:** spaced-repetition flashcards, exam countdown, audio, WebDAV. **Phase 6:** iPhone/Mac architecture proposal. | official | [ROADMAP.md](https://github.com/biggypanda/openleaf/blob/gelistirme/faz-1/ROADMAP.md) (2026-12-18) |
| Remaining Phase 1 audit bugs | Open known issues in `DEVELOPMENT_STATUS.md` | PDF export/print renders on main thread; scanned PDFs re-extract text on main thread every launch; auto-backup is single-mirror (no history); sticky note/image/tape sync conflicts overwrite with server copy; iCloud sign-out drops merge bases; light-mode contrast, VoiceOver wrong-PIN announcement, tour large-text overflow, FR/TR pronoun mix. | official | [DEVELOPMENT_STATUS.md](https://github.com/biggypanda/openleaf/blob/gelistirme/faz-1/DEVELOPMENT_STATUS.md) (2026-12-18) |

---

## 5. What users report

**App Store ratings & written reviews (checked 2026-12-28 via iTunes Lookup/RSS API across 46 storefronts):**
- Available in all 46 tested storefronts (`us, tr, de, gb, fr, es, it, br, ca, au, jp, kr, nl, se, ch, at, pl, in, mx, ru, be, dk, fi, no, pt, ie, nz, sg, hk, tw, ae, sa, za, ar, cl, co, id, my, ph, th, vn, cz, gr, hu, ro, ua`). Sum of ratings across these 46 storefronts: **76 ratings** (biggest markets: DE 4.68 from 22, US 5.0 from 12, TR 5.0 from 9, FR 5.0 from 6, ES 5.0 from 4; 19 storefronts had ≥1 rating, 27 had 0). (**tested by reviewer**, [iTunes Lookup API](https://itunes.apple.com/lookup?id=6832556915&country=us), 2026-12-28)
- **11 independent written App Store reviews** found across the 46 storefronts (4 US, 3 DE, 2 TR, 2 FR), all 5-star (lower ratings exist without written text in DE, IN, JP, CZ, TH, BR — lowest BR 3.0 from 1 rating):
  - **Praise:** Genuinely free with no ads/paywall/account (4 independent reports: `kikkydoll`, `JaayC5`, `bilipp_`, `rhn07`); student-friendly and clean/smooth UI (5 independent reports: `Shafatishtiak`, `qais8r`, `cam.armd`, `JulesHamdann`, `Faustin :3`); clear A4/page boundaries for printing/exporting without cutoffs (1 report: `JaayC5`, v1.1.2, 2026-11-24); open-source transparency (1 report: `qais8r`, v1.0.3, 2026-11-13). (**user report**, [App Store US/DE/TR/FR](https://apps.apple.com/us/app/openleaf-notes/id6832556915), 2026-11-11 to 2026-12-13)
  - **Complaints / feature requests in reviews:**
    1. Wanted to lock photos/PDFs in place (`JaayC5`, v1.1.2, 2026-11-24 — shipped in 1.1.3; developer replied 2026-12-10). (**user report**)
    2. Wanted clearer documentation on data handling/compromise exposure (`JaayC5`, v1.1.2, 2026-11-24 — developer added in-app Privacy screen in 1.1.5 and `SECURITY.md` in `gelistirme/faz-1`). (**user report**)
    3. Wanted multiple highlighter colors (`rhn07`, DE, v1.1.2, 2026-11-29 — implemented on `main` in PR #27 for 1.1.5, not yet on App Store). (**user report**)
    4. App "not yet 100% finished" though very promising after FreeNotes went paid (`JulesHamdann`, FR, v1.1.2, 2026-11-29). (**user report**)

**Reddit & wider web coverage:**
- **Reddit:** Official community `r/OpenLeafNotes` (moderated by developer `u/pandathefatone`) plus posts on `r/AppleNotesGang`, `r/IMadeThis`, and `r/Students`. Direct Reddit fetches were blocked (see *Still unknown*), so independent user comment counts inside threads could not be verified; web search snippets confirm at least **1 independent user bug report** (`1xylqp9`, "Annoying bug in library view" where long-pressing a card made it jump/hang, fixed in 1.1.1 per `89aa6d3`) and **1 user request** for Seyès paper (`b12b178` commit notes it was requested on `r/openleafnotes`). In thread `1yov5i0`, the developer explained a pause in updates by announcing work on **"OpenLeaf 2.0"** (teasing widgets, Control Center quick note, custom templates, highlighter colors, copy handwriting as text — features that landed in git as **1.1.5**). (**user report / official**, [r/OpenLeafNotes](https://www.reddit.com/r/OpenLeafNotes/), [1xylqp9](https://www.reddit.com/r/OpenLeafNotes/comments/1xylqp9/annoying_bug_in_library_view/), [1yov5i0](https://www.reddit.com/r/OpenLeafNotes/comments/1yov5i0/no_updates_for_a_while_heres_why_im_working_on/), [b12b178](https://github.com/biggypanda/openleaf/commit/b12b178), checked 2026-12-28)
- **Hacker News / Product Hunt / YouTube / Tech blogs:**
  - **Hacker News:** 0 submissions for `biggypanda/openleaf` (only HN hit `49294566` from 2026-08-14 is an unrelated LaTeX/Obsidian tool `vicky157/openleaf`). (**tested by reviewer**, [HN Algolia](https://hn.algolia.com/api/v1/search?query=openleaf), 2026-12-28)
  - **Product Hunt:** Not found. (**tested by reviewer**, 2026-12-28)
  - **YouTube / Blogs:** No verified video walkthroughs or blog reviews of OpenLeaf Notes found (excluded unrelated Etsy "Openleaf" GoodNotes planners and Overleaf content; a search snippet for `stadt-bremerhaven.de` redirected to an unrelated PDF tool). (**tested by reviewer**, 2026-12-28)
  - **AlternativeTo:** Listed at [alternativeto.net/software/openleaf-notes/about/](https://alternativeto.net/software/openleaf-notes/about/) (confirmed via search redirect; direct page fetch returned HTTP 403). (**tested by reviewer**, 2026-12-28)

**Unrelated "OpenLeaf" projects excluded:** `OpenLeaf` public-domain Flutter book reader by Festus Olusegun (App Store); `vicky157/openleaf` (LaTeX/Obsidian on HN); `AashishRichhariya/openleaf` / `openleaf.xyz` (web notepad); `Demfier/openleaf` (Overleaf citation extension); `axel-slid/openleaf` (LaTeX studio); `openleaf.co` / `openleaf.tech`. (**tested by reviewer**, 2026-12-28)

---

## 6. Project health and developer

- **Developer:** **Yiğit Tüccar** (`biggypanda` on GitHub, `u/pandathefatone` on Reddit, `YIGIT TUCCAR` on App Store). Computer Science B.Sc. student at SRH University in Heidelberg, Germany (started Oct 2026; originally from Istanbul, Turkey). Also authors *FreeMyMacOS* and upcoming *Pomi* / *Haarme*. (**official**, [GitHub profile](https://api.github.com/users/biggypanda), [yigittuccar.com](https://yigittuccar.com/), checked 2026-12-28)
- **Funding & monetization:** Self-funded spare-time student project. Explicitly **100% free forever**, no ads, no IAP, no subscriptions, no accounts, and no donation/sponsor links found on GitHub, App Store, or [openleafnotes.com](https://openleafnotes.com/). (**official**, [ROADMAP.md](https://github.com/biggypanda/openleaf/blob/gelistirme/faz-1/ROADMAP.md), [yigittuccar.com/openleaf/](https://yigittuccar.com/openleaf/), checked 2026-12-28)
- **Repository metrics (2026-12-28):** **16 stars**, **1 fork** (`znordan2/openleaf`, created 2026-12-03, no ahead commits), **0 watchers**, **1 contributor** (`biggypanda`, 115 commits on `main`), **24 closed/merged PRs** (all by `biggypanda`), **0 GitHub Discussions** (disabled), **0 CI workflows**. Code commits frequently list `Co-Authored-By: Claude Opus 5.5` (plus `Claude Fable 5.2` on two 1.1.1 commits). (**tested by reviewer / official**, [GitHub API](https://api.github.com/repos/biggypanda/openleaf), 2026-12-28)
- **Maintenance:** Very active from Nov 6 to Dec 18, 2026, though `gelistirme/faz-1` (2026-12-18) and `main` 1.1.5 (`a822e67`, 2026-12-12) have not yet been merged or submitted to the App Store as of 2026-12-28. Note that App Store replies use `"– The OpenLeaf team"` despite being a solo developer. (**official / tested by reviewer**, [DEVELOPMENT_STATUS.md](https://github.com/biggypanda/openleaf/blob/gelistirme/faz-1/DEVELOPMENT_STATUS.md), 2026-12-18)

---

## 7. Privacy and licence

- **Licence:** **GPL-3.0** (`GNU General Public License v3.0`), Copyright (C) 2026 `biggypanda` — derived works distributed must publish source under GPL-3.0 so derivatives remain free. (**official**, [LICENSE](https://github.com/biggypanda/openleaf/blob/main/LICENSE), checked 2026-12-28)
- **App Store Privacy Label:** **Data Not Collected**. Points to [PRIVACY.md on `main`](https://github.com/biggypanda/openleaf/blob/main/PRIVACY.md). (**official**, [App Store](https://apps.apple.com/us/app/openleaf-notes/id6832556915), checked 2026-12-28)
- **Privacy policy discrepancy:** `PRIVACY.md` on `main` is dated **23 November 2026** and omits handwriting search, PIN Keychain hashing, and the non-encryption disclaimer. The live web policy at [openleafnotes.com/privacy](https://openleafnotes.com/privacy) and `PRIVACY.md` on `gelistirme/faz-1` are updated to **18 December 2026** and explicitly state:
  - No servers, accounts, ads, analytics, or trackers; website uses no cookies/analytics (browser local storage for language/theme only).
  - Sync uses user's own private CloudKit database; auto-backup uses user's iCloud or Files folder (off by default).
  - Handwriting search runs locally on-device.
  - OpenLeaf PIN stores a salted PBKDF2-SHA256 hash in the device-only Keychain (not backed up or synced via iCloud Keychain); iPad passcode can reset it.
  - **Locks hide UI content only and do not encrypt notebook files**; locked notebooks are included unencrypted in backups and iCloud sync.
  (**official**, [openleafnotes.com/privacy](https://openleafnotes.com/privacy), [SECURITY.md](https://github.com/biggypanda/openleaf/blob/gelistirme/faz-1/SECURITY.md), 2026-12-18)

---

## 8. Still unknown

- **Full Reddit post bodies, comment threads, upvote counts, and `r/OpenLeafNotes` subscriber count:** `reddit.com/*.json` returned HTTP 403, `*.rss` returned HTTP 429/404, `old.reddit.com` served a logged-out shell without post listings, Arctic Shift failed (redirect loop / HTTP 500), and Wayback CDX timed out on `reddit.com/r/OpenLeafNotes/*`. Only thread URLs and search summaries were reachable.
- **AlternativeTo user reviews/likes:** [alternativeto.net/software/openleaf-notes/about/](https://alternativeto.net/software/openleaf-notes/about/) returned HTTP 403.
- **Exact global App Store rating count & install numbers:** Apple does not publish download counts; we queried 46 major storefronts (76 ratings total), leaving smaller/remaining App Store countries unchecked.
- **Real-device behavior of `gelistirme/faz-1` multi-window and two-iPad sync:** Marked untested by the developer in `DEVELOPMENT_STATUS.md` (2026-12-18).
- **Exact release schedule for App Store v1.1.5 / Phase 1:** Maintainer had not decided release timing as of 2026-12-18.

---

## 9. Sources

- GitHub repository, commits, issues, PRs, branches, releases: https://github.com/biggypanda/openleaf (API & web checked 2026-12-28)
- `gelistirme/faz-1` docs (`DEVELOPMENT_STATUS.md`, `ROADMAP.md`, `CHANGELOG.md`, `SECURITY.md`, `TESTING.md`, `PRIVACY.md`): https://github.com/biggypanda/openleaf/tree/gelistirme/faz-1 (2026-12-18, checked 2026-12-28)
- App Store listing & iTunes Lookup/RSS API: https://apps.apple.com/us/app/openleaf-notes/id6832556915 and `https://itunes.apple.com/lookup?id=6832556915&country=...` (checked 2026-12-28)
- Project website & privacy policy: https://openleafnotes.com/ and https://openleafnotes.com/privacy (updated 2026-12-18, checked 2026-12-28)
- Developer portfolio: https://yigittuccar.com/ and https://yigittuccar.com/openleaf/ (checked 2026-12-28)
- Reddit (via web search; direct fetch blocked): https://www.reddit.com/r/OpenLeafNotes/, https://www.reddit.com/r/OpenLeafNotes/comments/1yov5i0/no_updates_for_a_while_heres_why_im_working_on/, https://www.reddit.com/r/OpenLeafNotes/comments/1xylqp9/annoying_bug_in_library_view/, https://www.reddit.com/r/OpenLeafNotes/comments/1xwjcx8/welcome_to_ropenleafnotes_start_here/, https://www.reddit.com/r/OpenLeafNotes/comments/1y8v1mv/openleaf_113_is_live_moving_from_another_app_is/, https://www.reddit.com/r/AppleNotesGang/comments/1xxdrlg/ipad_free_openleaf_a_handwriting_notes_app_with/ (checked 2026-12-28)
- AlternativeTo (redirect verified; page 403): https://alternativeto.net/software/openleaf-notes/about/ (checked 2026-12-28)
- Hacker News Algolia API: https://hn.algolia.com/api/v1/search?query=openleaf (checked 2026-12-28)
