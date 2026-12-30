# Ask AI sidebar: audit and spec

29 December 2026

## In short

Ask AI is one new button in the toolbar. It opens ChatGPT, Claude or Gemini beside your page, with your own accounts and nothing extra to pay. A button such as **Teach me** makes a picture of the page and asks. **ChatGPT gets it in one tap. For Claude and Gemini the app copies it, and you paste and send.** Answers come back into the note as a new page or a text box.

It is built, and it runs on an iPad simulator, where all three websites load. **Nobody has signed in to any of them with it yet, and it has not run on a real iPad.** The last section lists what to try first.

## What the audit found

| The idea | The problem | What was decided |
| --- | --- | --- |
| Buttons send by themselves | Claude's terms ban scripts on its website. ChatGPT's terms don't mention one message per tap. Google won't sign you in where a script could run | One tap for ChatGPT. Copy, then you paste and send, for the other two |
| One tap is just a faster screenshot | True for ChatGPT, as far as its terms say. OpenAI can still limit an account as it sees fit | It sends one message for one tap, and never reads the answer |
| AI writes into your notes | A website can't reach into the app, and reading chats automatically is banned | You tap Copy and Paste, and the app builds the page or text box |
| Buttons made up by AI | They would move and change, and your page would have to be sent before you asked | Five buttons that stay the same until you change them |
| Send only what you circled | One step alone often lacks the line it came from | The whole page goes, with an orange box around the part |
| Sidebar on an upright iPad | It would squeeze the page | It opens along the bottom |

## The screen

![The screen, closed and open](ask-ai-screens.svg)

- **Closed:** only the Ask AI button is new. No website loads until you open it for the first time. After that it is kept, so your chat is still there when you open it again, until the iPad runs short of memory.
- **Open:** from top to bottom, the name of the AI, the buttons, a strip that says what is going on, and the website. The strip is there only when it has something to say. Tap the name to choose another AI, add a copied answer, make a button, or start the website again.
- **Your own question:** a box under the buttons, for typing or the Pencil. The keyboard button in its corner brings the full keyboard after the Pencil. Beside Ask, choose what goes along: no page, this page, or the last 2 to 5, counted back from the open page. The choice also holds for the buttons and is remembered. With nothing written, the button is Add Picture: the picture goes into the chat and is not sent. Hold a button such as Hint, then Change Before Asking, to edit its words first. What you wrote stays until it was sent.
- **Size:** 400 points beside the page, or 45% of the height below it. Drag the bar to resize, or to the edge to close. The size is remembered. Closing while a question is being sent stops it.
- **Small windows:** under 700 points wide, the sidebar covers the page. Close brings the page back.
- **Claude and Gemini** show Safari's own bar as well. Its Close closes the sidebar, so the app shows no second one. The website is still there when you open it again.
- **While you write:** the buttons and the website ignore touches, also just after a stroke, so a resting palm can't send anything. The page never changes size in the middle of a stroke.

## Decision tree

![The decision tree](ask-ai-decisions.svg)

What the strip says when something is in the way:

| What happened | What you see | Was it sent? |
| --- | --- | --- |
| The page is still loading | "This page can't be read now. Nothing was sent." | No |
| Part of the page can't be read | "Part of this page can't be read. Nothing was sent." and **Continue Anyway** | No |
| No internet | "You're offline. Nothing was sent." Try Again waits there | No |
| Signed out of ChatGPT | "Sign in below, then try again." | No |
| ChatGPT checks that you are a person | It stops, and you do the check yourself | No |
| Your own words are in the message box | "The message box isn't empty. Clear it there, then try again." | No |
| ChatGPT is still answering | "ChatGPT is still answering. Try again after that." | No |
| ChatGPT did not load | "Nothing was sent." Try Again waits there | No |
| The picture won't attach, or the site changed | It is copied, and you paste it by hand | No message |
| Everything is in the box, but Send isn't ready | "Not sent yet. It's in the message box, so send it there." | No message. You send it |
| It can't be sure whether it was sent | "It may have been sent. Look at the chat first." It never tries twice by itself | Maybe |
| You tapped Stop | "Stopped. Look in ChatGPT's message box first." | Look there |

## The buttons

| Button | What it asks |
| --- | --- |
| Teach me | Teach this page step by step, with one short example and one question at the end |
| Check | Find the first wrong line and say why, without giving the solution |
| Hint | One small hint, not the answer |
| Quiz me | One question at a time |
| Summarize | A short summary in a layout that the app can turn into a page |

- Hold a button to edit, move or delete it. New Button is in the sidebar's menu.
- **What goes along:** one picture of the page you are on, with its writing, text, pictures and PDF.
- **What never goes along:** other pages, the note's name, or recordings.
- The question goes into the chat that is open, so follow-up questions work.

## Circle and ask

1. Circle something with the lasso and tap **Ask AI** in its menu.
2. Type a question, tap a button, or both. What you typed goes along with the button.
3. The sidebar opens and asks. The strip shows the picture that went along. Tap it to see it large.

Nothing on the page changes.

## Bringing answers into the note

- **Copy:** tap Copy on the website. The strip offers **Paste**. If you miss it, use Add Copied Answer in the sidebar's menu. Tap it, look at the preview, choose **New Page** or **Beside My Writing**, then **Add**.
- **Drag:** drag text or a picture from the website onto the page.
- **Layout:** on a new page, titles, headings and bullets are kept. Beside your writing it is one plain text box. Equations become readable text, such as x² + 3x or a/b. They are not live math, because the app would then try to solve them and show errors for letters without a value. An equation it can't read stays as it was typed.
- **Label:** what you add with Paste says where it came from, such as "AI summary, ChatGPT, 29 Dec", also in PDFs. What you drag in comes as it is, without a label.
- **Undo:** one undo removes all of it, even if it filled several pages.
- **Limits:** the app only ever adds: a page, a text box or a picture. It never changes your handwriting, and nothing written in an answer can choose an action.

## Your accounts

| | How it opens | Sign in with |
| --- | --- | --- |
| ChatGPT | A browser that is part of the app | Email or Apple. **Not Google**, which refuses this kind of browser |
| Claude | Apple's Safari view | Email, Apple or Google |
| Gemini | Apple's Safari view | The Google account that has your student plan |

If you use Google for ChatGPT, OpenAI may let you [add a password](https://help.openai.com/en/articles/4936824-changing-your-account-sign-in-method). If a site won't work in the sidebar, its menu opens it outside Notes. A question that isn't sent yet is copied, so you can paste it there. The app never sees or keeps a password.

## The rules that were checked

Read on 29 December 2026.

- **ChatGPT:** the [terms](https://openai.com/policies/terms-of-use/) ban "Automatically or programmatically extract data or Output" and getting around limits or protections. They name no rule about a script that sends one message on your tap. That is not the same as permission, and OpenAI could limit your account. If you would rather not risk it, turn off **Send in One Tap** in the sidebar's menu. ChatGPT then works like the other two.
- **Claude:** the [terms](https://www.anthropic.com/legal/consumer-terms) ban access "through automated or non-human means, whether through a bot, script, or otherwise".
- **Gemini:** Google [refuses sign-in](https://developers.google.com/identity/protocols/oauth2/policies) in a browser that the app controls.
- **Command-line tools:** an iPad can't run them, so your Mac would have to be awake and reachable. Anthropic [doesn't let other apps](https://code.claude.com/docs/en/legal-and-compliance) use a Claude sign-in, and [Google's terms](https://antigravity.google/terms) say the same for theirs.
- **Sign in with ChatGPT:** OpenAI has [an official way](https://developers.openai.com/siwc/token-sharing-open-source) for open-source and locally run apps to use your plan. It doesn't say whether an iPad app like this one may. The app doesn't use it. If you want it, [ask OpenAI](https://openai.com/form/sign-in-with-chatgpt-interest/) first. It would need no website and no copying.

## Privacy

- Nothing leaves the iPad without your tap. The first time, ChatGPT's button shows what will go and asks.
- Pasting can already upload the picture, before the message is sent. So if ChatGPT stops halfway, or you paste into Claude or Gemini and don't send, that company may still have the picture.
- A question that the app copies for you stays on this iPad and is gone after 10 minutes.
- The app sees that something was copied, not what it is, until you tap Paste.
- ChatGPT's website asks before it uses the microphone, and can't start it while you record a note.

## Left out, to keep it clean

A choice to send only the circled part, a left-handed setting, buttons made up by AI, watching your writing, several pages at once, paid keys, a helper on your Mac, and AI that runs on the iPad.

You can still change any of these: one tap for ChatGPT, which AI it starts on (ChatGPT, then your last one), the five buttons, and where new pages go (after the current one).

## How it was reviewed

Separate reviewers were told to break it, on speed, screen and ease of use, code quality, and the safety of your notes. A second round looked at the whole app and at pictures from the simulator. **Speed with a real Pencil has not been measured.** The script that sends to ChatGPT was tried on 30 imitation pages, such as slow uploads and lost clicks. It never sent twice, and never said "sent" when it wasn't.

| Found | Fixed |
| --- | --- |
| A palm resting on a button between two strokes could send the page | Touches during a stroke and just after it are ignored |
| Stop could be missed, and an old question could go out later | Stop ends the sending wherever it is |
| "Nothing was sent" was said when the picture may have been uploaded | The words now say which it is |
| Dark pages came out black on black | The picture is always on white |
| After a stopped question, a copied answer was not offered | It always is, and the menu has it too |
| Switching notes or AIs at the wrong moment got stuck, or sent to the other AI | It resets, or waits for your tap |
| Some odd text could freeze the preview | Checked with random text, and it stays quick |
| A page could change size under the pen | It waits for the end of the stroke |

## To try first on the iPad

1. **Sign in** to all three, and see if you are still signed in the next day.
2. **One tap on ChatGPT,** about 20 times. Each should send once, or stop and say why.
3. **Paste in Claude and Gemini:** see if one Paste brings both the picture and the question.
4. **Write with the sidebar open:** the pen should feel the same, and your palm should do nothing.
5. **Copy a summary into a note,** and drag some text in.


## For whoever builds on this

- Branch `claude/project-thread-juy10f`. The published copy is https://claude.ai/artifact/1c6tATpXLUSB8iERdMzTgS.
- `App/Notes/Ask/AskAI.swift` holds the state, `AskSites.swift` the websites and the one script, `AskSidebar.swift` the screen, `AnswerScreen.swift` the preview and drops. `Sources/NotesCore/Ask` turns an answer into pages and is tested by `AskTests`.
- If ChatGPT changes its site, only `ChatController.script` needs a new look. Whatever it doesn't expect ends before Send.
- Never disguise the browser, read a password, get past a robot check, or run a script on Claude's website. Never send without a tap.
- Sign in with ChatGPT, if OpenAI agrees: `http://127.0.0.1:1455/auth/callback`, `POST /v1/responses` with `store: false` and `stream: true`, tokens in the Keychain.
