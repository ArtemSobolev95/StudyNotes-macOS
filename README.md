# StudyNotes

A plugin for IsiX DICOM Viewer (GitHub build) and Horos: one note per study in the **Notes** app of the
Mac, opened from the toolbar or from the study list in a Notes window that stays on top.

## Install

Download the zip for your viewer from [downloads](downloads), unzip it, quit the viewer and double-click
**Install StudyNotes.command**. See [Distribution/README.txt](Distribution/README.txt) for the two
permissions macOS asks for, and for use.

The zips are built by GitHub Actions on every change of the sources.

## Build

Double-click **Build IsiX version.command** (builds, installs, and makes the zip to share in `dist/`), or:

```
./build.sh install                  # IsiX, macOS 15+
TARGET=horos ./build.sh install     # Horos, macOS 11+
```

Needs the Xcode command line tools. The build also checks `Sources/notes.applescript` against the
dictionary of the installed Notes app.

## How it works

| File | |
| --- | --- |
| `SNFilter` | menu commands and toolbar item (with the icon of the Notes app on this Mac) |
| `SNController` | opening a note, which studies have one, settings, messages |
| `SNColumn` | the "Notes" column of the study list (IsiX only) |
| `SNDeletion` | tells when the person deletes studies, not a cleanup, merge or rebuild |
| `SNNotesApp`, `notes.applescript` | finding, making and showing notes |
| `SNNotesWindow` | Window > Keep on Top in Notes, through Accessibility |
| `SNStudy` | the study in front, and the viewer's Report command |
| `SNText` | titles and codes; tested by `Tests/test_text.m` |

## Licence

BSD 3-Clause (see [LICENSE](LICENSE)). Plugin SDK headers in `third_party/`: GNU LGPL v3.
