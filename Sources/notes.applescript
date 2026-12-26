-- What StudyNotes asks of the Notes app. Run by osascript with six arguments (see SNNotesApp.m).
-- The HTML of a new note comes in a file, never on the command line, where other users of the Mac could
-- see it. Answers are fields separated by character 31, lists in a field by character 30. ASCII only.

on run argv
  set theAction to item 1 of argv
  set noteID to item 2 of argv
  set accountName to item 3 of argv
  set folderName to item 4 of argv
  set theCode to item 5 of argv
  set filePath to item 6 of argv
  set d to character id 31
  with timeout of 120 seconds
    if theAction is "accounts" then
      tell application "Notes" to set theNames to name of every account
      return my joined(theNames, d)
    else if theAction is "list" then
      return my listFolder(folderName)
    else if theAction is "find" then
      set n to my findNote(noteID, folderName, theCode)
      if n is missing value then return "none"
      return my describeNote(n)
    else if theAction is "make" then
      set theHTML to read (POSIX file filePath)
      set f to my notesFolder(accountName, folderName)
      tell application "Notes" to set n to make new note at f with properties {body:theHTML}
      return my describeNote(n)
    else if theAction is "delete" then
      tell application "Notes" to delete note id noteID
      return "deleted"
    else if theAction is "show" then
      try
        run script "tell application \"Notes\" to show note id \"" & noteID & "\" separately true"
      on error
        tell application "Notes" to show note id noteID
      end try
      tell application "Notes" to activate
      return "shown"
    end if
  end timeout
end run

on joined(theItems, theDelimiter)
  set oldDelimiters to AppleScript's text item delimiters
  set AppleScript's text item delimiters to theDelimiter
  set theText to theItems as text
  set AppleScript's text item delimiters to oldDelimiters
  return theText
end joined

on listFolder(folderName)
  set theIDs to {}
  set theNames to {}
  tell application "Notes"
    set accountNames to name of every account
    repeat with nextName in accountNames
      set accountName to nextName as text
      if exists folder folderName of account accountName then
        set f to folder folderName of account accountName
        set theIDs to theIDs & (id of every note of f)
        set theNames to theNames & (name of every note of f)
      end if
    end repeat
  end tell
  set d to character id 30
  return "list" & (character id 31) & my joined(theIDs, d) & (character id 31) & my joined(theNames, d)
end listFolder

on notesFolder(accountName, folderName)
  tell application "Notes"
    if accountName is "" then
      set theAccount to default account
    else
      if accountName is not in (name of every account) then error "no such account" number 9001
      set theAccount to account accountName
    end if
    if not (exists folder folderName of theAccount) then
      make new folder at theAccount with properties {name:folderName}
    end if
    return folder folderName of theAccount
  end tell
end notesFolder

on findNote(noteID, folderName, theCode)
  if noteID is not "" then
    try
      tell application "Notes"
        set n to note id noteID
        set knownID to id of n
      end tell
      return n
    on error m number e
      if e is not in {-1728, -1719} then error m number e
    end try
  end if
  tell application "Notes"
    set accountNames to name of every account
    repeat with nextName in accountNames
      set accountName to nextName as text
      if exists folder folderName of account accountName then
        set hits to (every note of folder folderName of account accountName whose name contains theCode)
        if (count of hits) > 0 then return item 1 of hits
      end if
    end repeat
  end tell
  return missing value
end findNote

on describeNote(n)
  set d to character id 31
  tell application "Notes"
    set theID to id of n
    set theName to name of n
    set theFolder to ""
    try
      set theFolder to name of container of n
    end try
    set theText to ""
    if not (password protected of n) then set theText to plaintext of n
    return "note" & d & theID & d & theFolder & d & theName & d & theText
  end tell
end describeNote
