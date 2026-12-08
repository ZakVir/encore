# Lists and tables

URL: https://developer.apple.com/design/human-interface-guidelines/lists-and-tables

## Rules & Key Guidance

- **Prefer displaying text in a list or table.** Row-based formats make text easy to scan and read; if items vary widely in size or you need to display many images, use a collection instead.
- **Let people edit a table when it makes sense.** People appreciate being able to reorder a list even if they cannot add or remove items; on iOS and iPadOS, people enter an edit mode before selecting table items.
- **Provide appropriate selection feedback.** Navigation lists persistently highlight the selected row to show the current path, whereas option lists briefly highlight and show a checkmark or similar indicator.
- **Keep item text succinct.** Minimize truncation and wrapping; for large amounts of text, show titles in rows and reveal full content in a detail view.
- **Preserve readability in narrow tables.** Consider middle truncation (ellipsis in the middle) so both the beginning and end of an item remain recognizable.
- **Use descriptive column headings.** Use nouns or short noun phrases in title-style capitalization without ending punctuation; for single-column tables without headings, provide a label or header for context.
- **Match list and row style to data and platform.** Use grouped style on iOS/iPadOS for separated groups with headers/footers, and macOS bordered style with alternating row backgrounds for large tables.
- **iOS/iPadOS: Distinguish info buttons from disclosure indicators.** Use an info (detail disclosure) button only to reveal more information about a row, and a disclosure indicator (chevron) to drill into hierarchical subviews.
- **iOS/iPadOS: Avoid pairing an alphabet index with trailing row controls.** Placing an index alongside disclosure indicators or trailing controls makes it hard to tap one without accidentally activating the other.
- **macOS: Support column sorting and resizing.** Let people click column headings to sort (and click again to reverse sort), and allow resizing columns to reveal clipped data.
- **macOS: Use alternating row colors and outline views appropriately.** Use alternating row colors in wide multicolumn tables to help track values across columns, and use an outline view (with disclosure triangles) instead of a table view for hierarchical data.

## SwiftUI APIs

- `List`
- `ListStyle`
- `Tables` (`Table`)
