# Ask AI sidebar: spec, UNFINISHED

**State on 29 December 2026: unfinished, handed over.** Part 1 is newer and wins where it differs from Part 2. Part 2 is a full copy of the live document. No app code exists. The adversarial reviews (speed, screen and ease of use, how cleanly it builds, safety of the notes) have **not** been run.

## Part 1: decisions and findings not yet in the document

### Still to write
1. A finished decision tree. The draft below has not been reviewed.
2. Drawings of the screen with the chat **closed**, in both orientations. The document only draws it open.
3. The settled choices, marked so that Raahil can change them. Draft below.
4. The reviews, their fixes, and cutting whatever adds clutter. Raahil: "center around clean, useful features with it."

### Order changed: ChatGPT's website first
Part 2 says to ask OpenAI and test route A before building route B. That is reversed, because everything is to be built before testing on the iPad and route A waits for OpenAI's answer. **Build route B first** (one tap on ChatGPT's website, else copy and Paste). Put sending behind one small interface so route A can be added later. Do not ship route A until OpenAI confirms that this private app may use it.

### Draft decision tree
```text
Tap a preset, or circle and Ask
|- Page not ready or damaged -> "This page isn't ready yet." Nothing copied or sent. Stop.
|- Make the page picture (whole page; orange box around a circled part)
|- Offline -> "You're offline. Nothing was sent." Question stays ready. Stop.
|- ChatGPT
|  |- First time -> show exactly what will go, ask once
|  |- Signed out -> site's sign-in page; question stays ready; nothing sent by itself afterwards
|  |- Message box has words -> stop and ask
|  |- Robot check -> stop, never try to pass it
|  |- Picture attached within 10 s -> send once
|  |- Not attached, or site changed -> send nothing, copy, "Tap Paste."
|- Claude or Gemini
   |- Copy picture and question, open the site in Apple's Safari view
   |- You tap the message box, Paste, Send
   |- Signed out -> site's sign-in page; question stays ready
   |- Copy expired or replaced -> "Copy again"
   |- Only picture or only words arrive -> question is printed on top of the picture
   |- Google refuses sign-in in the Safari view -> Gemini opens beside Notes, question copied

Answer copied, then Paste in the strip
|- Expected layout -> preview -> New page | Beside my writing -> Add (one undo)
|- Other layout -> same preview as plain text, nothing dropped
|- Equation not understood -> stays as typed text
|- Clipboard empty or not text -> say so, add nothing
|- Note is Read Only -> say so, add nothing
```

| Button | ChatGPT | Claude, Gemini | Can add to the note |
| --- | --- | --- | --- |
| Teach me this, Check my work, Hint, Quiz me | one tap | copy, Paste, Send | by Copy, then Paste in the strip |
| Summarize | one tap | copy, Paste, Send | same, with the fixed layout |
| Ask AI on a circled part | type a question or pick a preset, then Ask | same, then Paste, Send | same |

### Draft screen layout
```text
Landscape, closed                     Landscape, open
+------------------------------+      +------------------------------+
| tabs                         |      | tabs                         |
| toolbar              Ask AI  |      | toolbar             [Ask AI] |
|                              |      |                 | GPT Cl Gem |
|            page              |      |      page       | presets    |
|                              |      |                 | strip      |
|                              |      |                 | chat       |
+------------------------------+      +------------------------------+
Portrait, closed                      Portrait, open
+------------------+                  +------------------+
| tabs             |                  | tabs             |
| toolbar   Ask AI |                  | toolbar  [Ask AI]|
|                  |                  |       page       |
|       page       |                  |--- drag line ----|
|                  |                  | GPT  Claude  Gem |
|                  |                  | presets          |
|                  |                  | chat, bottom 45% |
+------------------+                  +------------------+
```
Closed, the only difference from today is one toolbar button.

### Settled for now, Raahil can change each
| Choice | Recommendation |
| --- | --- |
| ChatGPT route | Website first, Sign in with ChatGPT later |
| Starts on | ChatGPT, then whichever was used last |
| Presets | Five fixed, editable |
| Circled part | Whole page goes, orange box marks the part |
| Placement | Right in landscape, bottom in portrait |
| Summary covers | One page, or the circled part |
| New page goes | After the current one |
| First send on ChatGPT | Shows what will go and asks once |
| AI additions | Labeled |
| Mac helper, paid keys | Left out |

Ideas for less clutter, not yet settled: one row of short preset names (Teach, Check, Hint, Quiz, Summarize); editing presets in Settings instead of by holding; showing the strip only after something was copied or sent; dropping the "only the circled part" choice and the left-handed setting from the first version; moving the divider as a line and resizing the page and website once, on release.

### Code findings, read at `3b2d47e` on `claude/letters-in-math`
- **Screen:** `EditorScreen.full` and `.compact` both call `page(topRoom:)`. The sidebar goes beside or below that area, under the toolbar. `TranscriptPanel` already opens on the trailing edge of the page, so decide what happens when both are open.
- **Toolbar:** `BarLayout` in `Sources/NotesCore/Editor/Tools.swift` drops `.record` first in a narrow window. A new button needs a case there, a place in `button(_:)`, an entry in `missing(_:)` and in the Options menu. `Tests/NotesCoreTests/EditorTests.swift` tests `BarLayout`.
- **Resizing:** `PageStackView.arrange` waits when a stroke or pinch is going on, and keeps what the person looks at in place. `PageCanvas.layoutSubviews` calls `refit()` when one page is shown at a time. That second path was not checked for a stroke in progress.
- **Lasso menu:** `Lasso.editMenuInteraction(_:menuFor:suggestedActions:)`. Its order is Erase, colors, thickness, Convert, Cut, Copy, Duplicate, and it hides what does not fit, so Ask AI belongs early. `picked.frame` is the circled area in page units.
- **Page picture:** `AppState.picture(_:in:dark:)`, then `PagePicture.image(width:)`. It draws at scale 2, so width 750 gives about 1,500 pixels. It returns nil for a damaged page. Answers to handwritten sums are in `written`, which `picture` does not fill.
- **Adding pages:** `DocumentEditor.insert(_:at:)` adds several pages as one undo step. `edit(_:group:)` changes one page. All changes go through `Session.change`, which refuses when read-only. Call `canvas.finishEditing()` first. After waiting, check that the same note is still open, as `addPDF` does.
- **Text and math:** `TextBox` and `MathLine` have no field for an AI label, so use ordinary text. `LatexSource.read(_ tokens:known:degrees:)` already turns LaTeX tokens into the app's math and throws on what it does not know. It takes tokens, not a string.
- **Paste on the page:** `Lasso.paste` accepts only the app's own clipboard type. Pasting outside text is new work. So is dropping text or pictures on a page: the only drop target today reorders page thumbnails.
- **Settings:** `SettingsScreen` is a `Form`. `AppState` keeps settings in `UserDefaults` and skips that in tests (`NOTES_TEST_LIBRARY`).
- **Project file:** it uses synchronized folders, so new files under `App/Notes` should need no project edit.
- **No GitHub workflows** exist in the repository. Building the app needs a Mac with Xcode. `swift test` covers `NotesCore` only.

### Research findings beyond Part 2 (read 29 December 2026)
- Sign in with ChatGPT: callback `http://127.0.0.1:1455/auth/callback`, first `client_id=dynamic_agent_client`; `POST https://api.openai.com/v1/responses` with `store: false` and `stream: true`; finished only on `response.completed`; no `previous_response_id`, `max_output_tokens` or `temperature`. Tokens belong in the Keychain. OpenAI's interest form: https://openai.com/form/sign-in-with-chatgpt-interest/
- Copying for this iPad only: pasteboard with the local-only option and a 10-minute expiry. `changeCount` notices a copied answer. `UIPasteControl` reads it without a permission question.
- Apple's review rule 5.1.1(vii) says a Safari view must be visible and not covered. The app cannot see into or control it.

### Rules
- Never disguise the browser, read or store passwords, or get past a robot check. Try no subscription sign-in on Raahil's behalf.
- Nothing leaves the iPad except on Raahil's tap.
- Never change a test's expected result to make it pass. Never uninstall the app on the iPad.
- Raahil asked that sim and real iPad testing be left for later.

### Not tested
The Safari view in a sidebar, any sign-in, pasting picture and text together, one tap on ChatGPT, Sign in with ChatGPT on iPad, and whether the sites keep to the summary layout. Signed out, all three sites loaded and fit at 420 points wide in a plain Mac web view.

### Only Raahil can do
Ask OpenAI about route A, say which sign-in they use for ChatGPT (Google sign-in will not work in route B), and sign in on the iPad.

---

## Part 2: copy of the live document

Live document: https://claude.ai/artifact/1c6tATpXLUSB8iERdMzTgS

### Ask AI sidebar: audit and spec

Dec 29, 2026 · @Raahil

#### Verdict

The idea is worth building, and it can use the accounts you already pay for. **ChatGPT should get true one tap, once OpenAI’s rules and a test on your iPad confirm it. With Claude and Gemini, the button copies your page and question, and you tap Paste and Send.** Your Mac could later give those two one tap as well.

No app code is written yet. The audit settled six things:

| The idea | Problem found | What the spec does |
| --- | --- | --- |
| Buttons send by themselves | Claude’s terms forbid scripts on its website. ChatGPT’s don’t mention one message per tap. Google won’t sign you in where a script could run | One tap for ChatGPT. For Claude and Gemini the app copies, and you paste and send |
| Sign in inside the app | Google does not accept sign-in from a browser the app controls | Use Apple’s own Safari view for Claude and Gemini, which the app cannot see into or control |
| Send only the circled step | A step alone often lacks the line it came from | Send the page with a box around the circled part |
| Sidebar in portrait | It would squeeze the page to about two thirds of its width | In portrait it opens along the bottom |
| Copy the page picture | Apple’s shared clipboard could pass it to your other devices | Copy for this iPad only, and clear it after 10 minutes |
| AI writes into your notes | The websites can’t reach into the app | You copy the answer, and the app adds it as a page or text box |

#### How your question gets sent

|  | First version | Taps for a preset | If that fails |
| --- | --- | --- | --- |
| ChatGPT | Sign in with ChatGPT, inside the app. If OpenAI doesn’t allow it for this app, one tap on the website | 1 | Copy, then you Paste and Send |
| Claude | Website in the sidebar | 4: the button, the message box, Paste, Send | Its own app beside Notes |
| Gemini | Website in the sidebar | 4, the same | Its own app beside Notes |

##### ChatGPT, route A: sign in with your plan

OpenAI has an official way for other apps to use a ChatGPT plan, called [Sign in with ChatGPT](https://developers.openai.com/siwc/token-sharing-open-source). It needs no Mac, no key and no script. It takes pictures and lets the AI use the app’s own actions, so a summary page needs no copying.

- **Who it is for:** “open-source and locally hosted apps”. Paid or remotely hosted apps must ask OpenAI first.
- **What is unclear:** the pages don’t define those words, and never say whether an iPad app may use it. Sign-in must return to an address on the same device, which has to be tested on iPad.
- **What it uses:** your plan’s Codex allowance, shared with everything else that draws on it. You can cap or disconnect the app in ChatGPT’s settings.
- **What you lose:** these chats appear in the app, not in your ChatGPT history.

**Recommended: ask OpenAI whether this private app may use it, and test it before building route B.** If the answer is yes, route B isn’t needed.

##### ChatGPT, route B: one tap on the website

Your tap makes the app paste one picture and one question into the open chat, then press Send. OpenAI’s [terms](https://openai.com/policies/terms-of-use/) ban “Automatically or programmatically extract data or Output” and bypassing “any protective measures”. Neither describes sending one message on your own tap, and nothing says it is allowed either. OpenAI can still limit accounts as it sees fit.

- It acts only on your tap, sends once, and never reads the answer.
- If the message box already has words in it, it stops and asks.
- If the site shows a check for robots, it stops. It never tries to get past one.
- If the picture isn’t attached within 10 seconds, nothing is sent and the question is copied for you to paste.
- It needs a browser the app controls, so Google sign-in won’t work there. If you use Google for ChatGPT, OpenAI may let you [add a password](https://help.openai.com/en/articles/4936824-changing-your-account-sign-in-method) in its settings.

##### Why Claude and Gemini need Paste

- **Claude:** its [terms](https://www.anthropic.com/legal/consumer-terms) ban access “through automated or non-human means, whether through a bot, script, or otherwise”, except with a key or permission.
- **Gemini:** Google’s [terms](https://policies.google.com/terms) ban “using automated means to access content” where a site’s instructions for robots disallow it, and [Gemini’s](https://gemini.google.com/robots.txt) disallow its chat pages. Whether that covers one tap by you is unclear. The sign-in rule settles it: a page the app can control is one Google won’t sign you in to.

##### Can the app use the other subscriptions directly?

Building your own terminal is fine. What matters is whether the company lets another app use its sign-in.

|  | Another app using the sign-in | Its own tool, run on your Mac |
| --- | --- | --- |
| ChatGPT (Codex) | Yes, through route A, if this app qualifies | Included in Plus. OpenAI recommends a key for automation, but doesn’t forbid this |
| Claude (Claude Code) | No. Anthropic [“does not permit third-party developers to offer Claude.ai login”](https://code.claude.com/docs/en/legal-and-compliance) | Seems allowed for only you, with the unmodified tool and your own sign-in. The page doesn’t mention helpers like this |
| Gemini (Antigravity) | No. The [terms](https://antigravity.google/terms) ban using its sign-in “directly within third-party software” | Yes. The terms name running it without its window, and calling it from other software |

Gemini CLI itself stopped covering personal plans on 18 June 2026. Antigravity replaced it.

##### The Mac helper: later, alongside the sidebar

A small private program on your Mac would take the page and question from the iPad, run the company’s own tool, and send the answer back. It would give Claude and Gemini one tap and let them add to notes. It does not replace the sidebar, because it stops working when the Mac does.

| Weak point | What it means |
| --- | --- |
| Mac asleep | Your Mac is set to sleep after 1 minute on battery. It has to be plugged in and kept awake |
| Away from home | It needs a private network between the two devices. School Wi-Fi may block a direct link |
| Who can use it | Only your iPad, with a secret made when you pair them. It is never open to the internet |
| Your files | The tools can read files and run commands. The helper must switch that off and use a separate Mac user with no access to yours. Codex can still read files in its safest mode, so it needs that most |
| Pictures | Codex takes them directly. For Claude Code and Antigravity, no picture option was found for this use, so it needs a test |
| Limits | Shared with your normal use of each plan |
| Speed | Not measured. Expect it to be slower than a chat, because the tool starts up each time |

A small rented server would solve the sleeping Mac, but it costs money every month and holds your sign-ins on someone else’s computer. It is not recommended.

##### Paid keys

These work anywhere with one tap, at about 2 cents a question or $12 a month for 20 a day. That estimate uses Claude Sonnet 5.6, one page picture and an answer of about 1,200 tokens. ChatGPT Plus does not include this. Claude’s Max, Ultra and Team plans do [include monthly credits](https://platform.claude.com/docs/en/about-claude/api-credits-for-subscribers), so check this if you have one of them.

#### The screen

*Diagram: The AI sits beside the page in landscape and below it in portrait (Ask AI sidebar · landscape and portrait, not to scale)*

Pages · Search · Lasso · Pen · Eraser · Text · Ask AI\
Erase \| Color \| Ask AI\
ChatGPT · Claude · Gemini · Teach me this · Check my work · Summarize · Hint · Quiz me\
Page 4 and question sent · Claude, Gemini: copied to paste\
Your chat, or the website · with your own account · Message box\
Landscape. Drag the line to resize it. Drag it to the edge to close it.\
Lasso · Pen · Eraser · Ask AI · ChatGPT \| Claude \| Gemini · Teach · Check · Hint · Quiz · Summarize · The chat\
Portrait. The page keeps its full width.\
One button opens and closes it · Closed, the app looks as it does now. · Presets are always in the same place · Hold one to change its words. · You see what was shared · The small picture is exactly what went along. · A circled part gets an orange box · The rest of the page goes along as context.

- **Size in landscape:** it opens at 400 points, a bit under a third of your 13-inch screen. It can go from 340 points to half the screen, and remembers its size.
- **Size in portrait:** it opens over the bottom 45%, and moves above the keyboard while you type.
- **Left-handed:** a setting puts it on the left in landscape.
- **Small windows:** below 700 points wide it covers the notes, with a clear Close button.
- **Your place:** the part of the page you were looking at stays in view when it opens or closes. The toolbar doesn’t move.

#### Preset buttons

The buttons are fixed and you can edit them. Auto-made buttons would change place and wording each time, and making them would mean sending your page before you asked.

| Button | What it asks |
| --- | --- |
| Teach me this | Teach me what is on this page, step by step, at the level of my notes. Start with the main idea, then one short worked example. End with one question to check I understood. |
| Check my work | Check my work line by line. Tell me the first line that is wrong and why, but don’t give the full solution. If it is all right, say so. If you can’t read something, ask. |
| Hint | Give me one small hint for the next step. Don’t give the answer. |
| Quiz me | Quiz me on this page. Ask one question at a time and wait for my answer. |
| Summarize | Summarize this page for studying. Answer in one code block with a title, short headings, bullets, and each equation on its own line in LaTeX. Use only what is on the page, and mark anything you can’t read. |

With something circled, each one adds: *Focus on the part inside the orange box. The rest of the page is for context.*

- **What goes with it:** one picture of the current page, about 1,500 pixels wide, with your writing, text, pictures and any PDF behind it.
- **What never goes with it:** other pages, the note’s name, recordings, or anything else on screen.
- **Zoomed in:** the whole page is still sent. Circle a part to point at it.
- **Editing:** hold a button to change its name or words, move it or delete it. A plus at the end adds your own.
- **Same chat:** the question goes into whichever chat is open, so follow-ups work. The website’s own button starts a new one.

#### Circle and ask

1. Circle a step with the lasso. The menu shows **Erase, Color, Ask AI**.
2. Tap **Ask AI**. A small box opens beside the circled part, with a line for your question and the presets.
3. Type, write with the Pencil or use the keyboard’s microphone: “Where did this angle come from?” Then tap **Ask**.
4. The sidebar opens. A strip shows a small picture of exactly what was sent or copied. Tap it to see it large. The question box also has a choice to use only the circled part.
5. ChatGPT has already sent it. For Claude and Gemini, tap the message box, then **Paste**, then **Send**.

Your selection stays, and nothing on the page changes. Asking never adds an undo step.

#### Bringing answers into the note

- **Text:** select it, then drag it onto the page. It becomes a text box where you drop it, sized to fit, and one undo removes it.
- **Pictures:** drag them in the same way.
- **Equations:** dragging often scrambles them. Tap the website’s Copy button instead, then hold on the page and tap **Paste**. Equations the app understands become typed math. The rest stays as text, and nothing is dropped silently.
- **Read Only notes:** the page refuses the drop and says why.

#### AI that adds to your notes

**This works without a paid key, by letting the app do the adding.** The preset asks the website to answer in a simple layout. You copy the answer, and the app turns it into a page or a text box.

1. Tap **Summarize** for the page, or circle a section and choose it there. It is sent like any other question. With ChatGPT route A, skip to step 4, because the app gets the answer itself.
2. The answer comes back in one block, with its own Copy button. Tap **Copy**.
3. The strip in the sidebar changes to “Answer copied”, with a **Paste** button. Tap it.
4. A preview shows how it will look. Choose **New page** or **Beside my writing**, then **Add**.

The layout is a title, short headings, bullets and equations on their own lines. A block keeps equations as typed code, so copying should not scramble them.

**What the app can do with an answer:** add a page after this one, or add a text box in empty space. Nothing else.

- You choose the action. Nothing written in the answer can choose it, so a strange answer can only ever become text.
- It never changes, moves or deletes your handwriting.
- Each addition is labeled, such as “AI summary, ChatGPT, 29 Dec”, also in PDFs.
- One undo removes all of it, even if it filled two pages.
- If the layout is off, the words are added as plain text. An equation the app can’t read stays as typed code.

| Way to do it | Quality | Cost | Privacy | Verdict |
| --- | --- | --- | --- | --- |
| You tap Copy, the app adds it | The full ChatGPT, Claude or Gemini | Nothing extra | Same as asking a question | **First version** |
| The app reads the website by itself | The same | Nothing extra | The app would see your chats | No. OpenAI’s and Claude’s terms forbid extracting data automatically, and it breaks when a site changes |
| Paid key, where the AI uses the app’s actions directly | The same class of AI | About 2 cents for one page, 9 cents for ten | Pages go to that company | Best later upgrade, with no copying |
| Apple’s AI on the iPad | Weaker, and not tried on handwriting or math | Free | Stays on the iPad | Try later for short summaries. Reports put its memory at only 4,000 to 8,000 tokens |
| A real MCP server | The same class of AI | Hosting | Notes must be reachable on the internet | No. [ChatGPT’s help page](https://help.openai.com/en/articles/12584461-developer-mode-apps-and-full-mcp-connectors-in-chatgpt-beta) offers it for Business, Enterprise and Edu, not Plus. [Claude](https://support.claude.com/en/articles/11175166-get-started-with-custom-connectors-using-remote-mcp) allows it, but can’t reach an iPad directly |

A paid key or Apple’s AI would later get four actions: read this page, read the circled part, add a page, add a text box. The preview, label and undo stay the same.

How well each website keeps to the layout is not tested yet, because that needs your signed-in accounts.

#### ChatGPT, Claude and Gemini

A switch at the top of the sidebar changes between the three. It remembers your last one and starts on ChatGPT. A question that is ready stays ready when you switch.

|  | How it opens | Sign-in |
| --- | --- | --- |
| ChatGPT | Route A: our own simple chat. Route B: the website in a browser the app controls | A: OpenAI’s page in Safari. B: email or Apple, not Google |
| Claude | Apple’s Safari view. Its terms ask for ages 18 and up | Email, Apple or Google |
| Gemini | Apple’s Safari view | Google only |

**Your student Gemini plan.** Google’s [student offer](https://support.google.com/googleone/answer/17422238?hl=en) needs a personal Google account, and school accounts don’t qualify. If yours came from Google, sign in with that personal account. If your school gave you Gemini, it uses the school’s sign-in page, and the school decides what is allowed.

**Sign-in.** Claude and Gemini open in Apple’s Safari view. Google [rules out browsers an app controls](https://developers.google.com/identity/protocols/oauth2/policies), and [its own post names Apple’s Safari view](https://developers.googleblog.com/upcoming-security-changes-to-googles-oauth-20-authorization-endpoint-in-embedded-webviews/) as a way to open other websites. You sign in once for each, and it should last between uses. The app never sees your password.

**If Google still refuses.** Gemini then opens in its own app or Safari beside Notes, with the question already copied. ChatGPT and Claude stay in the sidebar with email sign-in.

| Other ways to do Gemini | Why not first |
| --- | --- |
| A browser the app controls | Google may block sign-in, and disguising the browser is ruled out |
| Gemini’s own app beside Notes | Works with your account, but takes more steps and has no sidebar. Kept as the fallback |
| A paid Gemini key | One tap, but costs money and keeps no history in Gemini |

What was checked: all three sites loaded, signed out, in a plain app browser on the Mac at sidebar width. Nobody signed in, and Apple’s Safari view was not tried.

#### Privacy

- Nothing from your notes leaves the iPad without your tap. With ChatGPT, tapping a preset or Ask sends at once, and the first time the app shows what will go and asks. With Claude and Gemini it leaves when you tap Paste, which can upload the picture before you tap Send. After that, the company’s own privacy settings apply.
- The website only loads when you open the sidebar. The rest of the app stays offline.
- The app can’t see Claude or Gemini chats. On ChatGPT’s website it only pastes and sends, and never reads chats or passwords. With route A, chats and the sign-in stay on this iPad.

#### When something goes wrong

| What happens | What you see |
| --- | --- |
| No internet | “You’re offline. Nothing was sent.” The question stays ready, and notes work as normal |
| Website is down or slow | The site’s own message, with Reload and the switch to another AI |
| Signed out | The site’s sign-in page. The question stays ready |
| The copied picture expired or was replaced | **Copy again** in the strip |
| A site takes only the picture or only the words | The question is printed at the top of the picture, so one Paste carries both |
| The page is still loading or damaged | “This page isn’t ready yet.” Nothing is copied |
| You are recording | Recording goes on. If the website takes the microphone, the app says recording has paused |
| Your palm touches the sidebar while writing | Ignored while the Pencil is on the page |
| ChatGPT changed its site, so one tap fails | “Couldn’t send it. It’s copied, so tap Paste.” It never sends half a question or sends twice |
| Your plan’s limit is used up | The app says so, and when it resets if OpenAI tells it. The switch to another AI is right there |

#### First version

**In:** the sidebar, the switch between three AIs, five editable presets, Ask AI on a circled part, one tap for ChatGPT, dragging answers in, and adding an answer as a page or text box.

**Left out:** the Mac helper, paid keys, summaries of several pages at once (unless the test below shows that several pictures paste well), a general browser, an AI that runs on the iPad, automatic watching of your handwriting, and auto-made buttons.

#### Prove these before building the rest

A small test app on your real iPad should answer these first, because they decide whether the design holds:

1. OpenAI’s answer on whether this private app may use Sign in with ChatGPT, then whether sign-in works on iPad.
2. If not, whether one tap reliably attaches the picture and sends it on ChatGPT’s website. Try 20 times and expect 20 single sends or a clean fallback.
3. Apple’s Safari view works inside a sidebar and can be resized. If not, Claude uses a plain app browser with email sign-in, and Gemini opens beside Notes.
4. You can sign in to all three, and are still signed in the next day.
5. One Paste puts both the picture and the question into Claude and Gemini.
6. Text dragged from an answer lands in the note.

Two more decide how good summaries can be: whether several page pictures paste at once, and whether each site keeps to the layout. Try 10 real pages of yours on each site, half of them math.

#### Done means

- From circling to a question ready to paste takes under 10 seconds.
- Opening, resizing and closing the sidebar never moves, changes or loses ink, also in the middle of a stroke.
- With the sidebar closed, writing is as fast as before.
- Turning off the internet affects nothing but the sidebar.

#### For whoever builds this

- The code is in the private repository RaahilRussell/ipad-notes. It must stay private. Start from the newest `claude/letters-in-math` and read `HANDOFF.md` first.
- The app targets iPadOS 18 and has one window. The toolbar and page area are in `App/Notes/Editor/EditorScreen.swift`, the lasso menu in `Lasso.swift`, page pictures in `Export.swift`, and text boxes in `Sources/NotesCore/Domain/Items.swift`.
- Building needs a Mac with Xcode. Signing in, pasting and the Pencil can only be proven on the real iPad.
- Never disguise the browser, reuse Codex’s own sign-in, or read a tool’s saved sign-in.
- Route A technical limits: the return address is on `127.0.0.1`, answers must stream, and nothing is stored at OpenAI’s side (`store: false`), so the app sends earlier messages again.

#### Sources

Read on 29 December 2026: [Claude prices](https://platform.claude.com/docs/en/about-claude/pricing), [Claude picture sizes](https://platform.claude.com/docs/en/build-with-claude/vision), [OpenAI prices](https://developers.openai.com/api/docs/pricing), [Gemini prices](https://aistudio.google.com/docs/pricing), [Gemini key terms](https://aistudio.google.com/docs/terms), [Ask Goodnotes](https://goodnotes.com/blog/ask-goodnotes). Apple’s page on its Safari view could not be read. The memory size of Apple’s AI comes from developer blogs that disagree, not from Apple.
