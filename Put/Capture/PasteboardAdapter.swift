import AppKit

enum PasteboardReadError: Error, Equatable {
    case unreadableRepresentation(String)
    case emptyItem
}

enum PasteboardWriteError: Error, Equatable {
    case emptySnapshot
    case representationRejected(String)
    case writeFailed
}

/// Injectable pasteboard seam wrapping `NSPasteboard` in production.
@MainActor
protocol PasteboardAdapter: AnyObject {
    var changeCount: Int { get }
    func readSnapshot() throws -> PasteboardSnapshot?
    @discardableResult
    func write(_ snapshot: PasteboardSnapshot) throws -> Int
}

/// Real general-pasteboard adapter. Reads and writes complete all-or-nothing snapshots.
@MainActor
final class SystemPasteboardAdapter: PasteboardAdapter {
    private let pasteboard: NSPasteboard

    init(pasteboard: NSPasteboard = .general) {
        self.pasteboard = pasteboard
    }

    var changeCount: Int {
        pasteboard.changeCount
    }

    func readSnapshot() throws -> PasteboardSnapshot? {
        guard let items = pasteboard.pasteboardItems, !items.isEmpty else {
            return nil
        }
        var snapshotItems: [PasteboardItemSnapshot] = []
        for item in items {
            let types = item.types
            guard !types.isEmpty else {
                throw PasteboardReadError.emptyItem
            }
            var representations: [PasteboardRepresentationSnapshot] = []
            for type in types {
                guard let data = item.data(forType: type) else {
                    throw PasteboardReadError.unreadableRepresentation(type.rawValue)
                }
                representations.append(
                    PasteboardRepresentationSnapshot(type: type.rawValue, data: data)
                )
            }
            snapshotItems.append(PasteboardItemSnapshot(representations: representations))
        }
        return PasteboardSnapshot(items: snapshotItems)
    }

    @discardableResult
    func write(_ snapshot: PasteboardSnapshot) throws -> Int {
        guard !snapshot.isEmpty else {
            throw PasteboardWriteError.emptySnapshot
        }
        let pasteboardItems: [NSPasteboardItem] = try snapshot.items.map { item in
            let pasteboardItem = NSPasteboardItem()
            for representation in item.representations {
                let type = NSPasteboard.PasteboardType(representation.type)
                guard pasteboardItem.setData(representation.data, forType: type) else {
                    throw PasteboardWriteError.representationRejected(representation.type)
                }
            }
            return pasteboardItem
        }
        pasteboard.clearContents()
        guard pasteboard.writeObjects(pasteboardItems) else {
            throw PasteboardWriteError.writeFailed
        }
        return pasteboard.changeCount
    }
}
