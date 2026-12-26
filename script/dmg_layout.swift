// Writes the .DS_Store that gives a mounted disk image its window: size, background, icon places.
// Usage: swift dmg_layout.swift <mounted volume> <background inside the volume>
//
// Finder is the usual tool for this, but it has to open a window for it and takes the focus of
// whoever is working. The file is a "Bud1" buddy allocator with one B-tree ("DSDB") of records;
// this writes the smallest valid one: a header, a root block, the tree's superblock and one leaf.
import CoreGraphics
import Foundation

let window = CGRect(x: 200, y: 120, width: 640, height: 428)
let iconSize = 128.0
let places = [("Applications", 475, 200), ("BeamMac.app", 165, 200), (".background", 165, 700), (".VolumeIcon.icns", 475, 700)]

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

extension Data {
    mutating func add(_ value: UInt32) { Swift.withUnsafeBytes(of: value.bigEndian) { append(contentsOf: $0) } }
    mutating func add(_ text: String) { append(contentsOf: text.utf8) }
}

guard CommandLine.arguments.count == 3 else { fail("Usage: dmg_layout.swift <volume> <background>") }
let volume = URL(fileURLWithPath: CommandLine.arguments[1])
let background = URL(fileURLWithPath: CommandLine.arguments[2])

/// Finder still reads the picture's place from an alias record. Swift hides the calls that make
/// one (deprecated since 10.8), so they are looked up at run time.
func alias(to url: URL) -> Data {
    typealias NewAlias = @convention(c) (UnsafePointer<CChar>?, UnsafePointer<CChar>, UInt32, UnsafeMutablePointer<UnsafeMutablePointer<UnsafeMutableRawPointer?>?>, UnsafeMutablePointer<UInt8>?) -> OSStatus
    typealias HandleSize = @convention(c) (UnsafeMutablePointer<UnsafeMutableRawPointer?>) -> Int
    guard let services = dlopen("/System/Library/Frameworks/CoreServices.framework/CoreServices", RTLD_NOW),
          let make = dlsym(services, "FSNewAliasFromPath"), let measure = dlsym(services, "GetHandleSize") else { fail("This macOS has no alias calls.") }
    var handle: UnsafeMutablePointer<UnsafeMutableRawPointer?>?
    let status = unsafeBitCast(make, to: NewAlias.self)(nil, url.path, 0, &handle, nil)
    guard status == 0, let handle, let bytes = handle.pointee else { fail("No alias for \(url.path): \(status)") }
    return Data(bytes: bytes, count: unsafeBitCast(measure, to: HandleSize.self)(handle))
}

func plist(_ values: [String: Any]) -> Data {
    guard let data = try? PropertyListSerialization.data(fromPropertyList: values, format: .binary, options: 0) else { fail("Could not encode the window settings.") }
    return data
}

struct Record {
    let name: String
    let code: String
    let value: Data

    static func blob(_ name: String, _ code: String, _ data: Data) -> Record {
        var value = Data("blob".utf8)
        value.add(UInt32(data.count))
        return Record(name: name, code: code, value: value + data)
    }

    var encoded: Data {
        let units = Array(name.utf16)
        var data = Data()
        data.add(UInt32(units.count))
        for unit in units { Swift.withUnsafeBytes(of: unit.bigEndian) { data.append(contentsOf: $0) } }
        data.add(code)
        return data + value
    }
}

let windowSettings: [String: Any] = [
    "WindowBounds": "{{\(Int(window.minX)), \(Int(window.minY))}, {\(Int(window.width)), \(Int(window.height))}}",
    "ContainerShowSidebar": false, "ShowSidebar": false, "ShowStatusBar": false, "ShowPathbar": false,
    "ShowTabView": false, "ShowToolbar": false, "PreviewPaneVisibility": false, "SidebarWidth": 180,
]
let iconSettings: [String: Any] = [
    "viewOptionsVersion": 1, "backgroundType": 2, "backgroundImageAlias": alias(to: background),
    "backgroundColorRed": 1.0, "backgroundColorGreen": 1.0, "backgroundColorBlue": 1.0,
    "gridOffsetX": 0.0, "gridOffsetY": 0.0, "gridSpacing": 100.0, "arrangeBy": "none",
    "showIconPreview": false, "showItemInfo": false, "labelOnBottom": true, "textSize": 13.0, "iconSize": iconSize,
    "scrollPositionX": 0.0, "scrollPositionY": 0.0,
]
guard let bookmark = try? background.bookmarkData(options: [.minimalBookmark, .withoutImplicitSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil) else { fail("No bookmark for \(background.path)") }

var records = [
    Record.blob(".", "bwsp", plist(windowSettings)),
    Record.blob(".", "icvp", plist(iconSettings)),
    Record.blob(".", "pBBk", bookmark),
    Record(name: ".", code: "vSrn", value: { var data = Data("long".utf8); data.add(UInt32(1)); return data }()),
]
for (name, x, y) in places {
    var place = Data()
    place.add(UInt32(x))
    place.add(UInt32(y))
    place.add(UInt32.max)
    place.add(0xFFFF_0000)
    records.append(.blob(name, "Iloc", place))
}
// The tree is ordered by name without case, then by code.
records.sort { ($0.name.lowercased(), $0.code) < ($1.name.lowercased(), $1.code) }

func padded(_ data: Data, to size: Int) -> Data {
    guard data.count <= size else { fail("A block has \(data.count) bytes and \(size) of room.") }
    return data + Data(count: size - data.count)
}

// Block addresses carry the size's power of two in their low five bits.
let rootOffset: UInt32 = 2048, superOffset: UInt32 = 32, leafOffset: UInt32 = 4096
let blocks = [rootOffset | 11, superOffset | 5, leafOffset | 12]

var header = Data()
header.add(UInt32(1))
header.add("Bud1")
for value in [rootOffset, 2048, rootOffset] { header.add(value) }
header.append(Data(count: 16))

var superblock = Data()
for value in [2, 0, UInt32(records.count), 1, 4096] { superblock.add(UInt32(value)) }

var root = Data()
root.add(UInt32(blocks.count))
root.add(UInt32(0))
for index in 0..<256 { root.add(index < blocks.count ? blocks[index] : 0) }
root.add(UInt32(1))
root.append(4)
root.add("DSDB")
root.add(UInt32(1))
// Free blocks by size: what is left between the blocks above, then every larger power of two.
for width in 0..<32 {
    let free: [UInt32] = switch width {
    case 6...10: [1 << UInt32(width)]
    case 13...30: [1 << UInt32(width)]
    default: []
    }
    root.add(UInt32(free.count))
    for offset in free { root.add(offset) }
}

var leaf = Data()
leaf.add(UInt32(0))
leaf.add(UInt32(records.count))
for record in records { leaf.append(record.encoded) }

// Offsets count from the byte after the leading 1.
var file = padded(header, to: 4 + Int(superOffset))
file.append(padded(superblock, to: Int(rootOffset - superOffset)))
file.append(padded(root, to: 2048))
file.append(padded(leaf, to: 4096))
do { try file.write(to: volume.appendingPathComponent(".DS_Store")) } catch { fail(error.localizedDescription) }
