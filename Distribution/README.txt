StudyNotes @VERSION@ - a note for each study, in the Notes app of your Mac
============================================================================

INSTALL
  Quit the viewer, double-click "Install StudyNotes.command", open the viewer.
  If macOS blocks it: System Settings > Privacy & Security > Open Anyway.

  Permissions, once each:
  1. Automation     macOS asks whether the viewer may control Notes: click Allow.
  2. Accessibility  lets the plugin choose Window > Keep on Top in Notes. Turn the viewer on in
                    System Settings > Privacy & Security > Accessibility. Without it the note
                    still opens, but does not stay on top by itself.
                    After an update of the viewer macOS may want this turned off and on again.

USE
  Click the Notes icon:
  - in the toolbar of the Database window (added by itself the first time), for the selected study:
    opens its note, or makes one;
  - in the "Notes" column of the study list (IsiX), where it shows only for studies with a note.
    Right-click the list's header to hide the column;
  - in the 2D viewer: right-click the toolbar > Customize Toolbar... > drag "Study Notes" in.

  The note opens in Notes, in a window of its own that stays on top. Notes saves it by itself, in the
  folder "IsiX".

  Plugins > Others > StudyNotes:
  - Add Note to Report      copies the note and opens the study's report; paste with Command-V
  - Study Notes Settings... account, patient name in titles, keep on top, one note at a time,
                            icon style, deleting notes with their studies

  Deleting a study in the viewer also deletes its note: it goes to Recently Deleted in Notes, where
  it stays for up to 30 days (accounts other than iCloud and On My Mac may delete at once). More than
  10 notes: you are asked first. Notes are kept when the viewer cleans up its database by itself, when
  studies are merged, and when another local database still has the study.

  A title ends with a code in brackets, made from the study's identifier. Keep it: it lets the plugin
  find the note again, also on another Mac.

  The viewer's own "Note" column is another thing (a text in its database), and is not used.

PRIVACY
  Notes in an iCloud account are uploaded to iCloud, with everything you write in them. To keep notes
  on this Mac only, turn on the "On My Mac" account in the settings of Notes, and choose it in Study
  Notes Settings. Titles leave out patient name and ID unless you turn them on.
