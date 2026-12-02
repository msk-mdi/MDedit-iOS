<h1 align="center">MdEdit for iPhone and iPad</h1>

<p align="center">
  A native markdown editor with real-time in-place WYSIWYG.<br>
  Written in Swift and UIKit, no web view for editing, no third-party Swift dependencies.
</p>

Type `# ` and the line *becomes* a heading where you typed it. `**bold**` renders
bold with the asterisks hidden, until you put the caret on that line and the raw
markdown comes back. There is no split pane and no preview mode to switch to.

The editor is the one from [MdEdit for the Mac](https://github.com/msk-mdi/MDedit):
the same parser, text storage, layout manager, themes and Format commands, in a
UIKit app of its own.

## Features

- Headings, emphasis, lists and tasks, quotes, code cards with syntax
  highlighting, tables, images, footnotes, KaTeX math and Mermaid diagrams, all
  rendered in place.
- Files' document browser as the home screen: documents open from iCloud Drive
  or any other provider and are edited where they are.
- Lists continue on Return, brackets and emphasis pairs close as you type.
- Typing `/` opens a menu of blocks, styles and text and highlight colours,
  narrowed by what follows it; the ⊕ button over the keyboard opens it too.
- On iPhone, a formatting bar over the keyboard. On iPad, formatting in the
  keyboard's shortcuts bar, and the Format menu with its keyboard shortcuts
  from a hardware keyboard.
- An outline, find and replace, themes and text size, light and dark.
- A preview that shares the document as HTML or PDF and prints it.

## Requirements to build

Xcode 26 or later. [XcodeGen](https://github.com/yonaskolb/XcodeGen) only to
change the project.

## Building

```sh
Scripts/fetch-vendor.sh  # optional: KaTeX and Mermaid, so math and diagrams work offline
Scripts/build.sh         # builds for the simulator, unsigned
open MdEdit.xcodeproj    # to run it on a device, signed with your team
swift test               # the parser's tests
Scripts/lint.sh          # swift-format with .swift-format
```

`MdEdit.xcodeproj` is generated from `project.yml`. After changing the YAML,
run `xcodegen` and commit both; `Scripts/build.sh` regenerates it when XcodeGen
is installed. CI runs the tests, the lint and a release build.

## Project layout

```
App/                  The app: document browser, editor, menus, preview.
App/Engine/           The editor's engine: text storage, layout manager,
                      typesetting, themes, Format and slash commands, export.
App/TextStorageBase/  The text storage's hottest primitives, in Objective-C.
App/Platform.swift    UIKit types under the AppKit names the engine uses.
Sources/MarkdownKit/  Parsing, syntax highlighting, HTML rendering (a Swift package).
Tests/MarkdownKitTests/  The parser's tests, the CommonMark spec among them.
Resources/vendor/     KaTeX and Mermaid, once fetched (not committed).
```

`App/Engine` and `Sources/MarkdownKit` started as copies of the Mac app's.
The engine keeps AppKit's names (`NSFont`, `NSColor`…), which `Platform.swift`
maps to UIKit's, so a fix made in one app carries across to the other by hand
with little rewriting.

## Not implemented

Tables too wide for the screen show as aligned source rather than wrapping in
their cells: UIKit's TextKit 1 has no typesetter to subclass. There are no
tabs, folder sidebar, Quick Open, several carets, version history, or export
to Word, RTF and Pandoc. Images can be linked but not picked, as an app can
reach only the document itself in its folder.

## License

Apache License 2.0. See [LICENSE](LICENSE).
