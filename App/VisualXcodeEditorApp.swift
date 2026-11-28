import SwiftUI
import UniformTypeIdentifiers

@main struct VisualXcodeEditorApp: App {
    var body: some Scene { WindowGroup { EditorScreen() } }
}

struct EditorScreen: View {
    @StateObject private var model = EditorModel()
    @State private var mode = "Design"
    @State private var importing = false
    @State private var exporting = false
    @State private var showFiles = false
    @State private var archive = ArchiveDocument(data:Data())
    @State private var confirmSample = false
    @State private var newTitle = ""
    @State private var newComponent = "Button"
    private let templates = ["Button":"Button(\"New button\") { }", "Text":"Text(\"New text\")", "Toggle":"Toggle(\"New switch\", isOn: .constant(false))", "TextField":"TextField(\"Placeholder\", text: .constant(\"\"))", "Image":"Image(systemName: \"star\")", "VStack":"VStack {\n                Text(\"New section\")\n            }", "HStack":"HStack {\n                Text(\"Left\")\n                Text(\"Right\")\n            }", "Divider":"Divider()", "Spacer":"Spacer()"]
    var body: some View {
        NavigationStack {
            VStack(spacing:0) {
                Picker("Mode",selection:$mode) { ForEach(["Design","Source","Run"],id:\.self) { Text($0) } }.pickerStyle(.segmented).padding(10)
                    .onChange(of:mode) { _ in if mode == "Run" { model.resetRuntime(); model.message="Simulation — no imported code executes" } }
                Divider()
                if mode == "Source" { sourceEditor }
                else if mode == "Run" { preview }
                else { ScrollView { VStack(alignment:.leading,spacing:16) { previewContent; hierarchy; inspector }.padding() } }
                Divider()
                HStack { Image(systemName:"info.circle"); Text(model.message).font(.caption); Spacer() }.padding(8).background(.thinMaterial)
            }
            .navigationTitle("Visual Xcode").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.navigationBarLeading) { Button { showFiles=true } label:{ Image(systemName:"folder") }.accessibilityLabel("Project files") }
                ToolbarItemGroup(placement:.navigationBarTrailing) {
                    Button { model.undo() } label:{ Image(systemName:"arrow.uturn.backward") }.disabled(!model.canUndo)
                    Button { model.redo() } label:{ Image(systemName:"arrow.uturn.forward") }.disabled(!model.canRedo)
                    Menu { Button("Import Swift file or folder",systemImage:"folder.badge.plus") { importing=true }; Button("Export working copy ZIP",systemImage:"square.and.arrow.up") { do { archive=try model.archive(); exporting=true } catch { model.message=error.localizedDescription } }; Button("Open sample",systemImage:"doc.text") { confirmSample=true }; Button("Reset preview state",systemImage:"arrow.clockwise") { model.resetRuntime() } } label:{ Image(systemName:"ellipsis.circle") }
                }
            }
            .fileImporter(isPresented:$importing,allowedContentTypes:[.folder,.swiftSource,.sourceCode]) { result in switch result { case .success(let url): model.open(url); case .failure(let error): model.message=error.localizedDescription } }
            .fileExporter(isPresented:$exporting,document:archive,contentType:.zip,defaultFilename:"Edited-Xcode-Project") { result in switch result { case .success: model.message="ZIP exported"; case .failure(let e): model.message=e.localizedDescription } }
            .sheet(isPresented:$showFiles) { NavigationStack { List(model.files,id:\.self) { file in Button { model.choose(file); showFiles=false } label:{ VStack(alignment:.leading) { Text(file.lastPathComponent); if let root=model.root { Text(Workspace.relative(file,root)).font(.caption).foregroundStyle(.secondary) } } } }.navigationTitle("Project files").toolbar { ToolbarItem(placement:.cancellationAction) { Button("Done") { showFiles=false } } } } }
            .confirmationDialog("Open sample instead of current workspace? Export first to keep your edits.",isPresented:$confirmSample,titleVisibility:.visible) { Button("Open sample",role:.destructive) { model.sample() } }
            .onChange(of:model.selection) { _ in newTitle=model.selected?.label ?? "" }
        }
    }
    private var sourceEditor:some View {
        VStack(alignment:.leading,spacing:4) {
            Text(model.current?.lastPathComponent ?? "Source").font(.caption).foregroundStyle(.secondary).padding(.horizontal)
            TextEditor(text:Binding(get:{model.source},set:{model.edit($0)})).font(.system(.body,design:.monospaced)).autocorrectionDisabled().textInputAutocapitalization(.never).padding(4)
        }.padding(.top,8)
    }
    private var preview:some View { ScrollView { previewContent.padding() } }
    private var previewContent:some View {
        VStack(alignment:.leading,spacing:8) {
            HStack { Label(mode == "Run" ? "Interactive simulation" : "Visual preview",systemImage:"iphone").font(.headline); Spacer(); Text("Approximate").font(.caption).foregroundStyle(.secondary) }
            VStack(spacing:12) {
                if model.engine.roots.isEmpty { Text("No supported SwiftUI body found. Open another Swift file or use Source mode.").foregroundStyle(.secondary).padding() }
                ForEach(model.engine.roots) { node in PreviewNode(node:node,model:model,run:mode == "Run") }
            }.frame(maxWidth:.infinity,minHeight:200).padding(12).background(Color(uiColor:.systemBackground)).clipShape(RoundedRectangle(cornerRadius:16)).overlay(RoundedRectangle(cornerRadius:16).strokeBorder(Color.secondary.opacity(0.3)))
        }
    }
    private var hierarchy:some View {
        VStack(alignment:.leading,spacing:5) { Text("View hierarchy").font(.headline); ForEach(model.engine.roots) { node in TreeRow(node:node,model:model,depth:0) } }
    }
    @ViewBuilder private var inspector:some View {
        if let n=model.selected {
            VStack(alignment:.leading,spacing:10) {
                Text("Inspector · \(n.kind)").font(.headline)
                if n.kind == "Unsupported" { Text("Unsupported syntax — edit in Source mode.").font(.caption).foregroundStyle(.secondary) }
                else {
                    if n.labelRange != nil { TextField("Title",text:$newTitle).textFieldStyle(.roundedBorder); Button("Apply title") { model.apply(model.engine.rename(n,newTitle)) } }
                    if n.contentRange != nil { Picker("Component",selection:$newComponent) { ForEach(templates.keys.sorted(),id:\.self) { Text($0) } }; Button("Add component") { model.apply(model.engine.add(templates[newComponent] ?? "Text(\"New\")",to:n)) } }
                    if n.kind == "Text" { HStack { Button("Bold") { model.apply(model.engine.appendModifier(n,".bold()")) }; Button("Title font") { model.apply(model.engine.appendModifier(n,".font(.title)")) } } }
                    if n.action != nil { Button("Disable button action") { model.apply(model.engine.disableAction(n)); model.message="Action commented out; Undo restores it" } }
                    if n.action != nil {
                        ForEach(model.engine.simpleActionLines(n),id:\.lowerBound) { range in
                            HStack { Text(model.engine.slice(range).trimmingCharacters(in:.whitespaces)).font(.system(.caption,design:.monospaced)); Spacer(); Button("Disable") { model.apply(model.engine.disableLine(range,in:n)) }.font(.caption) }
                        }
                    }
                    HStack {
                        Button("Duplicate") { model.edit(model.engine.duplicate(n)) }
                        Button("Move up") { if let s=model.engine.move(n,by:-1) { model.edit(s) } }.disabled(model.engine.move(n,by:-1) == nil)
                        Button("Move down") { if let s=model.engine.move(n,by:1) { model.edit(s) } }.disabled(model.engine.move(n,by:1) == nil)
                    }.font(.subheadline)
                    Button("Remove view",role:.destructive) { model.edit(model.engine.remove(n)) }
                }
                Text("Corresponding source").font(.caption).foregroundStyle(.secondary)
                Text(model.engine.slice(n.start..<n.end)).font(.system(.caption,design:.monospaced)).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading).padding(8).background(.quaternary).clipShape(RoundedRectangle(cornerRadius:8))
                Button("Edit source") { mode="Source" }
            }.padding(12).background(Color(uiColor:.secondarySystemBackground)).clipShape(RoundedRectangle(cornerRadius:12))
        } else { Text("Select a view in the preview or hierarchy to edit it.").font(.callout).foregroundStyle(.secondary) }
    }
}
struct TreeRow:View {
    let node:ViewNode; @ObservedObject var model:EditorModel; let depth:Int
    var body:some View {
        VStack(alignment:.leading,spacing:3) {
            Button { model.selection=node.id } label:{ HStack { Image(systemName:node.children.isEmpty ? "square" : "square.stack"); Text(node.kind).fontWeight(.medium); if !node.label.isEmpty { Text(node.label).lineLimit(1).foregroundStyle(.secondary) }; Spacer() }.font(.subheadline).padding(6).padding(.leading,CGFloat(depth)*12).background(model.selection == node.id ? Color.accentColor.opacity(0.15) : Color.clear).clipShape(RoundedRectangle(cornerRadius:6)) }.buttonStyle(.plain)
            ForEach(node.children) { child in TreeRow(node:child,model:model,depth:depth+1) }
        }
    }
}
struct PreviewNode:View {
    let node:ViewNode; @ObservedObject var model:EditorModel; let run:Bool
    var title:String { model.engine.display(node,state:model.runtime) }
    var body:some View {
        content
            .padding(node.modifiers["padding"] != nil ? 12 : 2)
            .overlay(RoundedRectangle(cornerRadius:5).strokeBorder(!run && model.selection == node.id ? Color.accentColor : .clear,lineWidth:2))
            .contentShape(Rectangle())
            .simultaneousGesture(TapGesture().onEnded { if !run { model.selection=node.id } })
    }
    private func children() -> some View { ForEach(node.children) { child in PreviewNode(node:child,model:model,run:run) } }
    @ViewBuilder private var content:some View {
        switch node.kind {
        case "HStack": HStack { children() }
        case "ZStack": ZStack { children() }
        case "VStack","Group","ScrollView","Form","Section","List","NavigationStack","NavigationView": VStack(alignment:.center,spacing:10) { children() }
        case "Text","Label": Text(title).font(node.modifiers["font"]?.contains(".title") == true ? .title : .body).fontWeight(node.modifiers["bold"] != nil ? .bold : .regular)
        case "Button": Button(title.isEmpty ? "Button" : title) { if run { model.tap(node) } else { model.selection=node.id } }.buttonStyle(.borderedProminent)
        case "Toggle": Toggle(title,isOn:Binding(get:{node.binding.flatMap{model.runtime[$0]} == "true"},set:{ v in if run,let key=node.binding,model.runtime[key] != nil { model.runtime[key]=v ? "true":"false" } })).disabled(!run || node.binding == nil)
        case "TextField","SecureField": TextField(title,text:Binding(get:{node.binding.flatMap{model.runtime[$0]} ?? ""},set:{ v in if run,let key=node.binding,model.runtime[key] != nil { model.runtime[key]=v } })).textFieldStyle(.roundedBorder).disabled(!run || node.binding == nil)
        case "Slider": Slider(value:Binding(get:{Double(node.binding.flatMap{model.runtime[$0]} ?? "0") ?? 0},set:{v in if run,let key=node.binding,model.runtime[key] != nil { model.runtime[key]=String(v) } }),in:0...1).disabled(!run || node.binding == nil)
        case "Image": if model.engine.slice(node.start..<node.end).contains("systemName:") { Image(systemName:title).font(.title) } else { Label(title.isEmpty ? "Image" : title,systemImage:"photo").foregroundStyle(.secondary) }
        case "Divider": Divider()
        case "Spacer": Spacer(minLength:16)
        case "ProgressView": ProgressView()
        case "NavigationLink": Label(title.isEmpty ? "Navigation link" : title,systemImage:"chevron.right").foregroundStyle(.secondary)
        default: Label("Unsupported: \(node.label.isEmpty ? node.kind : node.label)",systemImage:"exclamationmark.triangle").font(.caption).foregroundStyle(.secondary)
        }
    }
}
