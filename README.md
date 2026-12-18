# TapeLabel

A native macOS app for the **DYMO LetraTag 200B** Bluetooth label maker, built with SwiftUI and CoreBluetooth. Design and print labels from your Mac instead of the phone app.

> Unofficial. Not affiliated with or endorsed by DYMO. DYMO and LetraTag are trademarks of their owners.

![TapeLabel editing a Happy Birthday label with heart symbols and a pill frame](docs/images/editor.png)

## Features

**Label elements**, placed left to right:

| Element | Options |
|---|---|
| Text | Multiple lines, any installed font, auto-fit or a fixed size in points, bold / italic / underline / strikethrough, outline, shadow, vertical (letters turned to read top to bottom), line alignment, letter spacing, emoji (printed as dotted shading) |
| Symbol | 124 quick picks in categories (including eight Halloween ones of TapeLabel's own), with search, or any [SF Symbols](https://developer.apple.com/sf-symbols/) name |
| Date / time | Preset or custom formats, day offset for "use by" dates |
| QR code | Free text, or a Wi-Fi network helper |
| Barcode | Code 128, adjustable bar width |
| Image | Any image file or the clipboard, dithered or black-and-white |
| Space | Fixed gap |

Any element can be printed white-on-black.

**Whole-label options:** fit-to-content or fixed length, content alignment, margins, element spacing, frames (box, rounded, double, dashed, brackets, pill, pointed, edged, and train, monorail, sweet hearts, flowers or alligator pictures at each end), white-on-black, mirror.

**Also:**
- a live, true-to-scale preview on your tape color, with warnings for overflow and QR codes that are too dense; click an element in the preview to select it, and drag elements in the strip below to reorder them
- multiple copies
- labels kept automatically in My Labels, Recently Printed, templates and search
- reconnects to the last printer automatically
- a connection log

<p>
  <img src="docs/images/qr-code.png" width="32%" alt="A Wi-Fi QR code label">
  <img src="docs/images/white-on-black.png" width="32%" alt="A white-on-black warning label">
  <img src="docs/images/yellow-tape.png" width="32%" alt="A bracketed label previewed on yellow tape">
</p>

## Requirements

- macOS 14 or later
- Xcode 15.3+ (Swift 5.10+) to build
- A DYMO LetraTag 200B (LT-200B)

## Install

Once the first release is out, download the latest `TapeLabel-<version>.zip` from [Releases](https://github.com/myersdiz/tapelabel/releases), unzip it and move TapeLabel to Applications. Releases are signed with a Developer ID and notarized by Apple, so macOS opens them after the usual "downloaded from the internet" prompt.

## Build and run

```sh
git clone https://github.com/myersdiz/tapelabel.git
cd tapelabel
scripts/build-app.sh            # builds build/TapeLabel.app (ad-hoc signed)
scripts/build-app.sh --install  # also copies it to /Applications
scripts/build-app.sh --universal  # for Apple Silicon and Intel
swift test                      # protocol and renderer unit tests
```

The logo's sources are the SVG files in `Resources/Logo`. After changing them, run `swift scripts/make-icon.swift` to regenerate `Resources/AppIcon.icns` and the iPhone app's icon.

On first launch, macOS asks for Bluetooth permission. Turn the printer on with the lid closed; it appears as "Letratag …" in the printer menu at the left of the toolbar.

## iPhone app

The iPhone app has the same Elements, label options, Templates and printing as the Mac app, laid out for a phone: the library is the first screen, and the editor opens on top of it. It needs iOS 17 or later.

To put it on your iPhone:

1. Open `iOS/TapeLabel.xcodeproj` in Xcode.
2. Select the **TapeLabelPhone** target and choose your team under **Signing & Capabilities**. If Xcode says the bundle identifier is taken, change it to one of your own.
3. Connect the iPhone, choose it as the destination and press **Run**.

With a free Apple Account the app stops opening after 7 days until you run it from Xcode again. The Simulator has no Bluetooth, so printing needs a real iPhone.

My Labels and Recently Printed are kept on each device and don't sync with the Mac. If one app is connected to the printer, disconnect it before connecting from the other. On iPhone, hold an element in the strip to move it, and choose from the fonts iOS includes; a label whose font is missing prints in the system font.

To run the kit's tests on iOS:

```sh
xcodebuild test -scheme LetraTagKitTests -destination 'platform=iOS Simulator,name=iPhone 17'
```

## Releasing

`scripts/release.sh` builds a universal app, signs it with a Developer ID, has Apple notarize it, staples the result and zips it as `build/TapeLabel-<version>.zip`. With `--publish` it also creates the GitHub Release `v<version>` with the zip attached. It publishes only from a clean `main` that matches GitHub.

Once per Mac, the Maintainer:

1. Joins the [Apple Developer Program](https://developer.apple.com/programs/).
2. Creates a **Developer ID Application** certificate in Xcode (Settings › Accounts › Manage Certificates) and checks it's listed by `security find-identity -v -p codesigning`.
3. Saves notary credentials in the keychain, using an [app-specific password](https://support.apple.com/102654):
   ```sh
   xcrun notarytool store-credentials tapelabel-notary --apple-id <you@example.com> --team-id <TEAMID>
   ```

Then, for each release:

```sh
# Raise CFBundleShortVersionString (and CFBundleVersion) in Resources/Info.plist first.
export TAPELABEL_SIGN_IDENTITY="Developer ID Application: <Name> (<TEAMID>)"
scripts/release.sh            # builds, signs, notarizes and zips
scripts/release.sh --publish  # the same, then creates the GitHub Release
```

No certificate, password or key is stored in the repository: the certificate and credentials stay in the keychain.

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
    Platform.swift        the drawing that differs between macOS and iOS
  TapeLabel/              the Mac app
    *View.swift           windows, sidebar and Settings
    Shared/               compiled into both apps
      PrinterManager.swift  CoreBluetooth scanning, connection, chunked writes, status
      Store.swift           settings, label library, editor state
      *View*.swift          preview, element strip, inspector, printer list
iOS/
  TapeLabel.xcodeproj     the iPhone app's project
  App/                    the iPhone app's screens
```

A print job is a 9-byte header (`FF F0 12 34`, a little-endian body length and a checksum), then numbered chunks of the body. The body consists of `ESC s` (start), `ESC D` (one 4-byte column per dot of tape length), `ESC E` (feed), `ESC A` (status) and `ESC Q` (end). The printer answers with `1B 52 <code>` notifications.

## Contributing

Bug reports, printer reports and fixes are welcome; features are at the maintainer's discretion. See [CONTRIBUTING.md](CONTRIBUTING.md).

## Agent skills

The agent docs in [docs/agents/](docs/agents/) are set up for Matt Pocock's [engineering skills](https://github.com/mattpocock/skills) (MIT). They aren't kept in this repo. To use them with Claude Code, install the plugin once and it works in every project:

```
/plugin install mattpocock-skills@claude-plugins-official
```

## Credits

The protocol comes from community reverse-engineering:
- [ysfchn/dymo-bluetooth](https://github.com/ysfchn/dymo-bluetooth)
- [alexhorn/lt200b](https://github.com/alexhorn/lt200b)
- [thermal-label LetraTag protocol notes](https://thermal-label.github.io/letratag/protocol/letratag-bt)

This app is an independent Swift implementation and contains no code from those projects.

The wordmark uses [Space Grotesk](https://github.com/floriankarsten/space-grotesk), included under the SIL Open Font License (`Resources/Fonts/OFL.txt`).

## License

[MIT](LICENSE)
