# K-Drobo Manual

K-Drobo is a menu bar monitor for your Drobo. Drobo Dashboard no longer runs on current macOS and
Drobo is out of business, so K-Drobo brings back the part you need most: knowing your drives are
healthy, and hearing about it straight away when they aren't.

K-Drobo is free and open source. It is an independent project, not made, endorsed or supported by
Drobo or StorCentric.

![K-Drobo watching a healthy Drobo](../snapshots/panel-healthy.png)

## Install

1. Double-click the K-Drobo disk image you downloaded.
2. Drag **K-Drobo** onto **Applications**.
3. Open K-Drobo from your Applications folder. The first time, macOS asks if you are sure you want
   to open an app from the internet: click **Open**.
4. Eject the disk image. You no longer need it.

K-Drobo needs macOS 14 or newer and runs on Apple silicon and Intel Macs. Your Mac and your Drobo
must be on the same network.

## Which Drobos work

K-Drobo was built and tested with a **Drobo 5N2** on firmware 4.3.1. It reads the network status
report that Drobo's network models send out, so other network Drobos (such as the 5N) are likely
to work. Drobos that plug straight into a Mac by USB or Thunderbolt don't send that report, so
K-Drobo can't see them.

## Permissions macOS asks for

- **Local network.** macOS asks whether K-Drobo may find and connect to devices on your local
  network. Click **Allow**: this is how it hears from the Drobo. If you clicked **Don't Allow**, turn
  it on in **System Settings ▸ Privacy & Security ▸ Local Network**.
- **Notifications.** Click **Allow** so K-Drobo can warn you about problems. You can change this
  later in **System Settings ▸ Notifications ▸ K-Drobo**.

## Finding your Drobo

The first time it opens, K-Drobo looks for a Drobo on your network by itself. While it looks, the
panel says "Looking for a Drobo on your network…". When it finds one it connects, remembers it,
and shows its status.

If it can't find one, or you have more than one Drobo:

1. Click the menu bar icon, then the gear at the bottom of the panel.
2. Type the Drobo's name (such as **Drobo5N2.local**) or its IP address in the box.
3. Click **Connect**, or press Return.

**Find** starts the automatic search again.

## Reading the panel

Click the menu bar icon to open the panel. From the top:

- **The name and model** of your Drobo, its firmware version, and a badge: **Live** (status
  arriving), **Connecting**, **Searching** or **Offline**.
- **The health box.** Green with a shield when everything is fine, yellow when something needs
  attention, red when you need to act. Each problem is listed with what it means and what to do.
- **The bays**, numbered as on the front of the Drobo, each with its drive, size and light.
  **Click a bay** to see that drive's serial number, firmware, error count and raw status code.
  Click it again to close the details.
- **The capacity gauge**: ten segments, plus how much is used and how much is free.
- **SSD accelerator**, on Drobos that have one: the drive and how much of its life is left.
- **Share buttons**: one for each shared folder on the Drobo (see "Opening the Drobo's shares").
- **The footer**: when the last status arrived, then **?** (the manual and AI guide),
  **Reconnect**, the **gear** (settings) and **Quit**.

The Drobo sends a fresh report about every 30 seconds, so "Updated just now" is normal.

## What the lights mean

The lights match the ones on the front of the Drobo:

| Light | Label | What to do |
|---|---|---|
| Green | Healthy | Nothing |
| Yellow | Upgrade suggested | Plan to replace this drive with a larger one |
| Red | Replace with larger drive | Replace it soon; the Drobo is nearly full |
| Green and yellow, flashing | Rebuilding | Leave every drive in place until it finishes |
| Red, flashing | Failed, Removed or Needs attention | Replace the drive with one of equal or larger size |
| Off | Empty | Nothing; the bay has no drive |
| Grey | Unknown status | The Drobo sent a code K-Drobo doesn't know; it is shown as is |

![A failed drive](../snapshots/panel-failed.png)

## Notifications

With **Notify me about problems** on (it is on at first), K-Drobo tells you when:

- a drive fails or is removed,
- your data is not protected (another failure could lose data),
- the Drobo starts rebuilding ("Data protection in progress"),
- space runs low or the Drobo is almost full,
- a drive reports errors, or the SSD accelerator is wearing out,
- the Drobo can't be reached for 5 minutes, and again when it is back,
- everything is healthy again after a problem.

Problems that already exist when K-Drobo opens are announced once, so you don't miss one that
happened while your Mac was off. Time your Mac spends asleep doesn't count toward the 5 minutes.

Many Drobos have their own email alerts switched off. If yours does, the settings say so: K-Drobo's
notifications are then your only warning, so keep them on and keep **Launch at login** on.

## The menu bar icon

The icon is a tiny Drobo with one light per bay.

- **Coloured lights** show each bay's state. Switch off **Color lights in the menu bar** for a
  plain icon; it still turns to colour when something needs attention.
- **Flashing lights** flash in the icon too.
- **A dotted outline** means K-Drobo isn't receiving status right now.

## Opening the Drobo's shares

The buttons under the bays are the Drobo's shared folders. Click one to open it in Finder. If it
isn't connected yet, Finder connects it and asks for your Drobo user name and password the first
time (tick **Remember this password in my keychain** so it doesn't ask again). A share that is
already connected shows a tick on its button.

**DroboApps** is the Drobo's own storage for add-on apps, not your files.

## When the Drobo goes offline

If the reports stop, the badge says **Offline**, a red box says "Not receiving updates", and the
panel keeps showing the last status it received, dimmed. K-Drobo keeps trying to reconnect by
itself.

![Not receiving updates](../snapshots/panel-offline.png)

## Settings

Click the gear at the bottom of the panel:

- **Drobo name or IP address**, with **Connect** and **Find** (see "Finding your Drobo").
- **Notify me about problems.**
- **Color lights in the menu bar.**
- **Launch at login.** Turn it on so K-Drobo is always watching.

The bottom of the settings shows K-Drobo's version.

## Updates

Once a day, K-Drobo asks GitHub, where its releases are published, whether a newer version is out.
When there is one, a blue box near the bottom of the panel says "K-Drobo 1.1.0 is ready" (with the
new number). Click **Get It** to open the download page, then install the new disk image the same
way as the first one: drag K-Drobo onto Applications and choose **Replace**. Your settings stay.

![An update is ready](../snapshots/panel-update.png)

The check sends nothing about you or your Drobo; it only reads the public list of releases. If your
Mac is offline, K-Drobo just tries again the next day. K-Drobo never downloads or installs anything
by itself.

## If something is not working

**"No Drobo found on the network."**
Check the Drobo is switched on and connected to the same network as your Mac. Then type its name
or IP address in the settings and click **Connect**. The Drobo's IP address is shown in your
router's list of devices.

**It stays on Searching or Connecting.**
Open **System Settings ▸ Privacy & Security ▸ Local Network** and make sure **K-Drobo** is on. Then
click **Reconnect** at the bottom of the panel.

**It says Offline, but the Drobo is on.**
Click **Reconnect**. If your Mac is on a VPN, try with the VPN off: some VPNs block the local
network. If the Drobo's address changed, click the gear, then **Find**.

**No notifications arrive.**
Check **Notify me about problems** is on in the settings, and that notifications for K-Drobo are
allowed in **System Settings ▸ Notifications**. Focus modes can hold them back too.

**A share button asks for a password every time.**
Tick **Remember this password in my keychain** when Finder asks.

**No share buttons.**
They appear after K-Drobo has asked the Drobo for its list of shares, which takes a moment after it
connects. Click **Reconnect** if they don't appear.

**A bay shows "Unknown status".**
Drobo never published the meaning of every code. K-Drobo shows the raw number instead of guessing.
Click the bay to see it, and check the light on the Drobo itself.

## What K-Drobo can't do

K-Drobo only listens. It can't change Drobo settings, update firmware, set dual-drive redundancy,
switch on the Drobo's email alerts, shut the Drobo down, or move or recover files. It can't repair a
Drobo either. It tells you when an update is out but doesn't install it for you.

**Keep a second copy.** Drobo is out of business and its way of storing data is its own, so if the
Drobo itself fails, few tools can read its drives. Copy anything you can't lose onto other storage
as well.

## Removing K-Drobo

1. Click the menu bar icon, then the gear, and switch off **Launch at login**.
2. Click the **Quit** button at the bottom of the panel.
3. Drag **K-Drobo** from Applications to the Trash.

Its few settings are in **Library ▸ Preferences ▸ com.nms3.kdrobo.plist** in your home folder; you
can delete that file too. K-Drobo never stored anything on the Drobo.

## Open source

K-Drobo's source code is at **github.com/nms3/K-Drobo**, under the MIT License. Anyone can read it,
build it, fix it and extend it.
