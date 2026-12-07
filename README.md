# K-Drobo

A menu bar status monitor for Drobo NAS units. Drobo Dashboard no longer runs on
current macOS and Drobo is out of business, so K-Drobo brings back the part you need
most: knowing your drives are healthy.

Built and tested with a Drobo 5N2 on firmware 4.3.1. Other NAS models that speak the
same `nasd` status feed may work; reports are welcome.

- Bay lights, capacity gauge, SSD accelerator health, per-drive details (click a bay)
- Notifications when a drive fails or is removed, a rebuild starts, space runs low,
  errors appear, or the Drobo goes unreachable for 5 minutes
- One-click open/connect for the Drobo's SMB shares (Finder handles login and Keychain)
- Finds the Drobo automatically via Bonjour; the address can also be set in Settings
- Tells you when a new release is out (it reads this repo's latest release once a day)

**Read-only by design.** K-Drobo only listens to the Drobo's status feed. It never
writes to the Drobo and cannot change settings, firmware or data.

K-Drobo is an independent project. It is not made, endorsed or supported by Drobo
or StorCentric. "Drobo" is used only to say what the app works with.

## Download

Get the signed, notarized disk image from the [latest release](https://github.com/nms3/K-Drobo/releases/latest).
Open it and drag K-Drobo onto Applications. Requires macOS 14 or later, Apple silicon or Intel.
The disk includes Start Here, the full manual and a guide you can hand to an AI assistant.

## Build from source

Needs Xcode or the Swift command line tools (Swift 5.9+).

```
./deploy.sh            # release build, ad-hoc sign, install to /Applications, launch
./deploy.sh --nolaunch
```

Ad-hoc signing matters: macOS refuses unsigned local apps. Each rebuild changes the
signature, so macOS may ask for Local Network permission again.

## Self-tests

```
swift build
.build/debug/KDrobo --selftest-parse Fixtures/drobo5n2-healthy.xml
.build/debug/KDrobo --selftest-scenarios Fixtures/drobo5n2-healthy.xml   # failure-state verdicts
.build/debug/KDrobo --selftest-live Drobo5N2.local
.build/debug/KDrobo --selftest-discover
.build/debug/KDrobo --selftest-shares Drobo5N2.local
.build/debug/KDrobo --selftest-render Fixtures/drobo5n2-healthy.xml /tmp/kdrobo-render
.build/debug/KDrobo --selftest-update https://api.github.com/repos/nms3/K-Drobo/releases/latest 1.0.0
```

The fixture is a real 5N2 status frame with serial numbers replaced.

## Releases

`./deploy.sh --release` builds the notarized disk image with the K-Sweet disk-image kit (not part of
this repo; a plain `./deploy.sh` needs only Swift). Installed copies find new versions through
GitHub's latest-release API, so a release is: bump `VERSION` in `deploy.sh` and `dmg.json`, build,
then `gh release create vX.Y.Z dist/K-Drobo-X.Y.Z.dmg`. Drafts and pre-releases are never offered.

## Protocol notes

The Drobo's `nasd` service on TCP 5000 needs no login and no handshake. On connect it
pushes a frame, then repeats roughly every 30 seconds on the same connection:

| bytes | content |
|---|---|
| 0-7 | `DRINASD\0` |
| 8-11 | version, observed `01 01 00 00` |
| 12-15 | payload length, big-endian (includes a trailing NUL) |
| 16- | UTF-8 XML, root `<ESATMUpdate>` |

Status codes were never published by Drobo. Meanings used here come from:

- Unit flags (`mStatus`): drobo-utils `_unitstatus`, https://github.com/petersilva/drobo-utils/blob/main/Drobo.py
- Slot codes and NAS specifics: https://github.com/droboports/droboports.github.io/wiki/NASD-XML-format
- Framing (NUL terminator, 5N2 slot layout): https://github.com/jerimiah797/drobo-nas-protocol

A healthy 5N2 with all bays full reports `mStatus` 0x18000. Unrecognized codes are shown
raw rather than hidden. The management port (5001) is deliberately not used.

## Gotchas

- Recent macOS has no AFP client. Shares must be mounted over SMB.
- `smbutil view` stalls while a share from the same server is mounted, so share names
  are cached and mounted shares are detected from the volume list instead.

## License

MIT. See [LICENSE](LICENSE).
