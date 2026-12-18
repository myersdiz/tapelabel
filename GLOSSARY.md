# TapeLabel

Native macOS and iPhone apps that design labels and print them on a DYMO LetraTag 200B over Bluetooth, plus the rules for who may change it.

## Hardware

**Supported printer**:
The DYMO LetraTag 200B (LT-200B), on any firmware. The only printer TapeLabel promises to work with.
_Avoid_: LetraTag (ambiguous across models), device

## Labels

**Label**:
One design to print on tape: a row of **Elements** in order, plus settings for the whole label, such as its length, margins and frame.
_Avoid_: design, tag, document

**Element**:
One piece of a **Label**: text, a date, a symbol, a QR code, a barcode, an image or a space.
_Avoid_: segment, item, block, component

**Symbol**:
A small picture chosen from the app's grid and placed on a **Label** as an **Element**, such as a star, an arrow or a ghost.
_Avoid_: icon, glyph, clip art, emoji (emoji are typed as text)

**Template**:
A ready-made **Label** that ships with the app. Opening one starts a new **Label** based on it and leaves the **Template** unchanged.
_Avoid_: preset, sample

**My Labels**:
The **Labels** the user has made, which the app keeps without being asked.
_Avoid_: library, saved labels, bookmarks

**Recently Printed**:
The **Labels** printed most recently, newest first.
_Avoid_: history

## Contributions

**Maintainer**:
The repository owner, the only person who approves and merges pull requests and decides which **Features** are accepted.
_Avoid_: owner, admin, reviewer

**Agent**:
An AI coding assistant working in this repository on the **Maintainer**'s behalf. It may propose and open pull requests but never approves or merges them.
_Avoid_: bot, AI, Claude (one specific agent)

**Fix**:
A change that makes TapeLabel work as documented on the **Supported printer**, including support for newer firmware and corrected calibration defaults.
_Avoid_: patch, improvement

**Feature**:
A change that adds a capability, option, element type or printer model, including support for any printer other than the **Supported printer**. Only the **Maintainer** decides which features are accepted.
_Avoid_: enhancement (except as the GitHub label name), improvement

**Outside contributor**:
Anyone without push access who opens issues or pull requests. May propose **Fixes**; may suggest a **Feature** only as a **Feature idea**.
_Avoid_: user, community member

**Printer report**:
An issue in which an **Outside contributor** reports how the test pattern printed on their **Supported printer**, with its firmware and the settings that worked. Evidence for **Fixes** to calibration defaults.
_Avoid_: calibration issue

**Feature idea**:
An issue suggesting a **Feature**, accepted at the **Maintainer**'s discretion with no promise of being built.
_Avoid_: feature request (implies an obligation)
