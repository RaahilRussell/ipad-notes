# OpenLeaf: two audits compared, and combined findings

Commit `a822e67`. Mine is the coordinator pass; the other is an independent subagent (Gemini) that did not see mine.
Everything below comes from reading code. The app was never built or run.

> **Update, 28 December 2026:** the developer's branch `gelistirme/faz-1` (18 December) says it fixes findings 1, 2, 5, 7 and 11. It is not merged or released, so the App Store version (1.1.4) still has 1, 2, 5 and 7 as far as its changelog shows. I confirmed the branch and its commits exist, but did not test the fixes.
>
> That branch also fixes a serious bug both audits missed: if the library list could not be read, for example just after a restart, the app could open empty and then save over the real list.

## Do the feature lists agree?
Yes on every major feature and every major absence: no shape tools, text boxes, audio, AI, collaboration, infinite canvas, nested folders, version history or iPhone app.

| Point | Mine | Subagent | Settled from code |
|---|---|---|---|
| PDF text search | Only documents imported as PDFs | Implied any PDF text | Mine: PDFs inserted into a notebook are not searched (`Models.swift:385`) |
| Transparent PNGs | Suspected black background | Confirmed black | Opaque canvas with no white fill (`PageImages.swift:62-68`); very likely, not run |
| Onboarding tour, What's New, migration guide | Missed | Listed | Present; missing from my list |
| ZIP safety checks, dark-mode ink adaptation | Missed | Listed | Present; missing from my list |
| Two-window ink loss, template/PDF sync faults, delete without confirmation | Found | Missed | Present in code |
| Blank page after PDF sync, failed-template silence, unsafe PDF fallback | Missed | Found | Present in code |

## Combined findings
"Both" means each audit found it separately.

### High
1. **Anyone holding the open app can get into locked notebooks (both).** Setting an OpenLeaf PIN never asks for Face ID or the passcode (`LibraryView.swift:166-167`, `PinLock.swift:154-158`). The new PIN then opens every locked notebook. Fix: authenticate before allowing a first PIN.
2. **The same page open in two windows can lose ink (mine).** Each window saves its whole drawing and does not reload the other's local changes (`Canvas.swift:1529-1551`). The last save wins. Needs a device test.
3. **PDF changes on two iPads can point pages at the wrong PDF page (mine).** Pages refer to positions in one shared `source.pdf`; on conflict the local file wins (`SyncApply.swift:288-291`). Needs a two-device test.

### Medium
4. **An open notebook can stay blank after its PDF syncs (subagent).** If the notebook record arrives before the file, an empty PDF is loaded and never refreshed until reopened (`DocumentView.swift:186-189`, `LibrarySync.swift:281-303`).
5. **Adding pages can discard an unreadable PDF (subagent).** If the existing `source.pdf` is missing or cannot be opened, a new empty one replaces it (`PDFSupport.swift`, `appendPDF`). A file still syncing could trigger this.
6. **Transparent images probably turn black (both).** See the table above.
7. **"Delete forever" has no confirmation (mine)** (`LibraryView.swift:687`), and works on locked notebooks without unlocking.
8. **Template pages lose their identity on a second iPad (mine).** `templatePages` is not synced, so changing the paper there skips those pages (`LibrarySync.swift:45-54`).
9. **Manual backup builds the whole library in memory (both)** and may crash with large libraries (`Backup.swift:43-60`).
10. **Tests cover logic only (both).** Eight standalone Mac scripts; nothing for the canvas, screens or live sync, and no CI.

### Low
11. A locked notebook's title shows in the home-screen icon menu (both) (`OpenLeafApp.swift:58-60`).
12. Locks do not encrypt files (both). Handwriting in locked notebooks is also stored as plain text in the search index (subagent) (`InkSearch.swift:83`).
13. Moving the iPad clock forward skips the wrong-PIN delay (both) (`PinCode.swift:53-84`).
14. Replaced templates stay in `source.pdf`, so it keeps growing (both).
15. If a custom template fails while creating a notebook, no error is shown (subagent) (`LibraryView.swift:284`).
16. A duplicated page is not searchable until the notebook is next edited or the app restarts (subagent) (`Models.swift:572-591`).
17. Undo history clears on page change; image changes cannot be undone (both, in part).

### Not counted as a bug
- The subagent flagged `aps-environment = development`. That is Xcode's normal default and is replaced when an App Store build is signed.

## Documentation errors
- README says 8 covers and 11 papers; the code has 14 and 12. It also omits locks, handwriting search, custom templates and widgets.
- README says "iPadOS / iOS 18"; the app is iPad only.
- The website says iPad sync is coming; it has shipped.
- `appstore/REVIEW-NOTES.md` says "no network requests" and describes a bottom toolbar; both are outdated.
