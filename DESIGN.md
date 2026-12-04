# YT Client: design notes

**Job of the app:** find what you came for, watch it, and see whether your time went where you meant it to. There are no modes.

**Principles applied** (from Apple's Human Interface Guidelines, via the apple-design skill)
- *Purpose and agency:* no home feed. The Desk offers a search prompt, interest starters, one resume card, shelves, and a weekly summary. Nothing scrolls endlessly.
- *Accessibility floor:* every accent passes WCAG AA (4.5:1) on its surface. Enforced by `PaletteTests`. Folder spines use black or white text, chosen by `Palette.readableText`.
- *Platform conventions:* `NavigationSplitView` sidebar, unified toolbar, system materials and semantic colours.
- *Liquid Glass:* only on floating controls (search capsule, filter chips, buttons). Never behind body text or thumbnails.

**Tokens**
| Role | Light | Dark | Contrast on surface |
| --- | --- | --- | --- |
| Accent | `#3B4CCA` | `#9AA8FF` | 6.8:1 / 7.5:1 |
| Shelf colours | indigo, amber, rose, teal, orange, green | | readable ink chosen per colour, ≥4.5:1 |

**Type:** titles in New York (serif, semibold). Controls and body in SF.

**Signature:** the shelf. Folders are book spines with a hinge band, sitting on the Desk.

**Motion:** none beyond standard system transitions.

**Data and privacy:** everything is stored as JSON under Application Support. Interests hold topic names and keywords only. No chat text is stored. The embedded player uses a non-persistent web data store.

**Testing:** `swift test` runs the core logic: duration parsing, filters, interest matching, library and viewing persistence, brainrot budget, weekly review, search caching and ranking, and palette contrast. Set `YTCLIENT_DATA_DIR` to run against a scratch folder.
