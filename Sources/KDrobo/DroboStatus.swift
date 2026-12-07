import Foundation

/// One decoded <ESATMUpdate> message.
struct DroboStatus: Equatable {
    var name: String
    var model: String
    var serial: String
    var firmware: String
    var firmwareDate: String

    var statusFlags: UInt32
    var statusEx: UInt32
    var relayoutCount: Int
    var doubleDegradedCount: Int

    var totalBytes: Int64
    var usedBytes: Int64
    var freeBytes: Int64
    /// Thresholds are stored in hundredths of a percent (8500 = 85%).
    var yellowThreshold: Int
    var redThreshold: Int

    var emailAlertsEnabled: Bool
    /// mFirmwareFeatureStates: 6 = single-drive redundancy, 7 = dual (per DroboPorts notes).
    var featureStates: Int
    var slots: [Slot]

    var redundancyDescription: String? {
        switch featureStates {
        case 6: return "Single-drive redundancy"
        case 7: return "Dual-drive redundancy"
        default: return nil
        }
    }

    var usedFraction: Double {
        totalBytes > 0 ? Double(usedBytes) / Double(totalBytes) : 0
    }

    /// The front-panel drive bays (hard drives), excluding the mSATA accelerator.
    var bays: [Slot] { slots.filter { !$0.isAccelerator } }
    var accelerator: Slot? { slots.first { $0.isAccelerator } }

    struct Slot: Equatable, Identifiable {
        var number: Int
        /// The 5N2's mSATA SSD sits in an extra slot after the five bays
        /// (mDiskType 4 when populated).
        var isAccelerator: Bool
        var statusCode: Int
        var diskState: Int
        var diskType: Int
        var make: String
        var firmware: String
        var serial: String
        var capacityBytes: Int64
        var errorCount: Int
        var ssdLifeRemaining: Int?

        var id: Int { number }
        var isEmpty: Bool { capacityBytes == 0 && make.isEmpty }
        var displayName: String {
            make.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
        }
    }
}

extension DroboStatus {
    enum ParseError: LocalizedError {
        case notXML(String)
        case notStatus

        var errorDescription: String? {
            switch self {
            case .notXML(let reason): return "Status message is not valid XML (\(reason))"
            case .notStatus: return "Message is not an ESATMUpdate status report"
            }
        }
    }

    init(xml data: Data) throws {
        // The payload is NUL-terminated and the frame length counts the NUL.
        var xml = data
        while xml.last == 0 { xml.removeLast() }
        let root = try XElement.parse(xml)
        guard root.name == "ESATMUpdate" else { throw ParseError.notStatus }

        name = root.string("mName").nonEmpty ?? root.string("mDroboName").nonEmpty ?? "Drobo"
        model = root.string("mModel").nonEmpty ?? "Drobo"
        serial = root.string("mSerial")
        firmware = root.string("mVersion")
        firmwareDate = root.string("mReleaseDate")

        statusFlags = UInt32(truncatingIfNeeded: root.int64("mStatus"))
        statusEx = UInt32(truncatingIfNeeded: root.int64("mStatusEx"))
        relayoutCount = root.int("mRelayoutCount")
        doubleDegradedCount = root.int("mDoubleDegradedCnt")

        totalBytes = root.int64("mTotalCapacityProtected")
        usedBytes = root.int64("mUsedCapacityProtected")
        freeBytes = root.int64("mFreeCapacityProtected")
        yellowThreshold = root.int("mYellowThreshold", default: 8500)
        redThreshold = root.int("mRedThreshold", default: 9500)
        emailAlertsEnabled = root.int("DNASEmailConfigEnabled") != 0
        featureStates = root.int("mFirmwareFeatureStates")

        let slotNodes = root.child("mSlotsExp")?.children ?? []
        // 5-bay units report six slots; the last is the mSATA accelerator even when empty.
        let acceleratorSlot = (slotNodes.count == 6 && model.hasPrefix("Drobo 5")) ? 5 : nil
        slots = slotNodes.map { node in
            let number = node.int("mSlotNumber")
            let diskType = node.int("mDiskType")
            return Slot(
                number: number,
                isAccelerator: diskType == 4 || number == acceleratorSlot,
                statusCode: node.int("mStatus"),
                diskState: node.int("mDiskState"),
                diskType: diskType,
                make: node.string("mMake").trimmingCharacters(in: .whitespaces),
                firmware: node.string("mDiskFwRev"),
                serial: node.string("mSerial"),
                capacityBytes: node.int64("mPhysicalCapacity"),
                errorCount: node.int("mErrorCount"),
                ssdLifeRemaining: node.child("SSDLifeRemaining").flatMap { Int($0.text) }
            )
        }
        .sorted { $0.number < $1.number }
    }
}

// MARK: - Minimal XML tree

struct XElement {
    var name: String
    var text: String = ""
    var children: [XElement] = []

    func child(_ name: String) -> XElement? { children.first { $0.name == name } }
    func string(_ name: String) -> String { child(name)?.text ?? "" }
    func int(_ name: String, default fallback: Int = 0) -> Int { Int(string(name)) ?? fallback }
    func int64(_ name: String) -> Int64 { Int64(string(name)) ?? 0 }

    static func parse(_ data: Data) throws -> XElement {
        let delegate = TreeBuilder()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        guard parser.parse(), let root = delegate.root else {
            throw DroboStatus.ParseError.notXML(parser.parserError?.localizedDescription ?? "empty document")
        }
        return root
    }

    private final class TreeBuilder: NSObject, XMLParserDelegate {
        var stack: [XElement] = []
        var root: XElement?

        func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                    qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
            stack.append(XElement(name: elementName))
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            guard !stack.isEmpty else { return }
            stack[stack.count - 1].text += string
        }

        func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?,
                    qualifiedName qName: String?) {
            guard var node = stack.popLast() else { return }
            node.text = node.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if stack.isEmpty {
                root = node
            } else {
                stack[stack.count - 1].children.append(node)
            }
        }
    }
}

extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
