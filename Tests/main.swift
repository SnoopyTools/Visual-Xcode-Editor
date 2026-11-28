import Foundation
func check(_ condition: @autoclosure () -> Bool,_ label:String) { if !condition() { fatalError(label) }; print("PASS: \(label)") }
let engine=SourceEngine(Workspace.sample)
let root=engine.roots[0]; let all=root.all
check(root.kind == "VStack", "root stack")
check(all.filter{$0.kind == "Button"}.count == 2,"two buttons")
let button=all.first{$0.kind == "Button"}!
var state=engine.initialState
check(state == ["count":"0","enabled":"false","name":"Guest"],"state extraction")
check(engine.simulate(button,state:&state) == "Simulated 1 operation(s).","button action")
check(state["count"] == "1","counter updated")
check(engine.display(all.first{$0.label.contains("Count:")}!,state:state) == "Count: 1","text interpolation")
let renamed=SourceEngine(engine.rename(button,"Press me")!)
check(renamed.roots[0].all.contains{$0.kind == "Button" && $0.label == "Press me"},"rename in source")
let removed=SourceEngine(engine.remove(button))
check(removed.roots[0].all.filter{$0.kind == "Button"}.count == 1,"remove view with modifier")
let added=SourceEngine(engine.add("Text(\"Added\")",to:root)!)
check(added.roots[0].all.contains{$0.label == "Added"},"insert component")
let disabled=SourceEngine(engine.disableAction(button)!)
let disabledButton=disabled.roots[0].all.first{$0.kind == "Button"}!
check(disabled.simulate(disabledButton,state:&state) == "Simulated 0 operation(s)." && state["count"] == "1","disabled action no longer changes state")
check(SourceEngine(engine.duplicate(button)).roots[0].all.filter{$0.kind == "Button"}.count == 3,"duplicate view")
check(SourceEngine(engine.move(button,by:1)!).roots[0].children.filter{$0.kind == "Button"}.first?.label == "Reset","move view")
let line=engine.simpleActionLines(button)[0]
let lineEngine=SourceEngine(engine.disableLine(line,in:button)!)
check(lineEngine.simulate(lineEngine.roots[0].all.first{$0.kind == "Button"}!,state:&state) == "Simulated 0 operation(s).","disable individual line")
let extra=SourceEngine("struct A: View { var body: some View { VStack { if enabled { Text(\"A\") } else { Text(\"B\") }; CustomView(); Text(\"C\") } } }")
check(extra.roots[0].children.map(\.kind) == ["Unsupported","Unsupported","Text"],"unsupported views marked")
let dir=try Workspace.make(); let f=dir.appendingPathComponent("ContentView.swift"); try Workspace.sample.write(to:f,atomically:true,encoding:.utf8)
let copy=try Workspace.importCopy(dir); let copied=Workspace.files(copy)[0]; try "edited".write(to:copied,atomically:true,encoding:.utf8)
check((try! String(contentsOf:f,encoding:.utf8)) == Workspace.sample,"original preserved")
let zip=try Workspace.zip(copy); try zip.write(to:URL(fileURLWithPath:CommandLine.arguments[1]))
check(Workspace.crc32(Data("123456789".utf8)) == 0xcbf43926,"ZIP CRC32")
