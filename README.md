# TapeLabel

A native macOS app for the **DYMO LetraTag 200B** Bluetooth label maker, built with SwiftUI and CoreBluetooth. Design and print labels from your Mac instead of the phone app.

> Unofficial. Not affiliated with or endorsed by DYMO. DYMO and LetraTag are trademarks of their owners.

## Features

**Label elements**, placed left to right:

| Element | Options |
|---|---|
| Text | Multiple lines, any installed font, auto-fit or a fixed size in points, bold / italic / underline / strikethrough, line alignment, letter spacing, emoji |
| Symbol | 70 quick picks, or any [SF Symbols](https://developer.apple.com/sf-symbols/) name |
| Date / time | Preset or custom formats, day offset for "use by" dates |
| QR code | Free text, or a Wi-Fi network helper |
| Barcode | Code 128, adjustable bar width |
| Image | Any image file or the clipboard, dithered or black-and-white |
| Space | Fixed gap |

Any element can be printed white-on-black.

**Whole-label options:** fit-to-content or fixed length, content alignment, margins, element spacing, frames (box, rounded, double, dashed, brackets, pill), white-on-black, mirror.

**Also:**
- a live, true-to-scale preview on your tape color, with warnings for overflow and QR codes that are too dense; click an element in the preview to select it, and drag elements in the strip below to reorder them
- multiple copies
- labels kept automatically in My Labels, Recently Printed, templates and search
- reconnects to the last printer automatically
- a connection log

## Requirements

- macOS 14 or later
- Xcode 15.3+ (Swift 5.10+) to build
- A DYMO LetraTag 200B (LT-200B)

## Build and run

```sh
git clone https://github.com/myersdiz/tapelabel.git
cd tapelabel
scripts/build-app.sh            # builds build/TapeLabel.app (ad-hoc signed)
scripts/build-app.sh --install  # also copies it to /Applications
swift test                      # protocol and renderer unit tests
```

The logo's sources are the SVG files in `Resources/Logo`. After changing them, run `swift scripts/make-icon.swift` to regenerate `Resources/AppIcon.icns`.

On first launch, macOS asks for Bluetooth permission. Turn the printer on with the lid closed; it appears as "Letratag …" in the printer menu at the left of the toolbar.

## Keyboard shortcuts

| Shortcut | Action |
|---|---|
| ⌘N | New label |
| ⇧⌘S | Duplicate label |
| ⌘P | Print |
| ⌘Z / ⇧⌘Z | Undo / redo |
| ⌘D | Duplicate element |
| ⌘⌫ | Delete element |
| ⌘[ / ⌘] | Move element left / right |

## Calibration

DYMO doesn't document the printer's Bluetooth protocol. The sources this app is based on disagree on a few details, so those details are settings on the **Printer Calibration** tab of **TapeLabel › Settings…**. Click **Print Test Pattern** (on either tab): the arrow should point to the top edge of the tape, the text should read left to right, and the whole box should be visible.

| What you see | Setting to change |
|---|---|
| Upside down | Flip vertically |
| Top or bottom row cut off | Row offset / printable rows |
| Text squashed or stretched | Dot aspect (stretch) |
| Printed length doesn't match the preview | Feed dots per mm |
| Each label prints twice | Chunk size → "Fit one Bluetooth packet" (the default) |
| Writes fail or time out | Write mode |
| Long labels fail partway | Skip chunk index 27 |

## Troubleshooting

- **Printer not found:** close the lid, make sure all four batteries are charged, and click **Scan** in the printer popover.
- **"Printed" but nothing came out:** the printer can report success with the lid open or no cassette loaded.
- **Logs:** the connection log is in the printer popover and is saved to `~/Library/Logs/TapeLabel.log`. Turn on **Verbose log** under Settings › Printer Calibration to record every packet.
- **My Labels** and **Recently Printed** are stored in `~/Library/Application Support/TapeLabel/library.json`.

## How it works

```
Sources/
  LetraTagKit/            no Bluetooth; unit-tested
    Protocol.swift        packet framing, bitmap encoding, status codes
    LabelModel.swift      label document model and templates
    LabelRenderer.swift   renders a label to a 1-bit, 30-row bitmap
  TapeLabel/              the app
    PrinterManager.swift  CoreBluetooth scanning, connection, chunked writes, status
    Store.swift           settings, label library, editor state
    *View.swift           SwiftUI interface
```

A print job is a 9-byte header (`FF F0 12 34`, a little-endian body length and a checksum), then numbered chunks of the body. The body consists of `ESC s` (start), `ESC D` (one 4-byte column per dot of tape length), `ESC E` (feed), `ESC A` (status) and `ESC Q` (end). The printer answers with `1B 52 <code>` notifications.

## Contributing

Bug reports, printer reports and fixes are welcome; features are at the maintainer's discretion. See [CONTRIBUTING.md](CONTRIBUTING.md).

## Agent skills

`.claude/skills/` holds Matt Pocock's [engineering skills](https://github.com/mattpocock/skills) (MIT) for Claude Code, such as `/wayfinder`, `/tdd`, `/to-spec`, `/implement` and `/code-review`. See [.claude/skills/README.md](.claude/skills/README.md).

## Credits

The protocol comes from community reverse-engineering:
- [ysfchn/dymo-bluetooth](https://github.com/ysfchn/dymo-bluetooth)
- [alexhorn/lt200b](https://github.com/alexhorn/lt200b)
- [thermal-label LetraTag protocol notes](https://thermal-label.github.io/letratag/protocol/letratag-bt)

This app is an independent Swift implementation and contains no code from those projects.

The wordmark uses [Space Grotesk](https://github.com/floriankarsten/space-grotesk), included under the SIL Open Font License (`Resources/Fonts/OFL.txt`).

## License

[MIT](LICENSE)
