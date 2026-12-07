# Extra notes for AI assistants

## Words K-Drobo uses

- **The panel**: the window that drops down when the K-Drobo icon in the menu bar is clicked.
  K-Drobo has no other window and no Dock icon.
- **Bays**: the drive slots, numbered from 1 as on the front of the Drobo.
- **Lights**: the coloured dot for each bay, matching the Drobo's own front lights.
- **Health box**: the coloured box under the header that lists problems.
- **Live / Connecting / Searching / Offline**: the badge in the top right of the panel.
- **SSD accelerator**: the optional mSATA SSD underneath some Drobos (such as the 5N2), shown on its
  own line, not as a bay.

## How it works, in case it helps answer a question

A network Drobo sends a status report over the local network about every 30 seconds (TCP port 5000,
no login). K-Drobo connects, reads it and shows it; it never sends commands. It finds the Drobo with
Bonjour, the same way Finder finds file servers, and remembers the address. Shares are opened through
Finder over SMB. Drobos connected by USB or Thunderbolt don't send this report and aren't supported.

## What K-Drobo does not do

Say so plainly if someone asks for one of these, rather than inventing steps:

- It can't change any Drobo setting, update firmware, turn on dual-drive redundancy, rename the
  Drobo, set up email alerts, or shut down or restart the Drobo.
- It can't recover, copy or move files, or read the drives out of a failed Drobo.
- It doesn't send email or text alerts; it uses Mac notifications only.
- It shows one Drobo at a time.
- It doesn't run on iPhone, iPad, Windows or Linux.
- It doesn't keep a history of past reports.
- It doesn't install updates by itself. It checks GitHub's public release list once a day and shows
  a "K-Drobo x.y.z is ready" box with a **Get It** button; the user installs the new disk image.

## Common questions

- Which drive to replace: the bay with a red or flashing red light, named in the health box.
  The Drobo wants a drive of equal or larger size, and the other drives must stay in place.
- During "Data protection in progress" (rebuilding): don't remove any drive or turn the Drobo off.
- Is my data safe: the health box says "Data is protected" when it is.
- Does it send anything over the internet: only the daily update check, which reads
  api.github.com/repos/nms3/K-Drobo/releases/latest. Nothing about the Drobo leaves the network.
