# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repo is

LyricNotes is a lyrics and setlist app for vocalists, a sister app of StageNotes (`../StageNotes`) and ScaleNotes (`../ScaleNotes`). It looks exactly like StageNotes, with these differences:
- The accent is Butterscotch Blonde `#E3B35B`.
- The icon reads LYRIC over NOTES.
- No guitar items: no capo, tuning, tab, Git.r Grid or photos.

The apps are sold separately by Garrison IT Solutions, LLC under the brand Git.r Labs.

Shared code lives in the local Swift package `../GitrKit` (separate repo): `Theme`, components, `Music`, `ChartScrollView` (auto-scroll, pedal keys), `MIDIPedals`, and `Lyrics.swift` (the format and importers). Change shared code there and build all three apps after a change.

`Song`, `Setlist`, `Prefs`/`Router`, `SetView`, `SongsView`, `SongView` and `LibraryImport` are adapted copies of StageNotes' files. A fix in one usually belongs in the other. The SwiftData models stay in each app on purpose, so no app's saved library depends on the package.

## Screens

- **Home** (`SongsView.swift`): Songs and Setlists tabs, Add song, Free classics, Settings.
- **Song** (`SongView.swift`, `LyricView.swift`): the lyrics, prev/next, −/+ text size (five sizes, 3 is normal), text weight (Thin, Bold, Bolder; the button names the weight a tap gives; Bolder thickens the Bold font), auto-scroll, lock.
- **Editor** (`LyricEditor.swift`, `EditorModel.swift`): sections of words. "Type" is a text box; "Mark up" makes words tappable, to highlight, assign to a singer or put a chord over a letter. On a new song, "Download template" shares the text files in `Templates/` (a test checks they import).
- **Free classics** (`ClassicsView.swift`, `classics.json`): copied to Songs under the classic's id, so adding one twice returns the same copy.
- **Settings** (`SettingsView.swift`): includes export and import (`LibraryImport.swift`), matched by id.

## Lyrics text format

```
Title: Amazing Grace
Artist: John Newton
Key: G
[Verse 1]
A[G]mazing grace, how [C]sweet the [G]sound
==That saved== a wretch like me
{1:I once was lost} {2:but now am found} {1+2:together}
> soft here
```

- A bracketed line is a section name unless it's a chord.
- Marks belong to whole words. Invalid markup stays as plain text; nothing is dropped.
- `LyricImport.convert` reads plain text, ChordPro, LRC, and chords typed above the words.

## Free classics rules

The app is sold, so every song in `classics.json` must have words first published in the US before 1930, by a lyricist who died before 1955, checked against the page in `source`. Never add lyrics from memory or from a general lyrics site.

## Project rules

Same as StageNotes:
- iOS 17+, iPhone and iPad. SwiftUI + SwiftData.
- `Theme.font(...)` only. Dark stage theme by default.
- Dialogs open with `.fullScreenCover` + `.dialogCover()`, never `.sheet`: on iPad (iOS 17) sheets can freeze the app.
- Colors come from `Assets.xcassets`: `AccentColor` and `LabelColor` (darker in light mode, for contrast).
- The icon is drawn by `tools/icon.swift` (see the comment at its top).

## iCloud sync (`LibrarySync.swift`)

The same as ChordNotes' (see its `CLAUDE.md` for the rules), without photos. SwiftData mirrors the library to the user's private CloudKit database, `iCloud.com.gitrlabs.LyricNotes`. Every `@Model` property needs a default; fields can only be added once the schema is in Production. Deploy the schema to Production in the CloudKit Console before the first TestFlight upload. Tests must pass `cloudKitDatabase: .none`.

## Commands

Open `../GitrLabs.xcworkspace`, not this project alone: Xcode allows GitrKit in only one open window.

```bash
xcodebuild -workspace ../GitrLabs.xcworkspace -scheme LyricNotes -destination 'platform=iOS Simulator,name=iPhone 17' test -only-testing:LyricNotesTests
```

- Prefix with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` if `xcode-select` points at the Command Line Tools.
- Bundle ID `com.gitrlabs.LyricNotes`, team 4RMQ2DNPUK.
- Synchronized groups: new files in `LyricNotes/` are picked up without editing `project.pbxproj`. `Info.plist` holds only the keys Xcode can't generate: the app's folder in Files.
- `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`.
