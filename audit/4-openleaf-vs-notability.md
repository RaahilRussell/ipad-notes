# OpenLeaf vs Notability

> A newer comparison that includes Goodnotes is in `5-three-way-comparison.md`.

28 December 2026. OpenLeaf facts come from its code (`a822e67`); Notability facts come from its official pages. Neither app was run, so nothing here judges writing feel, speed or reliability in use.

## Short answer
- **Notability has far more features:** audio, AI, typed text, shapes, collaboration and more platforms.
- **OpenLeaf's advantages:** it is free and open source, needs no account, has no limits on notes, can lock single notebooks or the whole app, and keeps data on your iPad or in your own iCloud.
- **OpenLeaf's lock can currently be bypassed** (see `3-openleaf-reconciled-findings.md`), so don't rely on it yet.

## Feature comparison
| Area | OpenLeaf | Notability |
|---|---|---|
| Price | Free, GPL-3.0 | Free for 5 notes; paid plans below |
| Devices | iPad only (18+) | iPhone, iPad, Mac, Vision Pro, Android, web; Windows app is aimed at recording meetings |
| Account | None | Needed for Notability Cloud |
| Folders | One level | Six levels |
| Trash | Kept until deleted by hand | 30 days |
| Paper | 12 papers, own templates, 14 covers | Rule, grid, dot, own templates; claims 20,000+ in its Gallery |
| Page sizes | A4, A5, Letter | Letter, Legal, Tabloid, A3-A7 |
| Whiteboard | Fixed size | Infinite canvas with connectors |
| Pens | 6 types | Pen, pencil, calligraphy pen; dashed and dotted lines, ink smoothing |
| Eraser, lasso, ruler | Yes | Yes; also measures length and area. No ruler on Mac or iPhone |
| Shapes, graphs, math | No | Yes |
| Typed text | Only in sticky notes | Text boxes, checklists, code blocks |
| Images | Yes | Yes; also stickers, GIFs, scanner |
| Study tape | Yes, 4 colors | Yes, 12 sizes and patterns |
| PDFs | Import, annotate, contents, links | Same basics (links not checked); also text selection, form filling |
| Page curl | Yes | Not found |
| Two notes side by side | No in-app view | Yes, on iPad |
| Presentation mode, laser pointer | No | Yes |
| Handwriting search | Yes, on device; lists notebooks only | Yes; also searches inside a note |
| Handwriting to text | Copies as text | Converts on the page |
| Audio synced to ink | No | Yes |
| Transcription | No | Plus and Pro; one-hour trial on Classic |
| AI summaries, quizzes, chat | No | Limited on Plus; full on Pro; chat is Pro only |
| Collaboration, share links | No | Yes |
| Import | PDF, ZIP, folders of PDFs | PDF, documents, slides, images, audio, Markdown |
| Export | PDF, PNG, print | PDF, JPEG, PNG, own format, audio |
| Sync | Your iPads, through your iCloud | All its platforms, through its cloud |
| Backup | Free; iCloud or any Files folder | Dropbox, Drive, OneDrive, Box, WebDAV; paid, iOS only |
| Version history | No | 7, 30 or 90 days by plan |
| Locks | Notebook or whole app, but can be bypassed | Folders only, and not with Notability Cloud |
| Tracking | None found in code | Policy says some profile, device, analytics and location data is "sold or shared" with advertising partners |
| Widgets, Siri, Shortcuts | Yes | Yes |
| Languages | 7 | 23 |

## Notability plans
| Plan | Shown now | Second price shown (apparently list) | Main limits |
|---|---|---|---|
| Starter | Free | - | 5 notes, 7-day history |
| Lite | $11.99/yr | $14.99 | Unlimited notes, 7-day history |
| Classic | $39.99 once on web | $49.99 on App Store | "Limited" AI, 7-day history; web price was announced as a sale |
| Plus | $15.99/yr | $19.99 | Limited AI and transcription, 30-day history |
| Pro | $79.99/yr | $99.99 | Unlimited quizzes and transcription, chat, 90-day history |
| Business / Business Pro | $60 / $180 per user per year | - | Team admin |

## Where the two Notability audits differed
| Point | Mine | Subagent | Settled |
|---|---|---|---|
| Widgets | Not confirmed | Yes | **Subagent.** Official article lists them for iOS and Mac |
| AI on Classic | None | Limited | **Subagent.** Official article: "Yes, with limits" |
| Classic price | Third parties only | $39.99 / $49.99 | **Subagent.** Official article confirms both |
| Encryption | No statement found | At rest and in transit | **Subagent.** Trust center says so; no end-to-end encryption claim found |
| Windows | Listed as a normal platform | Meeting recorder app | Its article describes recording meetings plus typed notes; full note-taking not confirmed |
| Transcription on Plus | Limited | Conflicting | **Unresolved.** Pricing page says limited, help article says unlimited |
| Minimum iOS | 18 | 18 | App Store says 18; the FAQ still says 17 |

The subagent's list was also more detailed. It added measuring limits, whiteboard limits, sharing caps, known issues and Android gaps. Neither audit found layers or library tags.

## Notability findings
1. **Moving to Notability Cloud means giving up locked folders**, while many newer features require Cloud.
2. **Advertising data sharing** is stated in the privacy policy. It says note content is not used for targeted ads, and that audio and Learn content are not used for AI training by third parties without consent.
3. **Official pages contradict each other** on transcription limits, minimum iOS version and which plans include handwriting recognition.
4. **Notes can be lost** if you sign out of your Apple Account before iCloud finishes uploading, according to its own help pages (subagent; not rechecked).
5. **Known issues it lists as ongoing:** failed transcriptions, some notes missing from search, PDF backgrounds not showing (subagent; not rechecked).
6. **Connecting Claude or ChatGPT exposes the whole library**, with no per-folder limit (subagent; not rechecked).

## Not verified
- AI usage limits on Plus. Press reports say 400 quizzes and 100 YouTube conversions a month.
- Google Play rating and data safety details.
- The last third of Notability's privacy policy was only summarized, not read in full.
