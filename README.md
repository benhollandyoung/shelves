# Shelves

A native macOS app for watching YouTube without the website. Search, keep videos on shelves,
take notes, and see where your watching time went.

There is no feed. The start screen has a search prompt, starters drawn from your interests,
your shelves, and a summary of the week. Nothing scrolls endlessly.

## Features

- **Search** with filters for category, length, sort order, recency and captions. Results that
  match your interests rank first.
- **Shelves**: folders for topics, nested as deep as you like. Drag to reorder. Drag onto a shelf
  and hold to nest it. Play a shelf as one queue, with or without its subshelves.
- **Watch in a window** of its own, so search stays visible beside it. Playback resumes where you
  left off.
- **Transcripts**: paste a transcript from YouTube's "Show transcript" panel. Timestamps become
  clickable and jump the player.
- **Notes** in Markdown, rendered as you go, with headings, task lists, callouts, tables,
  `[[wikilinks]]`, `#tags` and `==highlights==`.
- **Interests**: your own topics, each with keywords, channels and a priority. Add and edit them
  in Settings, or add a channel to an interest from any video's menu.
- **History**: everything you've watched, grouped by day. Play again, remove single entries, or
  clear it all.
- **Weekly review**: watch time broken down by shelf and by interest, a daily chart, and a
  reflection box for each week.

## Requirements

- macOS 26 or later
- Xcode 27 or a Swift 6.2 toolchain
- A YouTube Data API v3 key (free, see below)

## Getting a YouTube API key

1. Create a project in the [Google Cloud Console](https://console.cloud.google.com/).
2. Enable **YouTube Data API v3** for it.
3. Create an API key under *Credentials*.
4. Paste it into the app under **Shelves → Settings → Search**.

The free quota is 10,000 units a day. A search costs 100 units, so you get roughly 100 fresh
searches a day. Repeat searches are served from a cache.

The key is stored in the app's preferences on your Mac. It is never written to this repository.

## Build and run

```bash
swift test                 # run the test suite
swift run YTClient         # run from the terminal
```

To make a double-clickable app:

```bash
scripts/package.sh         # builds build/Shelves.app
scripts/package.sh --zip   # also zips it to build/Shelves.zip
```

The app is signed ad hoc, so it runs on your own Mac. Distributing it to other people needs a
Developer ID signature and notarisation.

To regenerate the app icon:

```bash
swift scripts/make_icon.swift
```

## Where your data lives

Shelves, notes, transcripts, watch history and playback positions are stored as JSON files in
`~/Library/Application Support/YTClient/`. The folder keeps its original name so existing data is not lost. Nothing is sent anywhere except the YouTube Data API
requests your searches make.

The player uses YouTube's embedded player with a non-persistent web data store, so no cookies or
sign-in state are kept between sessions.

## Project layout

```text
Sources/YTClient/Core/   Models, storage, search, interests, review, Markdown parsing. No UI.
Sources/YTClient/UI/     SwiftUI views and app state.
Tests/YTClientTests/     Unit tests for the core.
scripts/                 Packaging and icon generation.
Packaging/Info.plist     App bundle metadata.
Resources/AppIcon.icns   App icon.
DESIGN.md                Design decisions and tokens.
```

## Licence

MIT. See [LICENSE](LICENSE).

The licence covers this code only. YouTube's content and its API terms still apply to anyone who runs the app.
