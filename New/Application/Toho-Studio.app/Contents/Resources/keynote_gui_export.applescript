-- ============================================================================
-- Toho-Studio v3.0.0 — Keynote GUI Slide PNG & Presenter Notes Exporter
-- Invoked by Slides&ScenarioMaker and MovieMaker when Keynote.app is available
-- Usage: osascript keynote_gui_export.applescript "/path/to/deck.key" "/path/to/outdir"
-- ============================================================================

on run argv
    if (count of argv) < 2 then
        error "Usage: osascript keynote_gui_export.applescript <keynote_path> <output_dir>"
    end if

    set keyPosixPath to item 1 of argv
    set outPosixDir to item 2 of argv
    set keyFile to POSIX file keyPosixPath
    set outFolder to POSIX file outPosixDir

    do shell script "mkdir -p " & quoted form of outPosixDir

    tell application "Keynote"
        activate
        set theDoc to open keyFile
        delay 1.0

        -- Export slides as PNG images
        export theDoc to outFolder as slide images with properties {image format:PNG, all stages:false}

        -- Collect slide titles & presenter notes
        set notesReport to ""
        set slideIdx to 1
        repeat with s in slides of theDoc
            set pNote to ""
            try
                set pNote to presenter notes of s
            end try
            set notesReport to notesReport & "=== SLIDE " & slideIdx & " ===" & linefeed & pNote & linefeed
            set slideIdx to slideIdx + 1
        end repeat

        close theDoc saving no
    end tell

    set notesPath to outPosixDir & "/presenter_notes.txt"
    set fileRef to open for access (POSIX file notesPath) with write permission
    set eof of fileRef to 0
    write notesReport to fileRef as «class utf8»
    close access fileRef

    return "OK:" & outPosixDir
end run
