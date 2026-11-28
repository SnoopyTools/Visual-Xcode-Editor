import Foundation

struct Workspace {
    static let sample = #"""
    import SwiftUI

    struct ContentView: View {
        @State private var count = 0
        @State private var enabled = false
        @State private var name = "Guest"

        var body: some View {
            VStack {
                Text("Welcome").font(.title)
                Text("Count: \(count)")
                TextField("Name", text: $name)
                Toggle("Enable feature", isOn: $enabled)
                Button("Increase count") {
                    count += 1
                }.buttonStyle(.borderedProminent)
                Button("Reset") {
                    count = 0
                    enabled = false
                }
                Divider()
                Text("Hello, \(name)")
            }.padding()
        }
    }
    """#
    static func make() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("VisualEditor-"+UUID().uuidString, isDirectory:true)
        try FileManager.default.createDirectory(at:url,withIntermediateDirectories:true); return url
    }
    static func importCopy(_ source: URL) throws -> URL {
        let root = try make(); let dest = root.appendingPathComponent(source.lastPathComponent)
        let values = try source.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey]); guard values.isSymbolicLink != true else { throw CocoaError(.fileReadUnsupportedScheme) }
        if values.isDirectory == true { try copyTree(source,to:dest) } else { try FileManager.default.copyItem(at:source,to:dest) }
        return root
    }
    static func copyTree(_ source:URL,to dest:URL) throws {
        let fm = FileManager.default; try fm.createDirectory(at:dest,withIntermediateDirectories:true)
        for url in try fm.contentsOfDirectory(at:source,includingPropertiesForKeys:[.isDirectoryKey,.isSymbolicLinkKey],options:[]) {
            if [".git","DerivedData",".build"].contains(url.lastPathComponent) { continue }
            let v = try url.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey]); if v.isSymbolicLink == true { continue }
            let target = dest.appendingPathComponent(url.lastPathComponent)
            if v.isDirectory == true { try copyTree(url,to:target) } else { try fm.copyItem(at:url,to:target) }
        }
    }
    static func files(_ root:URL) -> [URL] {
        let e = FileManager.default.enumerator(at:root,includingPropertiesForKeys:[.isRegularFileKey],options:[]); var list:[URL] = []
        while let url = e?.nextObject() as? URL { if (try? url.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile) == true { list.append(url) } }; return list.sorted{$0.path < $1.path}
    }
    static func relative(_ url:URL,_ root:URL) -> String { String(url.path.dropFirst(root.path.count+1)) }
    // Uncompressed, UTF-8 ZIP, with CRC32; no dependency and no executable content is loaded.
    static func zip(_ root:URL) throws -> Data {
        var result = Data(); var central = Data(); var count = 0
        for url in files(root) {
            let name = Data(relative(url,root).utf8); let payload = try Data(contentsOf:url)
            guard name.count <= 65535, payload.count <= 100_000_000, result.count + payload.count < 250_000_000, count < 65535 else { throw CocoaError(.fileWriteOutOfSpace) }
            let crc = crc32(payload); let size = UInt32(payload.count); let offset = UInt32(result.count)
            result.u32(0x04034b50); result.u16(20); result.u16(0x0800); result.u16(0); result.u16(0); result.u16(33); result.u32(crc); result.u32(size); result.u32(size); result.u16(UInt16(name.count)); result.u16(0); result.append(name); result.append(payload)
            central.u32(0x02014b50); central.u16(20); central.u16(20); central.u16(0x0800); central.u16(0); central.u16(0); central.u16(33); central.u32(crc); central.u32(size); central.u32(size); central.u16(UInt16(name.count)); central.u16(0); central.u16(0); central.u16(0); central.u16(0); central.u32(0); central.u32(offset); central.append(name); count += 1
        }
        let offset = UInt32(result.count); let length = UInt32(central.count); result.append(central); result.u32(0x06054b50); result.u16(0); result.u16(0); result.u16(UInt16(count)); result.u16(UInt16(count)); result.u32(length); result.u32(offset); result.u16(0); return result
    }
    static let crcTable:[UInt32] = (0..<256).map { i in var c = UInt32(i); for _ in 0..<8 { c = c & 1 == 1 ? (c >> 1) ^ 0xedb88320 : c >> 1 }; return c }
    static func crc32(_ data:Data) -> UInt32 { var c:UInt32 = 0xffffffff; for b in data { c = (c >> 8) ^ crcTable[Int((c ^ UInt32(b)) & 255)] }; return c ^ 0xffffffff }
}
private extension Data {
    mutating func u16(_ v:UInt16) { append(UInt8(truncatingIfNeeded:v)); append(UInt8(truncatingIfNeeded:v >> 8)) }
    mutating func u32(_ v:UInt32) { u16(UInt16(truncatingIfNeeded:v)); u16(UInt16(truncatingIfNeeded:v >> 16)) }
}
