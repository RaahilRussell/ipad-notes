import Foundation

/// The note that explains the folder to other apps, and to whoever writes them.
public enum FormatText {
    public static let path = "Format.md"
    public static func write(to disk: any Disk) throws {
        let d = Data(text.utf8)
        if try disk.readIfPresent(path) != d { try disk.swapIn(d, at: path) }
    }
    static let text = """
    # What is in this folder

    These are the notes from the Notes app on iPad. The app keeps them here and works on them directly.
    The app writes this file again if it is changed.

    ## To read the notes

    `PDFs/` has a PDF of each note, in the same folders as in the app. They are made from the notes a little while after each change.
    Changing a PDF does not change the note. A PDF that you have written on is left alone, and the app makes a new one beside it.

    ## The files

    | File | What it is |
    | --- | --- |
    | `notes-folder.json` | Marks this as a notes folder. Leave it here, or the app will not write to the folder. |
    | `library.json` | Folders, stars, the trash, and a list of the notes. `library.previous.json` is the one before. |
    | `Documents/<note>/manifest.json` | One note: its title, its pages in order, and which files make up each page. `manifest.previous.json` is the one before. |
    | `Documents/<note>/pages/<page>/<number>.json` | A page: size, paper, text boxes, shapes, pictures, math, graphs. |
    | `Documents/<note>/pages/<page>/<number>.ink` | The handwriting on a page. |
    | `Documents/<note>/files/<file>.<type>` | Pictures, imported PDFs and recordings (`.aac`). These are ordinary files, with nothing in front. |
    | `Documents/<note>/recording/` | Sound that is being recorded right now. |
    | `Documents/<note>/history/<number>.json` | Older versions of `manifest.json`. |
    | `PDFs/`, `pdfs.json` | The PDFs, and a list of which ones the app made. |
    | `search-2.json` | For search. It can be deleted. |

    `<note>`, `<page>` and `<file>` are UUIDs. `Making`, `Moving`, `Replaced`, `Restoring` and `Damaged` are only used while the app moves things.

    ## The 37 bytes in front

    `.json` files and `.ink` files start with a checksum, so that damage is noticed:

    - bytes 0 to 4: the letters `SEAL1`
    - bytes 5 to 36: the SHA-256 of everything after byte 36, as 32 bytes
    - from byte 37: the contents

    A `.json` file may also be plain JSON without the 37 bytes. An `.ink` file must have them.

    ## JSON

    The contents are UTF-8 JSON. Dates are seconds since 1 January 1970. Lengths are 96 to the inch, measured from the top left of the page.
    In `manifest.json`, `pages` is the list of pages in order. Each has an `id`, a `revision` and perhaps an `ink`:
    the page is `pages/<id>/<revision>.json`, and its handwriting is `pages/<id>/<ink>.ink`. No `ink` means no handwriting.
    `trashed` has pages that were thrown away, and `files` names the pictures and PDFs.

    ## Ink

    The contents of an `.ink` file are a PencilKit drawing. In Swift: `try PKDrawing(data: contents)`.

    ## To change a note from another app

    1. Take a number higher than `revision` in `manifest.json` and higher than any file in `pages/`.
    2. Write the changed pages as new files with that number. Do not change files that are there.
    3. Then write `manifest.json` in one step, with the new numbers, the new `revision` and a new `modified` date. Keep everything in it that you do not know.

    Use `NSFileCoordinator`. The app looks for changes when it comes to the front and when a note is opened.
    If a note was changed in both places, it keeps both.

    """
}
