# Notability audit (Ginger Labs), as of 2026-12-28

**Key to sources**
- `H/<id>` = `https://support.gingerlabs.com/en-us/articles/<id>`
- `B/<slug>` = `https://blog.notability.com/post/<slug>`
- **AS** = https://apps.apple.com/us/app/notability-ai-notes-study/id360593530
- **PR** = https://notability.com/pricing

**Key to tags**
- "Cloud" means the feature needs a Notability Cloud library rather than a legacy iCloud one.
- A line with no plan or platform tag means the source stated no restriction. It does not prove the feature is in every plan or on every platform.
- **[3P]** marks a third-party source.

**Method:** pages were read through a web-fetch agent that paraphrases, so wording and some table cells may be lossy. Nothing was tested in the app.

## 1. Feature list

### Library and organization
- Nested folders, six levels in total, with no limit on notes per folder. H/16300020
- Folder colors; folder emoji are Cloud only. H/16300020
- Locked folders (password, Face ID, Touch ID or passcode), iCloud libraries only, not Notability Cloud. H/16300177
- Views: All, Recents (last 10), Favorites, Unfiled, Shared; list or grid; sort by name, modified or created date. H/16300162
- Bulk select, move, duplicate, favorite and delete. H/16300118
- Recently Deleted keeps notes 30 days. H/16300198
- Home tab with calendar events and study material; iOS calendar needs app 16.15+ and Cloud. AS; H/16300227
- Calendars: Google, Apple, Outlook or an ICS link on iOS; device, Outlook or ICS on Android; Google or Outlook on web. One source at a time on iOS and web. H/16300227, H/16809711
- Note covers from presets (Cloud). H/16299996
- Gallery of public notes and templates: ages 16+, up to 10 tags, not in China mainland, Hong Kong or Macau. Likes, comments and follows are web only. H/16300109, H/16300133

### Notebooks, paper and templates
- New note from Rule, Grid or Dot backgrounds, scan, import or template. H/16300179
- Grid, rule and dot spacing in 10 steps. H/16300179
- Page sizes Letter, Legal, Tabloid, A3–A7, plus "Letter (Optimized)". H/16300179
- Portrait or landscape, paper color, custom templates (one page per template). H/16300179
- "20,000+" templates (vendor claim). PR
- Digital planners, including a free 2027 planner. H/16300278, AS
- Seamless (vertical) and Single Page (horizontal) views. H/16300185
- Text-Only reflow view, iPhone. H/16300027
- Narrow Margins setting (16.13.3). AS
- Page add, reorder, copy, clear, delete and rotate (rotate on PDF pages); bookmarks. H/16300226
- Whiteboards: separate infinite canvas, zoom 10–500%, dot grid. Create on iPad, Mac, Android tablet and web; view only on Android phones. iPhone support added in 16.16.1 with Dot, Lined and None backgrounds. H/18531368, AS
  - **Conflict:** the help article (Nov 21) still says iPhone is unsupported.

### Pens, highlighter, eraser
- Pen with pressure toggle; dashed and dotted line styles. H/16042362, H/16300204
- Pencil with pressure and tilt, textured. H/16300131
- Calligraphy pen: nib angle, barrel roll on Pencil Pro; iOS 16.9+, Cloud. Strokes show as regular ink on Android and web. H/16764640
  - **Conflict:** the 16.9 release note says Plus/Pro, 16.11 says all Cloud users, and the Android 1.12 notes say Android now has it.
- Rainbow and glitter pens (named in the Android launch post). B/notability-for-android-is-finally-here
- Highlighter; Smart Highlighter for PDF text; hold for a straight line. H/16300200
- Partial and whole-stroke eraser; auto-return to the previous tool. H/16300189, H/16300204
- Ink smoothing Low (default), Medium or High, per tool. H/18321210
  - **Conflict:** the Siri/stabilization blog post lists Off as well. B/hey-siri-find-my-notes-in-notability
- Custom colors by wheel, HEX or eyedropper; up to 8 quick colors and 64 slots. H/16300155
  - **Conflict:** the 16.16.1 note says "32 to 48". AS
- 1.5 and 2.5 widths added in 16.12.5; no full width range is published. AS
- Tool duplication, reordering and hiding. H/16300068
- Mirror Ink (horizontal or vertical), iOS. H/16300204

### Selection, shapes, ruler
- Rectangle and freehand selection: move, resize, rotate, restyle, cut, copy, duplicate, group, convert. H/16300114, H/16300053
- Hold-to-snap shapes: circle, ellipse, triangle, square, rectangle, pentagon, hexagon, arrow; alignment guides. H/16300159
- Ink Fill of closed shapes and locked shapes (Cloud). H/16300159
- Shapes tool: rectangle, ellipse, triangle, star, diamond, 5–8 sided polygon, line or arrow; fill, outline, dash, text. Cloud on Apple devices; also Android and web. H/18531529
- Connectors (straight, elbow, curved; end styles; labels) that follow objects. H/18531529
- Ruler: rotate, snap to 45°, angle measurement; iPad only in practice (not Mac or iPhone). H/16300229
- Measure tool: length and area, one scale per note, mm to miles. Creation is iPad only and Cloud (H/17440617); Android 1.15 also added it (H/18340534).

### Text, sticky notes, images, other inserts
- Type anywhere or draw text boxes; three favorite font styles; any installed iPad font. H/16300260
- Scribble handwriting-to-typed-text (iPad); Text-to-Speech. H/16300260
- Checklists, subscript, superscript, strikethrough, hyperlinks. H/16635669, H/16300023
- Block quotes (Cloud). H/16300260
- Code blocks with highlighting, about 26 language options (Cloud). H/16299998
- Math conversion of handwriting to typeset math, with LaTeX editing. Classic/Plus/Pro; marked iOS and Android only on the compare table. H/16300114, https://notability.com/pricing/compare
- Graphs: up to two functions, min, max and intersections; no bar or pie charts. All plans, iPad/iPhone/Mac, Cloud; handwriting-to-graph is Classic/Plus/Pro. H/17737566
- Sticky notes (blank, rule, grid, dot). H/16300120
- Photos (up to 10 at once, 16.5.2), camera, crop, flip, captions, rounded corners, text wrap, layering order. H/16300120, H/16300220
- Stickers and custom stickers from grouped ink; GIFs. H/16300120, H/16300053
- Object locking. H/16300120
- Image Playground (iOS/iPadOS 18.2+ or macOS 15.2+, Apple Intelligence, 7 GB free). H/16300120
- Image-to-ink conversion (A12 chip or newer). H/16300105
- Tape to hide and reveal: 12 sizes, 9 patterns, custom colors; not included in exports. H/16696325
- Web clips (a static image of a web page). H/16300050
- Comments with replies and resolve (Cloud; not native on Android at launch). H/17439847, H/16300000

### PDF
- Import and annotate PDFs; add to an existing note. H/16300142
- Outlines taken from the PDF's table of contents (iPad, iPhone, Mac). H/16300018
- Outlines from typed headers, up to 3 levels (16.3–16.4). H/16300220
- Extra margin space: none, left, right or both. H/16300142
- Tap or long-press to select PDF text; dark-mode inversion of imported PDFs (16.16.2). AS
- Copy a PDF page background to another note. H/16300226
- Form filling and presenting (store description). AS
- PDF export size Small, Medium or Large (16.16+, Apple devices); page-range import and export (16.16.1). H/16300163, AS
- PDF engine is Apryse/PDFTron. H/16300157

### Navigation and gestures
- Multi-Note side by side or stacked (iPad); second window on Mac. H/16300213
- Note Switcher by left-edge swipe or ⌘⇧S. H/16300213, AS
- Content Manager with page grid, bookmarks, annotated pages, outlines and search. H/16300226
- Zoom View with auto-advance. H/16300180
- Pinch zoom (can be disabled); double-tap zoom temporarily off in 16.16.2. AS
- Two-finger tap undo, three-finger tap redo, three-finger swipes. H/16300218
- Focus Mode by four-finger tap or ⌘⇧F. H/16300005
- Presentation Mode over AirPlay or HDMI, with laser pointer (color, size, tail). H/16300236

### Search and handwriting recognition
- Library-wide and folder-filtered search, plus search inside a note. H/16300170
- Searches handwriting (MyScript); indexing runs only while the app is open. H/16300114, H/16300157
- Handwriting conversion in 23 languages. H/16300114
- **Conflict on plan:** release 16.13.5 says every plan has Handwriting Recognition. The store description lists it under Classic, Plus and Pro, and the compare table marks it iOS and Android only. AS, https://notability.com/pricing/compare

### Audio
- Record while writing; tap ink to jump to that moment. H/16300122
- Speeds 0.7x, 1x, 1.25x, 1.5x, 2x; 10-second skip; trim, split, rename (rename is Cloud); Voice Boost. H/16300122
- Long recordings may split into 1-hour segments. H/16300122
- Merging recordings is not yet available on Cloud; imported audio cannot be merged. H/16300122
- Import MP3, MP4, M4A. H/16300111
- Transcripts after recording, about 109 languages, needs internet; not in China mainland, Hong Kong or Macau. H/16300075
  - **Conflict:** the help article says Plus gets unlimited transcripts, but PR says Plus is "limited". Classic has a trial or limited AI.
- Grouped by recording with speaker labels (16.14). AS
- Live transcription (Pro); copy only, no export. H/16300039

### AI and study
- Learn: summaries, flashcards, quizzes (Memorize, Practice, Test), fill-in-the-blank. Plus (metered) and Pro (unlimited); source note of 250 to about 20,000 words; not on MDM devices or in China mainland, Hong Kong or Macau. H/16300046
  - Classic is described as having AI "with limits". H/16300007
- Learn settings: summary length, difficulty, education level, field of study, custom instructions. H/16300208
- Folder Study across several notes (Cloud; iPad, iPhone, Mac 16.15+). H/16300020
  - The Learn article still says one note per quiz, which is stale.
- Spaced repetition; flashcard import from TXT, CSV or Anki APKG (no APKG media). Cloud; import from Home on iOS. H/16810358
- Live Smart Notes (Pro); no sync or export. H/16300036
- Chat with your notes and whole library (Pro per help article); up to 4 images; chat history does not sync; needs internet. H/16300038, AS
- Finish My Notes: fills gaps from the recording. AS
- Action Items (Pro). H/16300046
- Podcast from a note (Pro, experimental; iPhone and iPad; 6–15 minutes; 11 languages; one per note). H/19150293
- YouTube link to note with transcript and summary (Cloud); Plus limited, Pro unlimited. H/17037636, PR
- Study timer (iPad and Mac, app 16.2+). H/16300017
- Read-only Claude, ChatGPT and other MCP connector at `https://notability.com/mcp`. Plus, Pro, Business, Business Pro. Reads the whole library, including shared notes and team workspaces; no folder-level limits. H/18567238
- Extras: Inksights year in review, Daily Brain Break. B/recap-your-year-in-notes-with-inksights, H/16300004

### Import, export, sharing
- Import from Files, Dropbox, Google Drive, OneDrive, Box, WebDAV and the share sheet; bulk folder import from local storage only. H/16300142
- Formats: PDF, `.ntb`, `.note`, `.nbn`, images, audio, Markdown (Cloud). Document and slide import is on the compare table. H/16300142, https://notability.com/pricing/compare
- Document scanner. H/16300120
- Export as PDF, Note, JPEG, PNG, or NTB (Cloud); recordings export as a zip with PDF, or inside the note file. H/16300163, H/16300122
- Printing (⌘P). H/16300139
- Link sharing: Starter and Classic up to 10 shared notes, Plus up to 100, at 100 MB per note; Pro not stated. H/16300173
- Live collaboration with view or edit rights, unlimited invitees (web article covers web, iOS, Mac). H/16300019, H/16634483
  - Business notes: up to 100 collaborators and 20 active editors. H/16300026
  - Android live collaboration is announced in B/whats-new-in-notability-for-android.

### Backup and sync
- Notability Cloud sync across iOS, Mac, Windows, Android and web; audio syncs, Learn content does not. H/16300145
- Legacy iCloud sync (iOS/Mac), not available alongside Cloud. H/16300116
  - **Conflict:** one web article says "iCloud and Web syncing is unavailable". H/16635694
- Version history: Starter, Lite, Classic 7 days; Plus and Business 30; Pro and Business Pro 90. Restore makes a copy. H/16300010
- Third-party backup (Box, Dropbox, Google Drive, OneDrive, WebDAV), one-way, iOS only; Lite, Classic, Plus, Pro. H/16300227, H/16300164
  - Formats: NTB, PDF, PDF + recording, RTF. **Conflict:** the two backup articles list different sets. H/16300117
- Offline use; on Android, edits sync later. H/16300000

### Security and privacy
- "SOC 2" claim; SOC 2 Type I and II 2025 reports and pen-test reports on request. https://trust.notability.com
- Encryption at rest and in transit, and MFA for remote access (self-stated controls). https://trust.notability.com/controls
- AI, Learn and Transcription can be switched off. H/16300208, H/16300075
- Sign in with Google, Apple, Microsoft or email link. H/16300065
- Business: admin feature controls, audit log (Business Pro, owner only, 90-day CSV), Intune MAM (iOS only), MDM. H/16300008, H/16299997, H/16701689
- Education: free for device-managing schools; excludes transcription and Learn per the help center. H/16300147
  - **Conflict:** https://notability.com/education says it is similar to Plus.

### System integration
- Widgets: new note, open note, folder, recents, start recording (home screen and Mac desktop). H/16300127
- Siri and Shortcuts: find, open, create, add text, rename, move; the article cites "Siri AI in iOS 27", and editing actions need Cloud. H/16300253
- Apple Pencil: double-tap actions, hover, Pencil Pro squeeze menu, barrel roll, haptics (Cloud, iOS 18+). H/16300204, H/16300052
- USB-C Pencil and other styluses have no pressure sensitivity. H/16300131, H/16300212
- Extensive keyboard shortcuts, including tool slots ⌘1–9, colors, sizes and flashcard rating. H/16300139
- Split View and other Apple multitasking. H/16300213
- Android S Pen, stylus, Notes role and stylus gestures. H/16300000, B/notability-for-android-is-finally-here

### Platforms, languages, accessibility
- iOS/iPadOS 18+, macOS 15+, visionOS 2+; 523.8 MB; no watchOS listed. AS
  - **Conflict:** the subscription FAQ says iOS 17 and macOS 14. H/16300172
- Android 12L (12.1)+, Google Play only. H/16300000
  - **Conflict:** https://notability.com/apps says Android 12.
- Web app (desktop best; Chrome recommended). H/16635686
- Windows and Mac "meetings" desktop app: records computer audio without a bot, all plans with transcription limits, Google Calendar only, no speaker labels, no auto-stop. There is also a separate Mac App Store app. H/16634098
- 23 interface languages including right-to-left Arabic and Hebrew. AS
- Dark themes, Night Mode, content-matches-theme, Text-to-Speech, some VoiceOver labels. H/16300151, H/16300220
- The App Store says the developer has not indicated any supported accessibility features. AS
- Not available in China mainland: iPhone app article, Cloud, AI and accounts have regional blocks. H/16300027, H/16300035

## 2. Plan matrix

List prices in USD per year. A "20% off all plans" banner with no end date was live on PR on 2026-12-28.

| Plan | List price | Sale price on web | Notes | History | AI and main limits |
|---|---|---|---|---|---|
| Starter | $0 | – | 5 notes, plus an unpublished monthly edit allowance | 7 days | All editing tools; 10 shared links |
| Lite | $14.99/yr | $11.99/yr | Unlimited | 7 days | Adds third-party backup |
| Classic | $39.99 once on web; $49.99 on App Store | – | Unlimited | 7 days | Handwriting and math conversion, collaboration; limited AI; 10 shared links |
| Plus | $19.99/yr | $15.99/yr | Unlimited | 30 days | Metered Learn, transcription, YouTube; MCP connector; 100 shared links |
| Pro | $99.99/yr | $79.99/yr | Unlimited | 90 days | Unlimited Learn, live transcription and YouTube; Chat, Smart Notes, podcasts |
| Business | $60/user/yr | – | Unlimited | 30 days | Shared libraries, admin; limited summaries and transcription; 30-day trial |
| Business Pro | $180/user/yr | – | Unlimited | 90 days | Unlimited transcription, Chat, audit log, Intune; 30-day trial |
| Custom / Education | Contract / free to managed schools | – | – | 90 days (custom) | See above |

Sources: PR (read 2026-12-28), H/16300172 (dated 2026-11-23), H/16300007, H/16300010, H/16300173.

**Monthly prices (less certain)**
- Lite: $3.99 on web and $4.99 on App Store. B/you-asked-we-listened-classic-is-back (2026-07-14)
- Plus $5.99 and Pro $15.99: **[3P]** only, prices as of 2026-11-18. https://academy.techpresso.co/reviews/is-notability-worth-it
- The US App Store in-app list (read 2026-12-28) shows Lite $5.99 and $14.99; Plus $7.99, $12.99 and $19.99 (several entries); Pro $19.99 and $99.99. Entries have no billing periods. These do not cleanly match the figures above (for example, Lite monthly $4.99 versus $5.99). AS

**Usage caps**
- Notability publishes no numeric AI quotas on the pages read.
- **[3P]** reports 400 quizzes or flashcards and 100 YouTube conversions a month for Plus (TechPresso citing an Oct 1 snapshot; https://pricetrack.dev/products/notability). Treat as unconfirmed.

**Other terms**
- Up to 10 devices per user. https://notability.com/subTerms
- No Family Sharing (H/16300172, H/16300000). The App Store boilerplate says "some" purchases may be shareable.
- Web purchases are refundable within 14 days. H/16300167
- Lite cannot be bought outside iOS according to H/16300172, but the July blog says it is sold on web and the Android FAQ says it is available there.

## 3. Notable absences and limitations

- No password lock on individual notes or the whole app; Cloud libraries have no locked folders at all. H/16300177
- No layers: no evidence found in the help center pages or release notes read. A 2023 App Store review asks for them (anecdote). AS
- No user tags in the library: no evidence found; tags exist only for Gallery publishing. H/16300109
- No ruler on Mac or iPhone. H/16300229
- Whiteboards: no PDF import, transcripts, Learn, image export, direct printing or Gallery publishing; no conversion to or from notes. H/18531368
- Transcripts, Smart Notes and quizzes cannot be exported; Smart Notes, chat history and Learn content do not sync. H/16300039, H/16300036, H/16300038, H/16300145
- Android: no third-party auto-backup, and no native comments or Text-Only mode at launch. H/16300000
- Web: no third-party backup; no stylus input on iOS devices; Gallery only via its separate site. H/16635686
- Study timer: not on iPhone or web. H/16300017
- Graphs: not on web or Android. H/17737566
- Claude/ChatGPT connector is read-only. H/18567238
- No watchOS app listed. AS
- No end-to-end encryption claim: no evidence found in the privacy policy, trust pages or help center pages read.

## 4. Audit findings

### Sync and data loss
| Finding | Date | Evidence type |
|---|---|---|
| Signing out of Apple Account before iCloud upload finishes, or with full iCloud storage, can lose notes. H/16300219, H/16300171 | 2026-11-23 and undated | First-party |
| Deleting a Cloud account deletes its notes. H/16300065 | Undated | First-party |
| Reassigning education licences can lose unsynced notes. H/16300147 | 2026-11-23 | First-party |
| Some users signed out as a precaution against automated sign-in attempts; notes reported unaffected. H/16810282 | Late Aug 2026 | First-party |
| Login degradation and account lockouts; company says systems were not compromised. https://x.com/NotabilityApp/status/2089461222475514242 | Aug 17 (seen only as a search snippet) | First-party, unverified text |

I found no confirmed widespread 2026 note-loss incident and no independent reports of one. https://status.notability.com shows everything operational and an empty history, which does not prove there were no incidents.

### Known issues (first-party, undated, "over 3 weeks ago")
H/16636509 lists as ongoing:
- Mac 16.15 sign-in freeze
- "Transcription Failed"
- some notes not searchable
- PDF backgrounds not rendering
- highlighter failing on black PDF templates
- auto-backup only firing after a second note exit
- restore-purchase failures
- blank note from the iPad create-note widget
- Multi-Note page drift and Split Screen keyboard flicker
- Korean input splitting characters

### Privacy
- **App Store labels** (AS, developer-declared, read 2026-12-28):
  - Used to track you: identifiers.
  - Linked to you: email (advertising/marketing), crash data.
  - Not linked: device and user ID, product interaction, other diagnostics.
- **Privacy policy** effective 2025-08-21 (https://notability.com/privacy):
  - Says Profile, Device/IP, web analytics and geolocation data were "sold or shared" with advertising partners in the past 12 months.
  - Says private and limited-audience content is not used for targeted ads.
  - Synced data is stored in the US. Staff access requires your permission or legal necessity.
  - Learn and audio inputs are deleted after processing. No training of AI models on them without consent.
  - No AI provider is named in the portion read verbatim, and no fixed retention periods are given. Only the first ~40k of 58.6k characters were read verbatim.
- **Subprocessors** (https://trust.notability.com/subprocessors, undated): Google Cloud, Firebase, Cloudflare, Stripe, **Anthropic** (for Learn), VWO, Mixpanel, Sentry. No transcription vendor or MyScript appears in what was returned.
- **Training claim:** "No LLM training on customer data" is on the business page. https://notability.com/business
- **Connector exposure:** an MCP connection exposes the entire library, including shared and team notes, under the other AI app's privacy terms. H/18567238
- **Terms** effective 2025-09-09 (https://notability.com/terms): perpetual, irrevocable licence over user submissions to operate the service, broader for Gallery posts; arbitration and class-action waiver.

### Price changes and grandfathering
| Change | Date | Source and type |
|---|---|---|
| One-time app became subscription. Earlier buyers kept existing features for life. | 2021-11-01 | B/pricing-updates, first-party. The backlash and partial reversal were widely reported [3P]. |
| Classic one-time purchase returned. Grandfathered users upgraded free with Cloud and conversion features. | 2026-07-14 | B/you-asked-we-listened-classic-is-back, H/16300007, first-party |
| Lite and Business Pro added. | 2026-07-27 (PriceTrack) or by Oct 1 (TechPresso) | [3P], conflicting. The July 14 post already describes Lite. |
| Starter went from unlimited notes to 5. | Between 2026-06-08 and 10-01 | [3P] archive snapshots (TechPresso). The 5-note cap itself is first-party. |
| 20% sale, originally "Back to School through September", still running. | Aug 2026 to today | PR, B/notabilitys-back-to-school-2026-guide-every-new-feature-explained |
| Learn Guarantee (90 free days); closed, claims ended Oct 31. | Jul–Oct 2026 | H/16300006 |

The definition of a grandfathered user differs slightly: "before Nov 1, 2021" (H/16300172) versus "same Apple ID, before subscriptions" (H/16300007).

### Platform gaps
Features are uneven between iPad, iPhone, Mac, Windows, Android and web, as listed in section 3. Many newer features also require Cloud, so users still on iCloud miss them. Cloud users in turn lose locked folders.

### User complaints (all single anecdotes unless noted)
- AI quizzes producing about 80 questions from 1–3 pages, confusing blanks, not refreshing; the developer replied that quizzes are back to sets of 20. AS reviews, "Sep 23", probably 2026.
- Mac app crashes and drag-and-drop problems. AS review, 2021-05-27.
- Requests for layers, tags and outlines. AS review, 2023-12-06.
- The store rating is 4.8 from 470K ratings, so the few visible reviews are not representative.
- I did not find enough independent 2026 reports to call any complaint recurring.

## 5. What I could not verify

- Monthly Plus and Pro prices from a first-party source, and which App Store in-app entry is which.
- Numeric AI, transcription and editing quotas.
- Cloud storage quota. The compare table shows "20 GB (fail safe)", probably for Classic, but its columns could not be mapped. Most per-plan checkmarks in that table were unreadable.
- Google Play listing (rating, data safety, prices): the page returned no usable content.
- Reddit and forum complaints: searches surfaced no relevant 2026 threads.
- Full text of the privacy policy and terms (the last part of each was only summarized).
- SOC 2 and penetration-test reports, which are gated. "GDPR certified" is the vendor's wording, unchecked.
- Blog index pages 6–18, so January to May 2026 posts may be missing.
- A few help articles (two Business/Jamf articles, billing, templates, two troubleshooting sets) were not opened.
- Any in-app behavior: nothing was installed, signed up for or bought, and no project files were touched.