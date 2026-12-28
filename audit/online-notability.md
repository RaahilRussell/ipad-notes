# Notability: online research beyond the first spec

Researched 28 December 2026. Adds to `spec-notability.md`.

**Labels:** **[O]** official (maker or store page) · **[T]** tested by a reviewer · **[U]** user report (not a fact about the app). Numbers like (S3) point to Sources, where each has a URL and date.

**What I could not reach**
- **Reddit:** nothing read. Reddit returned 403/429, the search tool refuses reddit.com, and two Reddit archive sites blocked or looped. There are no Reddit reports in this file.
- **YouTube transcripts:** caption requests were refused (429). I read titles, dates and some descriptions. I watched nothing.
- **Forbes, Fast Company:** blocked (403). **ZDNET:** article not retrieved. **X thread:** first post only, plus a search summary of the rest. **Trust Center report:** needs sign-up and an NDA.
- The app was not installed or tested.

---

## Corrections to the existing spec

| Old line | New fact | Source |
|---|---|---|
| §14: "Exact quotas are not published for any plan." | Partly wrong. An archived pricing page (14 Sep 2026) gave Plus **up to 400 AI quizzes and flashcards a month** and **up to 100 YouTube conversions a month (web only)**. The live page now says only "limited". Classic gets a **1-hour trial of audio transcripts**. A web-app message says a plan includes **up to 3,000 imported flashcards**, with Plus or Pro unlimited. | [O] S9, S10, S14 |
| §22: "Starter … All editing tools, monthly edit limit" | Unsettled. Pricing page and Google Play state **5 notes** and show no edit limit. Help pages still describe a monthly edit allowance. In Nov 2025 the free plan read "Unlimited notes … with limited edits", so the free tier changed during 2026. | [O] S8, S10, S13, S16 |
| §18: "**Accounts:** Google, Apple, Microsoft or email link." | Also **email + password** (8–64 characters, a number and a special character). The web bundle also has **passkey** messages. | [O] S14, S47 |
| §20: "Android \| 12L (12.1)+" | The maker disagrees with itself: the download page says "Android 12 and up". | [O] S12, S22 |
| §20: Android "no third-party backup or graphs" | Also missing on Android: **native comments, Text-Only mode, Business templates**, and buying Classic in Google Play. | [O] S22, S23 |
| §22 Privacy: "some profile, device, analytics and location data was 'sold or shared'" | Correct, but it conflicts with Google Play, which says **"No data shared with third parties"**. Apple's label says identifiers are **used to track you**. | [O] S4, S7, S16, S1 |
| §25: "I found no 2026 video walkthrough of the current version" | Many 2026 videos exist (beginner guides, reviews, comparisons). None was watched, so whether they show 16.16 is unknown. | S40 |
| §14: "Podcast: Two hosts, 6 to 15 minutes, 11 languages" | Add: **iPhone and iPad only**, speed 0.75x–2x, 15-second skip, sleep timer, chapters, background play, needs internet. | [O] S24 |

**§23/§24 items still open:** nothing found on layers, app lock or end-to-end encryption. The §24 conflicts stay, except that AI quotas now have partial figures.

---

## New specs found

### Limits
| Limit | Value | Source |
|---|---|---|
| Uploaded media | 4 GB max | [O] web UI text, S14 |
| Comment length | 256 characters; also hourly and daily caps (numbers not given) | [O] S14 |
| Recording with silence | Stops and saves after 15 minutes (web UI text) | [O] S14 |
| Offline recording on web | Saved in the browser, uploaded later | [O] S14 |
| Account deletion | 30-day grace period | [O] S14 |
| Account lock after failed logins | 15 minutes, or reset password | [O] S14 |
| Imports | "Too large" errors for Markdown, web page, syllabus; no figures | [O] S14 |
| Study from a large PDF | Must pick chapters | [O] S14 |
| Shared link | 100 MB per note (already in spec) | [O] S16 |
| "20 GB (fail safe)" | A value in the web feature table; its meaning is not explained | [O] S14 |

UI text comes from the string table shipped with notability.com. Some of it may apply only to web, or be unreleased.

### Connect Claude / ChatGPT (S25) [O]
- Read only. Server address `https://notability.com/mcp`; other MCP clients (Claude Code, Cursor) work, with an "unverified app" warning.
- Reads typed text, recognized handwriting, PDF and image text, timestamped transcripts, **including shared and team notes**. No folder limits.
- Connection request lasts 10 minutes. Ends after 30 days unused. Password reset disconnects all.
- Not on Starter, Lite, Classic or school licenses.

### Android (app versions 1.10–1.15) [O] (S22, S23, S26)
- Stylus and S Pen supported; "some stylus behaviors are still being refined". Offline editing works.
- Android-only **rainbow and glitter ink** at launch; lock-screen note shortcut; keyboard and mouse support.
- 1.15: tap-and-hold fill, Measure tool, Voice Boost, 0.7x/1.25x, rename and reorder recordings, 2027 planner.
- 1.14: stylus-to-text in text boxes (Android 14+), open `.ntb`. 1.13: sticky notes, themes, Focus Mode. 1.12: calligraphy, stabilization, single-page view, trim recordings. 1.11: gestures, web clip, bulk import, presentation. 1.10: Home with calendar, Outlook, widget.
- Sign-in needs a free account. Not available in China, Hong Kong or Macau. Only on Google Play.
- Settings are far fewer than iPad: account, plan, AI toggles, appearance (dark, match system), default template, straight lines, shape detection, auto-deselect eraser.
- Play listing (16 Dec 2026) also names read-aloud with sentence highlight, a review step before Convert to Text, and PDF export margins (S16).

### Web, Windows, Mac desktop [O]
- Web: all major browsers (Chrome advised). No third-party backup, no in-app Gallery, no stylus from iOS devices. Free or Plus/Pro (S27).
- Desktop meeting app: installed only from notability.com (not the Mac or Microsoft stores), self-updates, records mic plus system audio, no bot joins, calendar (Google only) and audio permission required to start, no speaker labels, no auto-stop, transcription minutes capped by plan (S28).
- "Windows says the download isn't safe" is in the maker's own FAQ (S28).

### Offline, sync, storage [O]
- Edit offline on iPad and Android; sync later (S20, S22).
- Version history needs internet (S29).
- Learn content does not sync; recordings do (S30).
- Moving to Cloud: invite link works on **iPad only**, needs more than 1 GB free, version 15.3.7+, not on managed devices or in China, Hong Kong, Macau. Folders "don't always carry over perfectly"; notes can land in Unfiled (S20, S21).

### Accessibility
- Apple label: developer has **not declared** any accessibility features (28 Dec 2026) [O] (S1).
- VoiceOver label fixes appear in old release notes [O] (S8). No VoiceOver test by any reviewer was found.

### Export quality
- Small / Medium / Large (default) for PDF; no DPI or pixel figures published anywhere I looked.

### Known issues the maker lists (read 28 Dec) [O] (S31)
- Mac 16.15 sign-in buttons do nothing (use email link).
- Transcription failed; some notes not searchable; new-note widget opens blank; Korean typing splits; PDF backgrounds stop rendering; Auto-Backup fires only on second exit; highlighter broken on PDFs with black template; Split Screen keyboard flicker; spell-check false marks; subscription or purchase not recognized.

---

## Version timeline

2026, newest first. S1 = App Store history (exact dates). S8 = help center (month only). [O]

| Version | Date (2026) | Main changes |
|---|---|---|
| 16.16.2 | 21 Dec | Shape popover resize; fixed handwriting cutting out with resting palm on iOS 27.3; double-tap zoom turned off for now; PDF dark-mode invert; quiz shortcuts |
| 16.16.1 | 14 Dec | Whiteboards on iPhone; 2027 planner; page ranges; Fit to width; 48 custom colors |
| 16.16 | 7 Dec | Claude/ChatGPT link; PDF size choice; pinch-zoom switch; separate calligraphy color and width |
| 16.15 / .1 | 30 Nov / 2 Dec | Inksights; Folder Study; event reminders |
| 16.14.1 | 24 Nov | Chat suggestions; hold to fill shapes; 4 images in chat |
| 16.14 | 16 Nov | Whiteboards; ink stabilization; speaker labels |
| 16.13.5 | 9 Nov | Handwriting recognition on every plan; Siri/Shortcuts; recording rename |
| 16.13.4 | 3 Nov | Markdown import; Learn preferences |
| 16.13.3 | 26 Oct | Graphs; chat images return; narrow margins |
| 16.13.2 | 21 Oct | iOS 27 zoom/scroll fix |
| 16.13.1 | 19 Oct | Arabic and Hebrew right-to-left |
| 16.13 | 12 Oct | Liquid Glass |
| 16.12.5 | 5 Oct | Ruler measurement; 1.5 and 2.5 widths; ⌘⇧S; **iOS 17 dropped** |
| 16.12.2–.4 | 21–28 Sep | Business templates; PDF text selection; Home long-press |
| 16.12.1 | 14 Sep | YouTube import; comments |
| 16.12 | 8 Sep | Chat across library; school calendar link; Finish My Notes |
| 16.11 | 31 Aug | Calligraphy for all Cloud users; text wrap |
| 16.10 | 24 Aug | Large-PDF and handwriting-search speed |
| 16.9.1 | 17 Aug | Flashcard import and spaced repetition |
| 16.9 | 10 Aug | Calligraphy pen; note covers; bulk import; PDF side space |
| 16.8.1 | 3 Aug | Code and quote blocks; 12 tape sizes |
| 16.8 | 28 Jul (S8 says Aug) | Study from Home; duplicate selection tool |
| 16.7 / .1 | Jul | Home tab; Focus Mode |
| 16.6.1 | Jul | **Classic one-time purchase returns** |
| 16.5.3 | Jul | Version history; referrals |
| 16.5–.2 | Jun | Left-edge swipe option; 10 photos; faster erase and lasso; edit-limit bug |
| 16.4 | Jun | Header outlines; Pencil Pro squeeze palette; laser colors |
| 16.3–.2 | May–Jun | 3-level outlines; iCloud sync on Starter; fixed highlights missing from PDF export |
| 16.2–.4 | Apr–May | Study timer; Pencil Pro hover and haptics |
| 16.1–.5 | Mar–Apr | Quiz sharing; PDF outlines; dark/tinted icons; image storage optimization |
| 16.0 / .1 | Mar (launch 24 Mar) | Business; live collaboration; subjects and dividers become folders |
| 15.3.2–15.5 | Jan–Mar | Image to ink; custom stickers; locked objects; mirror ink; tape patterns; ruler angles |

**2025** (month only, S8)

| Versions | Month | Main changes |
|---|---|---|
| 15.2–15.3.1 | Dec | 2026 planners; Inksights; new iPhone toolbar |
| 15.1–15.1.4 | Nov | Folder emoji; Action Items; hyperlinks; Mix and Match |
| 15.0.10–.18 | Sep–Oct | iOS 26 fixes; palm-rejection fix |
| 15.0.0–.9 | Aug–Sep | Learn home; Live Smart Notes; chat; **Notability Cloud and web app**; new logo |
| 14.12.x | Jun–Jul | Learn usage tracker; minimum iOS 17; updated privacy policy |
| 14.11.x | Feb–May | 200-question quizzes; redesigned settings; memory cuts for large PDFs |
| 14.10.7–.12 | Jan–Feb | Image Playground; fixes |

---

## What reviewers found

| Who, date | Tested? | Verdict |
|---|---|---|
| Android Police, 10 Aug 2026 (S32) | [T] Pixel phone, finger | "Half-baked" on phones: floating controls cover the page, default typed font size can't be changed, gallery missing, poor swipe controls. Says collaboration needs manual refresh, which conflicts with the maker's "real time" claim. Good for tablet students. Free 5-note tier called a demo. |
| MakeUseOf, 15 Aug 2026 (S33) | [T] long-time user | Positive. Praises audio sync, trimming and playback; reports college notes with 100+ hours of audio that stayed easy to use. Welcomes Classic and Android. |
| WhistleOut, updated 31 Oct 2026 (S34) | [T] iPad, one week of coursework | 4/5. Paper switching is faster than Goodnotes. **AI transcription never worked** despite an hour of troubleshooting. Calls Goodnotes the more reliable all-rounder. |
| Paperlike roundup, updated 4 Nov 2026 (S35; sells screen protectors) | [T] claimed | Top pick is Goodnotes. Notability is fastest to start writing (+New, no setup); likes two-note view and audio sync. Con: undisclosed free edit limit. |
| The Mac Observer, Sep 2025 (S36) | [T] one week | "Handwriting felt smooth and natural"; audio stayed in sync. Picks GoodNotes for handwriting overall. |
| TechRadar, 25 Mar 2025 (S37; old) | [T] | Praises handwriting-to-text; faults collaboration (since added). |
| Notes for iPad, 29 Sep 2026 (S38; **competitor**) | No test shown | Notability for audio; Goodnotes for folders, PDF-heavy work and other platforms. Its "subjects and dividers" line is out of date. |

- **Latency:** no measured figure from any source I trust.
- **ZDNET "best iPad note app 2026":** repeated by comparison blogs; not verified.

### YouTube (titles and descriptions only; nothing watched)
- Paperlike, "Goodnotes vs Notability… 2026?", 28 Jan 2026, about 138,000 views (S40).
- Paperless X, "Notability 16 update", 15 May 2026; "Notability 16 Review", 11 Aug 2026; "Goodnotes AI vs Notability AI" parts 1–2, 11 and 18 Nov 2026.
- Graf-X Tech, 23 Aug 2026: one-day test on an M4 iPad Pro; its description names **Goodnotes** the pick for heavy note-takers.
- Emily Zauss Colpi, "Troubleshooting… Notes Disappear and/or Won't Load", 5 Nov 2026 (title only).

---

## What users report

**Method [U]:** Apple's public review feed, newest 500 each for US, UK, Canada, Australia, India (S2); 2026 only, duplicates removed. Counts below are **since 1 September 2026: 703 written reviews**, 321 with 1–2 stars and 333 with 4–5. Themes were **keyword-matched**, not all read, so treat counts as rough. Written reviews are far harsher than the store average of **4.8 from 470K ratings** [O] (S1). The US sample starts 31 Aug.

| Theme | 1–2★ mentions | 4–5★ mentions |
|---|---|---|
| Price, paywall, subscription, pop-ups | 96 | 36 |
| Crash or freeze | 64 | 30 |
| Sync or notes lost | 63 | 10 |
| AI push or clutter | 60 | 23 |
| Cloud move | 55 | 3 |
| Support | 52 | 9 |
| Login or account | 33 | 3 |
| Audio and transcripts | 18 | 17 |
| 5-note or edit limit | 15 | 12 |
| Lag | 14 | 8 |
| Writing feel (mentions of smooth or natural writing) | 4 | 7 |
| Palm or Pencil, zoom | 3 and 2 | 4 and 3 |
| Battery or heat | 3 | 2 |
| Large PDF | 3 | 4 |

**Recurring complaints**
- **Lost or unopenable notes:** about 50 low-star reviews since September match this. Common story: spinning wheel on a note, or library or folders empty after an update or the Cloud move.
- **Forced move to Notability Cloud:** an "update now or postpone" prompt, a login screen Classic/iCloud users could not skip, and folders not carried over. Several independent reports, Sep–Dec.
- **Locked out around the end of August:** one review (7 Dec) says "suspicious activity" locked them out before exams. This matches the company's account-attack notice (see Privacy).
- **Support:** AI bot ("Fin") first, slow or no human follow-up.
- **Redesign:** Content Manager and page tools moved behind menus; AI buttons took their place; quiz pop-ups.
- **Accidental zoom:** matches the 16.16.2 fix.
- **Lag:** some heavy reports after database migration and after 16.14.
- **Battery and heat:** few; 13 matches in all of 2026, including three from India in June–July (web syncing named once).
- **Hangul typing on Mac:** one report; the maker lists a Korean typing bug too.
- **China-region or VPN lockout:** one report from travel; Cloud is officially unavailable in those regions.

**Recurring praise**
- Audio synced to writing, especially nursing and lecture students.
- Smooth writing with Apple Pencil (small number of explicit mentions).
- Quizzes and Smart Notes; planners; Classic returning.
- A 10 Sep review says earlier large-file freezing was fixed.

**Google Play [U]** (S16): 20 recent reviews visible. Complaints: 5-note paywall, lag or sticking with the selection tool, blurry notes after an update, can't move text or stickers, toolbar covers too much on phones, Google sign-in failure, no true full-screen reading. Praise: writing feel, cross-platform use.
- Store figures [O]: 4.7 stars, 4.92K reviews, 1M+ downloads.

---

## Pricing and company history

| Date | Event | Source |
|---|---|---|
| Nov 2008 | Ginger Labs founded by Fred Mitchell | [O] S11 |
| Apr 2010 | Notability launches with the first iPad | [O] S11 |
| 2014 | Apple Mac App of the Year | [O] S11 |
| 1 Nov 2021 | Becomes free with a subscription (about $15/year). Existing buyers would keep paid features for one year only | S41, S42, S43 |
| 2–3 Nov 2021 | Backlash; reversal: buyers before 1 Nov keep existing features and purchases for life. MacRumors and 9to5Mac reported it appeared to break App Store rule 3.1.2 | S41, S42, S43 |
| Mar 2025 | A reviewer lists Lite $17.99, Plus $24.99 a year (regional prices may differ) | [T] S37 |
| Aug 2025 | Cloud, web app, new logo | [O] S8 |
| Nov 2025 – Jan 2026 | Web page: Starter (unlimited notes, limited edits), Plus $20, Pro $99 a year | [O] S13 (archived) |
| 2 Mar 2026 | SOC 2 Type II announced | [O] S5 |
| 24 Mar 2026 | Notability for Business | [O] S44 |
| Jul 2026 | Classic returns: $39.99 web, $49.99 App Store | [O] S8, S17 |
| 15 Jul – 30 Sep 2026 | "Learn Guarantee": 90 free days for new Plus/Pro users who felt it didn't help; claims closed 31 Oct | [O] S45 |
| 11 Aug 2026 | Android launch | [O] S26 |
| Sep 2026 – now | Lite $14.99, Plus $19.99, Pro $99.99; a 20% sale by 14 Sep, still on 28 Dec | [O] S9, S10 |
| Nov 2026 | Google Play Best App, Best Productivity Partner, Best for Large Screens 2026 | [O] S11, S16 |
| 1 Jan 2027 | Managed-device licenses rise: $6 to $8 per device per month; yearly $80 | [O] S14 |

- **Monthly prices:** the App Store in-app list shows $5.99, $7.99, $12.99 and $19.99 entries without periods [O] (S1). Paperlike gives Plus $7.99 and Pro $20 a month [T] (S35).
- **Conflict:** the Aug 2026 press release says one-time plans are sold in Google Play; the later Android FAQ says Classic is not (S26, S22).
- **Ownership:** no sale or acquisition found. A data aggregator calls it unfunded (search summary, S46). Company says 15M+ users in the past year [O] (S11).

---

## Privacy and security

### Privacy policy (effective 21 Aug 2025) [O] (S4)
- **Collected:** name, email, IDs; payment data (Apple, Stripe); IP and device data; web analytics; age; IP location; audio recordings; synced note content; your messages.
- **To advertising partners** (ad networks, data brokers, marketers): profile, device/IP, analytics, location. The policy says these were **sold or shared** in the past 12 months. Targeted ads may be shown. Not in managed (MDM) mode.
- **Not used for targeted ads:** private notes, recordings, images, documents.
- **Synced data** is stored in the US. "No one at Ginger Labs can view your Synced Data" unless you allow it or law or terms require it.
- **Audio for transcription:** processed and deleted after; not used for training without consent. Transcripts are kept.
- **Learn:** note content goes to unnamed AI providers, deleted after generation; results are kept. Wikipedia names Claude and Gemini (secondary, S39).
- **Retention:** while the account is open, or longer if needed. "Do Not Track" not supported. Opt out in iOS Settings > Tracking.
- Under-16s may not register in individual mode. EU/UK representative: GDPREP.ORG.
- The policy does not mention Google Play payments, though Android sells plans (compare S18).

### Terms of use (effective 9 Sep 2025) [O] (S6)
- Binding individual arbitration (JAMS, San Francisco), no class actions; 30-day opt-out by post. California law.
- Liability capped at the greater of $100 or 12 months' payments. Users indemnify the company.
- Upload licence is "perpetual, irrevocable, sublicensable"; for private notes it is limited to running the service. Public (Gallery) posts can be reused, including for promotion.
- **Banned uploads:** health data, ID numbers, financial account data, other "sensitive" data, under-13s' data (local-only storage is excepted).
- Notability may remove content or end accounts for any reason.
- Bans scraping, reverse engineering, and using the service **to build a competing product**.
- Payment wording still names only Apple.

### Store labels [O]
| Apple (S1) | Google Play Data safety (S7) |
|---|---|
| Tracks you: identifiers. Linked: email (marketing, function), crash data. Not linked: device ID, user ID, usage, diagnostics | "No data shared". Collects: voice recordings (optional), email, in-app messages, crash logs, diagnostics, performance. Encrypted in transit; deletion on request |

Neither Apple nor Google verifies these.

### Security
- **SOC 2 Type II** (auditor Johanson Group): security, availability, confidentiality. Trust Center at trust.notability.com (S5).
- **Account attack, about 29 Aug – 1 Sep 2026** [O] (S47, S48, S49): an automated program tried emails and passwords leaked from **other** services. The company says it has no evidence its own systems were breached, and logged many users out. Its thread says magic-link and Google/Apple/Microsoft users needed no action (search summary). The status page shows "Login degraded" 29–30 Aug.
- No data breach at Ginger Labs found. No end-to-end encryption claim found. Encryption at rest for Cloud: not found.

### Status page incidents, 2026 [O] (S48)
| Date | Impact |
|---|---|
| 12–13 Jan | Major: Gallery and app down (about 27 h) |
| 3 Feb, 23 Feb, 14 Apr | Service degraded |
| 29 Apr | **Critical: outage** (about 3 h) |
| 23 Jun | Note limit wrongly triggered |
| 17 Aug, 29 Aug | Login degraded |
| 25 Aug, 2 Sep, 9 Sep | Performance degraded |

---

## Still unknown
- Full pen and highlighter width range; number of eraser sizes.
- Normal-note zoom range (whiteboard is 10–500%).
- Plus transcription minutes; Pro "fair use" cap (a "usage allowance exceeded" message exists, with no number).
- Current Plus quiz quota (400 was the Sep 2026 figure).
- PDF page or file-size limits; export DPI.
- Latency figures; measured battery use.
- VoiceOver quality.
- Whether the free edit allowance still applies alongside the 5-note cap.
- When the Cloud move becomes compulsory (one user saw "scheduled for January"; no official date found).
- Reddit sentiment; video contents.

---

## Sources
All read 28 Dec 2026. The date shown is the page's own date, where it has one.

| # | Page date | URL |
|---|---|---|
| S1 | versions to 21 Dec 2026 | https://apps.apple.com/us/app/notability-ai-notes-study/id360593530 |
| S2 | reviews to 26 Dec 2026 | https://itunes.apple.com/us/rss/customerreviews/page=1/id=360593530/sortby=mostrecent/json (same path for gb, ca, au, in; pages 1–10) |
| S4 | effective 21 Aug 2025 | https://notability.com/privacy |
| S5 | 2 Mar 2026 | https://www.prnewswire.com/news-releases/notability-achieves-soc-2-type-ii-compliance-strengthening-commitment-to-enterprise-grade-security-and-trust-302697613.html |
| S6 | effective 9 Sep 2025 | https://notability.com/terms |
| S7 | undated | https://play.google.com/store/apps/datasafety?id=com.gingerlabs.notability&hl=en&gl=US |
| S8 | 23 Nov 2026 | https://support.gingerlabs.com/en-us/articles/16300220-app-update-history |
| S9 | snapshot 14 Sep 2026 | http://web.archive.org/web/20260914025205/https://notability.com/pricing |
| S10 | live | https://notability.com/pricing |
| S11 | undated | https://notability.com/about-us |
| S12 | undated | https://notability.com/download |
| S13 | snapshots 13 Nov 2025, 11 Jan 2026 | http://web.archive.org/web/20251113112107/https://notability.com/pricing · http://web.archive.org/web/20260111182811/https://notability.com/pricing |
| S14 | live UI strings inside the page | https://notability.com/pricing |
| S16 | updated 16 Dec 2026 | https://play.google.com/store/apps/details?id=com.gingerlabs.notability&hl=en&gl=US |
| S17 | Dec 2026 | https://support.gingerlabs.com/en-us/articles/16300007-notability-classic |
| S18 | undated | https://support.gingerlabs.com/en-us/articles/16300172-notability-subscription-faq |
| S20 | Dec 2026 | https://support.gingerlabs.com/en-us/articles/16300035-notability-cloud-faq |
| S21 | Dec 2026 | https://support.gingerlabs.com/en-us/articles/16300031-troubleshooting-missing-notes-in-notability-cloud |
| S22 | 23 Nov 2026 | https://support.gingerlabs.com/en-us/articles/16300000-notability-for-android-faq (templates: .../17037443-business-templates) |
| S23 | Dec 2026 | https://support.gingerlabs.com/en-us/articles/16300123-android-settings |
| S24 | undated | https://support.gingerlabs.com/en-us/articles/19150293-podcast-your-notes-pro |
| S25 | undated | https://support.gingerlabs.com/en-us/articles/18567238-connect-notability-to-claude-chatgpt-and-other-ai-apps |
| S26 | 11 Aug 2026; updates undated | https://finance.yahoo.com/technology/ai/articles/notability-brings-fully-native-ai-130500221.html · https://support.gingerlabs.com/en-us/articles/18340534-latest-android-app-updates |
| S27 | 25 Aug 2026 | https://support.gingerlabs.com/en-us/articles/16635686-web-app-faq |
| S28 | 25 Aug 2026 | https://support.gingerlabs.com/en-us/articles/16634098-notability-for-windows-and-mac |
| S29 | undated | https://support.gingerlabs.com/en-us/articles/16300010-notability-cloud-version-history |
| S30 | undated | https://support.gingerlabs.com/en-us/articles/16300145-syncing-notes-across-devices-with-notability-cloud |
| S31 | undated | https://support.gingerlabs.com/en-us/articles/16636509-recently-reported-issues |
| S32 | 10 Aug 2026 | https://www.androidpolice.com/i-discovered-why-notability-on-android-is-not-worth-the-hype/ |
| S33 | 15 Aug 2026 | https://www.makeuseof.com/i-survived-college-this-note-taking-app-android/ |
| S34 | updated 31 Oct 2026 | https://www.whistleout.com/CellPhones/Apps/notability-app-review |
| S35 | updated 4 Nov 2026 | https://paperlike.com/blogs/paperlikers-insights/best-note-taking-apps-iPad |
| S36 | 1 Sep 2025 | https://www.macobserver.com/ipad/best-note-taking-app/ |
| S37 | 25 Mar 2025 | https://www.techradar.com/pro/software-services/notability-review |
| S38 | 29 Sep 2026 | https://notesforipad.com/guides/goodnotes-vs-notability/ |
| S39 | undated | https://en.wikipedia.org/wiki/Notability_(application) |
| S40 | dates above | https://www.youtube.com/watch?v=hFErPbt0q2E · _45BBDs3PAI · FOz49uern98 · jpvo7aHoma4 · e9WLLDlD5II · _UmW7WUSsdU · 5-EVJ0FGzAE |
| S41 | 2 Nov 2021 | https://www.imore.com/notability-users-will-no-longer-lose-features-they-paid-part-apps-impending-freemium-switch |
| S42 | 1–2 Nov 2021 | https://www.macrumors.com/2021/11/02/notability-users-frustrated-subscription-model/ · https://9to5mac.com/2021/11/01/notability-shifts-to-freemium-model/ |
| S43 | 2 Nov 2021 | https://medium.com/produclivity/notability-and-the-subscription-model-progress-or-betrayal-c15cefc6bfbd |
| S44 | 24 Mar 2026 | https://www.prnewswire.com/news-releases/notability-for-business-brings-handwriting-first-productivity-to-teams-302722931.html |
| S45 | effective 20 Jul 2026 | https://support.gingerlabs.com/en-us/articles/16300006-notability-learn-guarantee-terms-conditions |
| S46 | undated, search summary only | https://tracxn.com/d/companies/ginger-labs/__2ej_5JwBWPw0FCqY6NjHzj2j-x9ZhFOB7-uLCK9f46I |
| S47 | 1 Sep 2026 | https://x.com/NotabilityApp/status/2094898855792050212 (first post read through X's embed service) |
| S48 | incidents Jan–Sep 2026 | https://status.notability.com/api/v2/incidents.json |
| S49 | 29 Aug 2026 | https://statusgator.com/services/notability |

"Dec 2026" means the help page said it was updated recently ("over a week ago"), with no exact date.
