import AppKit

// Status code meanings come from two community sources that reverse-engineered
// Drobo firmware; Drobo never published them:
//   Unit flags: drobo-utils `_unitstatus` (github.com/petersilva/drobo-utils, Drobo.py)
//   Slot codes: drobo-utils `_ledstatus` plus the DroboPorts NASD XML notes
//               (github.com/droboports/droboports.github.io/wiki/NASD-XML-format)
// Anything not listed there is surfaced as "unrecognized" with its raw code, never hidden.

enum HealthLevel: Int, Comparable {
    case ok, info, warning, critical

    static func < (a: HealthLevel, b: HealthLevel) -> Bool { a.rawValue < b.rawValue }
}

struct HealthIssue: Identifiable, Hashable {
    let id: String
    let level: HealthLevel
    let title: String
    let detail: String
}

struct HealthReport: Equatable {
    let level: HealthLevel
    let headline: String
    let issues: [HealthIssue]

    init(status s: DroboStatus) {
        var issues: [HealthIssue] = []
        func add(_ id: String, _ level: HealthLevel, _ title: String, _ detail: String) {
            guard !issues.contains(where: { $0.id == id }) else { return }
            issues.append(HealthIssue(id: id, level: level, title: title, detail: detail))
        }

        // Unit-level flags
        let f = s.statusFlags
        if f & 0x0020 != 0 {
            add("missing-disks", .critical, "Too many drives missing",
                "The Drobo can't access its data. Reinsert any removed drives in their original bays.")
        }
        if f & 0x0008 != 0 {
            add("no-disks", .critical, "No drives detected", "The Drobo reports no drives installed.")
        }
        if f & 0x0010 != 0 {
            add("bad-disk", .critical, "A drive has failed",
                "Replace the drive whose bay light is flashing red with one of equal or larger size.")
        }
        if f & 0x0040 != 0 {
            add("no-redundancy", .critical, "Data is not protected",
                "Another drive failure could lose data. Replace the failed or missing drive as soon as possible.")
        }
        if f & 0x0200 != 0 {
            add("relayout", .warning, "Data protection in progress",
                "The Drobo is rebuilding redundancy. Don't remove drives or power it off until this finishes.")
        }
        // The red/yellow alert bits are also raised by drive failures and removals
        // (e.g. 0x8046 "a drive has been removed"), so only read them as capacity
        // warnings when no drive problem is flagged. The numeric check below still applies.
        let driveProblem = f & (0x0010 | 0x0020 | 0x0040) != 0
        if f & 0x0100 != 0 {
            add("capacity", .critical, "Drobo is full",
                "No space left. Replace the smallest drive with a larger one or delete files.")
        } else if driveProblem {
            // handled by the numeric check
        } else if f & 0x0002 != 0 {
            add("capacity", .critical, "Almost out of space",
                "Used space passed \(s.redThreshold / 100)%. Add a drive or replace the smallest one soon.")
        } else if f & 0x0004 != 0 {
            add("capacity", .warning, "Running low on space",
                "Used space passed \(s.yellowThreshold / 100)%. Plan a drive upgrade.")
        }
        if f & 0x0800 != 0 {
            add("mismatched", .warning, "Mismatched drives",
                "Some drives belong to a different Drobo disk pack.")
        }
        if f & 0x10000000 != 0 {
            add("unknown-error", .critical, "Drobo reported an error",
                "Status flags 0x\(String(f, radix: 16)). Check the unit's front lights.")
        }
        if f & 0x0400 != 0 {
            add("format", .info, "Formatting", "The Drobo is formatting its volume.")
        }
        if f & 0x2000 != 0 {
            add("new-firmware", .info, "Restart pending", "New firmware is installed and takes effect after a restart.")
        }
        if f & 0x1000 != 0 {
            add("unknown-version", .warning, "Unknown firmware version", "The Drobo reports an unrecognized version.")
        }

        // Capacity cross-check, in case the flags lag behind the numbers.
        let usedBasisPoints = Int(s.usedFraction * 10000)
        if usedBasisPoints >= s.redThreshold {
            add("capacity", .critical, "Almost out of space",
                "\(Int(s.usedFraction * 100))% used. Add a drive or replace the smallest one soon.")
        } else if usedBasisPoints >= s.yellowThreshold {
            add("capacity", .warning, "Running low on space",
                "\(Int(s.usedFraction * 100))% used. Plan a drive upgrade.")
        }

        // Per-slot
        for slot in s.slots {
            let where_ = slot.isAccelerator ? "The SSD accelerator" : "Bay \(slot.number + 1)"
            switch slot.light {
            case .failed:
                add("slot\(slot.number)-failed", .critical, "\(where_) drive failed",
                    "Replace it with a drive of equal or larger size. Leave the other drives in place.")
            case .removed:
                add("slot\(slot.number)-removed", .critical, "\(where_) drive removed",
                    "A drive was pulled while the Drobo was running. Reinsert it or insert a replacement.")
            case .rebuilding:
                add("relayout", .warning, "Data protection in progress",
                    "The Drobo is rebuilding redundancy. Don't remove drives or power it off until this finishes.")
            case .red:
                add("slot\(slot.number)-red", .critical,
                    slot.isEmpty ? "\(where_) needs a drive" : "\(where_) needs a larger drive",
                    slot.isEmpty ? "The Drobo is nearly full. Insert a drive in this bay."
                                 : "The Drobo is nearly full. It recommends replacing the drive in this bay with a bigger one.")
            case .yellow:
                add("slot\(slot.number)-yellow", .warning,
                    slot.isEmpty ? "\(where_) is ready for a drive" : "\(where_) should be upgraded",
                    slot.isEmpty ? "Space is getting low. Adding a drive here will expand capacity."
                                 : "Space is getting low. The Drobo suggests a bigger drive in this bay.")
            case .attention:
                add("slot\(slot.number)-attention", .critical, "\(where_) needs attention",
                    "Its light is flashing red (code \(slot.statusCode)).")
            case .unrecognized:
                add("slot\(slot.number)-unknown", .warning, "\(where_) reports an unfamiliar status",
                    "Status code \(slot.statusCode). Compare with the light on the front of the Drobo.")
            default:
                break
            }
            if slot.errorCount > 0 {
                add("slot\(slot.number)-errors", .warning, "\(where_) has reported errors",
                    "\(slot.errorCount) error\(slot.errorCount == 1 ? "" : "s") on \(slot.displayName). Consider replacing it while data is still protected.")
            }
            if let life = slot.ssdLifeRemaining, slot.isAccelerator, !slot.isEmpty, life <= 10 {
                add("ssd-life", .warning, "SSD accelerator wearing out", "\(life)% life remaining.")
            }
        }

        // Flags nobody has documented. 0x8000 is set on every healthy unit, and
        // 0x10000 appears on healthy units with no empty bays.
        let known: UInt32 = 0x8000 | 0x10000 | 0x10000000 | 0x7FFE
        let unknownBits = f & ~known
        if unknownBits != 0 {
            add("unknown-flags", .info, "Unrecognized status flags",
                "0x\(String(unknownBits, radix: 16)). Probably harmless, but worth a look at the Drobo's lights.")
        }

        // A bay-specific failure says more than the unit's generic "bad disk" flag.
        if issues.contains(where: { $0.id.hasSuffix("-failed") }) {
            issues.removeAll { $0.id == "bad-disk" }
        }

        issues.sort { $0.level > $1.level }
        self.issues = issues
        level = issues.first?.level ?? .ok
        if let top = issues.first(where: { $0.level >= .warning }) {
            headline = top.title
        } else {
            headline = s.redundancyDescription.map { "Data is protected (\($0.lowercased())). All drives are healthy." }
                ?? "Data is protected. All drives are healthy."
        }
    }
}

// MARK: - Bay lights

enum BayLight: Equatable {
    case off, green, yellow, red
    case rebuilding     // flashing green/yellow
    case failed         // flashing red
    case removed        // flashing red, drive pulled
    case attention      // other flashing-red combinations
    case unrecognized

    var colors: (NSColor, NSColor?) {
        switch self {
        case .off: return (.tertiaryLabelColor, nil)
        case .green: return (.kGreen, nil)
        case .yellow: return (.kYellow, nil)
        case .red: return (.kRed, nil)
        case .rebuilding: return (.kGreen, .kYellow)
        case .failed, .removed, .attention: return (.kRed, .clear)
        case .unrecognized: return (.systemGray, nil)
        }
    }

    var isFlashing: Bool { colors.1 != nil }

    var label: String {
        switch self {
        case .off: return "Empty"
        case .green: return "Healthy"
        case .yellow: return "Upgrade suggested"
        case .red: return "Replace with larger drive"
        case .rebuilding: return "Rebuilding"
        case .failed: return "Failed"
        case .removed: return "Removed"
        case .attention: return "Needs attention"
        case .unrecognized: return "Unknown status"
        }
    }
}

extension DroboStatus.Slot {
    var light: BayLight {
        switch statusCode {
        case 0x80: return .off
        case 0x81: return .removed
        case 0x86: return .failed
        default: break
        }
        switch statusCode & 0x0F {
        case 0: return .off
        case 1: return .red
        case 2: return .yellow
        case 3: return .green
        case 4: return .rebuilding
        case 5, 6: return .attention
        default: return .unrecognized
        }
    }
}

extension NSColor {
    static let kGreen = NSColor(srgbRed: 0.30, green: 0.85, blue: 0.40, alpha: 1)
    static let kYellow = NSColor(srgbRed: 1.00, green: 0.78, blue: 0.20, alpha: 1)
    static let kRed = NSColor(srgbRed: 1.00, green: 0.30, blue: 0.28, alpha: 1)
    static let kBlue = NSColor(srgbRed: 0.25, green: 0.60, blue: 1.00, alpha: 1)
}
