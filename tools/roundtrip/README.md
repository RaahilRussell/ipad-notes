# Round trips

Plays whole note-taking sessions on the app's real saving code: write, save, quit, reopen, back up, restore, move to a shared folder, install again. It also ends the app at bad moments and cuts writing off halfway. It keeps its own record of what was written, and after every trip each note must match it, stroke for stroke.

It runs on Linux or a Mac, with no Xcode. Without Swift on the machine, it uses Docker's official Swift image.

    tools/roundtrip.sh                    1,000 sessions, 1 to 2 minutes
    tools/roundtrip.sh --folders          with real files instead of memory (slower)
    tools/roundtrip.sh --seed 42          one session again, step by step
    tools/roundtrip.sh --sessions 200 --steps 80 --first 5000
    tools/roundtrip.sh --play "newNote write quit write backUp"      your own steps, in 200 variations

The names of the steps are in `enum Do` in `Session.swift`. `DONE` is the result. Each `LOST` line says what was lost, and for the first three also the shortest way there. The exit code is 0 only if nothing was lost.

One session in eight starts with a way to lose notes that was once a real bug (`known` in `main.swift`). When a new one is found, add it there.

A failure is a bug in the app or a wrong expectation in the simulator. Find out which before changing either.

## What it cannot show

Only a real iPad can prove these: PencilKit's own ink (here, strokes are plain numbers), how the Pencil and the screens behave, the microphone, iCloud, other apps using the folder at the same time (`SharedDisk`), and iPadOS itself giving the folder back after an update or a new install.
