import SwiftUI
import UniformTypeIdentifiers

@MainActor final class EditorModel: ObservableObject {
    @Published var source = Workspace.sample
    @Published var files:[URL] = []
    @Published var current:URL?
    @Published var selection:Int?
    @Published var runtime:[String:String] = [:]
    @Published var message = "Ready — sample project"
    @Published var canUndo = false
    @Published var canRedo = false
    @Published var root:URL?
    private var undoStack:[String] = []; private var redoStack:[String] = []
    var engine:SourceEngine { SourceEngine(source) }
    var selected:ViewNode? { engine.roots.flatMap(\.all).first{$0.id == selection} }
    init() { sample() }
    func sample() {
        do { let dir = try Workspace.make(); let file = dir.appendingPathComponent("ContentView.swift"); try Workspace.sample.write(to:file,atomically:true,encoding:.utf8); try install(dir); message = "Sample opened" } catch { message = error.localizedDescription }
    }
    func install(_ dir:URL) throws {
        let list = Workspace.files(dir).filter{$0.pathExtension.lowercased() == "swift"}; guard let first = list.first(where:{$0.lastPathComponent == "ContentView.swift"}) ?? list.first else { throw CocoaError(.fileReadUnknown) }
        let contents = try String(contentsOf:first,encoding:.utf8); root = dir; files = list; current = first; source = contents; resetHistory(); resetRuntime()
    }
    func open(_ url:URL) {
        let access = url.startAccessingSecurityScopedResource(); defer { if access { url.stopAccessingSecurityScopedResource() } }
        do { try save(); let dir = try Workspace.importCopy(url); try install(dir); message = "Imported working copy" } catch { message = "Import failed: \(error.localizedDescription)" }
    }
    func choose(_ file:URL) {
        do { try save(); let contents = try String(contentsOf:file,encoding:.utf8); current = file; source = contents; resetHistory(); resetRuntime(); message = "Opened \(file.lastPathComponent)" } catch { message = error.localizedDescription }
    }
    func save() throws { if let current { try source.write(to:current,atomically:true,encoding:.utf8) } }
    func resetHistory() { undoStack=[]; redoStack=[]; canUndo=false; canRedo=false; selection=nil }
    func resetRuntime() { runtime=engine.initialState }
    func edit(_ value:String, keepSelection:Bool = false) {
        guard value != source else { return }; undoStack.append(source); if undoStack.count > 100 { undoStack.removeFirst() }; redoStack=[]; source=value; canUndo=true; canRedo=false; if !keepSelection { selection=nil }; resetRuntime(); persist()
    }
    func persist() { do { try save() } catch { message = "Save failed: \(error.localizedDescription)" } }
    func undo() { guard let prev = undoStack.popLast() else { return }; redoStack.append(source); source=prev; selection=nil; canUndo = !undoStack.isEmpty; canRedo=true; resetRuntime(); persist() }
    func redo() { guard let next = redoStack.popLast() else { return }; undoStack.append(source); source=next; selection=nil; canUndo=true; canRedo = !redoStack.isEmpty; resetRuntime(); persist() }
    func apply(_ new:String?) { if let new { edit(new,keepSelection:true) } }
    func tap(_ node:ViewNode) { var values=runtime; message=engine.simulate(node,state:&values); runtime=values }
    func archive() throws -> ArchiveDocument { try save(); guard let root else { throw CocoaError(.fileNoSuchFile) }; return ArchiveDocument(data:try Workspace.zip(root)) }
}
struct ArchiveDocument: FileDocument {
    static var readableContentTypes:[UTType] { [.zip] }
    var data:Data
    init(data:Data) { self.data=data }
    init(configuration:ReadConfiguration) throws { data=configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration:WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents:data) }
}
