# Shelves

A native macOS app for learning from what you watch and read. Search YouTube without the website,
keep videos and documents on shelves, read PDFs and articles, take notes, and turn highlighted
phrases into flashcards for Anki.

There is no feed. The start screen has a search prompt, starters drawn from your interests,
native content by language, your shelves, and a summary of the week. Nothing scrolls endlessly.

## What it does

**Watching**
- **Search** with filters for category, length, sort order, recency, captions and language.
  Results that match your interests rank first. Shorts can be shown in their own grid or hidden.
- **Native content by language.** Pick a language and browse documentaries, vlogs, news, comedy,
  music, cooking or science in it.
- **Channels.** Open any channel to see its latest uploads. Add a channel to one of your interests.
- **A player window** of its own, so search stays visible beside it. Playback resumes where you
  left off, and you can change speed, jump between chapters, and use Space and the arrow keys.
- **Transcripts.** Paste a transcript from YouTube's "Show transcript" panel. Timestamps jump the
  player, and the line being spoken is highlighted and followed.

**Reading**
- **PDFs**, including scanned ones, which are read with on-device OCR.
- **Articles** from a web address. The main text is kept in a readable column, so it still reads
  well offline.
- Both readers have a **contents** list on the left and **notes** on the right, each optional. The
  reader remembers where you stopped, and reading time counts in your history and review.

**Explaining and remembering**
- Select words in a transcript, article or PDF and choose **Explain**. Explanations cover the
  meaning, the grammar and a translation, in English or in the language the content is in.
- **Make Flashcard** turns an explanation into a card. **Save to vocabulary** keeps the phrase.
- **Flashcards** collect in a pile and export to an Anki import file, with the language and topic as
  tags and an option for reverse cards. Cards with a grammar section also appear on their own tab.

**Organising and reviewing**
- **Shelves** are folders for topics, nested as deep as you like. Drag to reorder, drag onto a shelf
  and hold to nest it, and play a shelf as one queue.
- **Notes** in Markdown, rendered in place as you go, with headings, task lists, callouts, tables,
  `[[wikilinks]]`, `#tags` and `==highlights==`. Export a note, or all of them, to `.md` files for
  Obsidian.
- **Interests** are your own topics, each with keywords, channels, a priority and a starter search.
  Optional weekly goals can be shown on the Desk.
- **History** of everything you've watched and read, grouped by day, with play-again and remove.
- **Weekly review** with watch and reading time, a daily chart, breakdowns by shelf and by
  interest, and a reflection box for each week.
- A **quota meter** in Settings estimates how much of the daily YouTube API quota the app has used.

## Keyboard shortcuts

| Shortcut | Where | Action |
| --- | --- | --- |
| ⌘F | anywhere | Focus the search field |
| ⌘1 / ⌘2 / ⌘3 | anywhere | Desk, Weekly review, History |
| ⌘[ | anywhere | Back |
| ⌘⇧E | anywhere | Export all notes |
| Return | selected text | Explain the selection |
| F / S / Esc | explanation open | Make flashcard / save to vocabulary / close |
| Space | player | Play or pause |
| ← / → | player | Back or forward 5 seconds |

## Requirements

- macOS 26 or later
- Xcode 27, or a Swift 6.2 toolchain
- A YouTube Data API v3 key, for search (free, see below)
- A Gemini API key, only if you want explanations (optional)

## Getting API keys

**YouTube (for search and channels)**

1. Create a project in the [Google Cloud Console](https://console.cloud.google.com/).
2. Enable **YouTube Data API v3** for it.
3. Create an API key under *Credentials*.
4. Paste it into **Shelves → Settings → Search**.

The free quota is 10,000 units a day. A search costs 100 units, so that's roughly 100 fresh searches
a day. Repeat searches are served from a cache, and the Settings screen shows an estimate of today's
use. Google's quota page is the source of truth.

**Gemini (for explanations, optional)**

Create a key in [Google AI Studio](https://aistudio.google.com/) and paste it into
**Shelves → Settings → Explanations**. The model name and the explanation language can be changed
there too.

## Build and run

```bash
swift test                 # run the test suite
swift run Shelves          # run from the terminal
```

To make a double-clickable app:

```bash
scripts/package.sh         # builds build/Shelves.app
scripts/package.sh --zip   # also zips it to build/Shelves.zip
```

The app is signed ad hoc, so it runs on your own Mac. Other Macs need it to be notarised by Apple, which
needs a paid developer account. Without that, people open it through **System Settings → Privacy &
Security → Open Anyway** after the first attempt.

To regenerate the app icon:

```bash
swift scripts/make_icon.swift
```

## Privacy

- Shelves, notes, transcripts, documents, history, flashcards and playback positions are stored as
  JSON in `~/Library/Application Support/YTClient/`. Nothing is uploaded from there.
- Searches and channel lookups go to the YouTube Data API with your key.
- When you ask for an explanation, the highlighted text and the lines around it are sent to Gemini
  with your key. Nothing else is sent.
- Language detection and OCR run on your Mac.
- Video playback uses YouTube's embedded player in a web view with no stored cookies or sign-in
  state.

Your YouTube and Gemini keys are stored in the app's preferences on your Mac and are never written to
this repository.

## Project layout

```text
Sources/YTClient/Core/   Models, storage, search, interests, review, Markdown, PDFs, articles,
                         explanations and flashcards. No UI.
Sources/YTClient/UI/     SwiftUI views, AppKit text views, and app state.
Tests/YTClientTests/     Unit tests for the core.
scripts/                 Packaging and icon generation.
Packaging/Info.plist     App bundle metadata.
Resources/AppIcon.icns   App icon.
DESIGN.md                Design decisions and tokens.
```

## Status

Shelves is a personal project that is still changing. Things to know:

- EPUB files are not yet supported. The reader shows a placeholder for them.
- Things that need a Mac and a real window to check (popover placement, the Explain bubble, PDF
  page restore and OCR on your own scans) have been built and unit-tested, but not every interaction
  has been tried on screen.
- The YouTube and Gemini APIs can change or add limits, and the app follows them only when updated.

## Licence

MIT. See [LICENSE](LICENSE).

The licence covers this code only. YouTube's content and API terms still apply to anyone who runs
the app, and so do Gemini's terms for explanations.
