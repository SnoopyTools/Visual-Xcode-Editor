import Foundation

struct SourceToken: Equatable {
    let text: String
    let start: Int
    let end: Int
}

struct ViewNode: Identifiable, Equatable {
    var id: Int { start }
    let kind: String
    let start: Int
    var end: Int
    var label: String = ""
    var labelRange: Range<Int>? = nil
    var binding: String? = nil
    var children: [ViewNode] = []
    var action: Range<Int>? = nil
    var modifiers: [String: String] = [:]
    var contentRange: Range<Int>? = nil
    var all: [ViewNode] { [self] + children.flatMap(\.all) }
}

struct SourceEngine {
    static let kinds: Set<String> = ["VStack", "HStack", "ZStack", "Group", "ScrollView", "Form", "Section", "List", "NavigationStack", "NavigationView", "Text", "Button", "Toggle", "TextField", "SecureField", "Slider", "Image", "Spacer", "Divider", "NavigationLink", "Color", "Label", "ProgressView"]
    let source: String
    let chars: [Character]
    let tokens: [SourceToken]
    init(_ source: String) {
        self.source = source; chars = Array(source); tokens = Self.lex(Array(source))
    }
    static func lex(_ a: [Character]) -> [SourceToken] {
        var i = 0; var out: [SourceToken] = []
        func has(_ c: Character, _ at: Int) -> Bool { at < a.count && a[at] == c }
        while i < a.count {
            let start = i; let c = a[i]
            if c.isWhitespace { i += 1; continue }
            if c == "/" && has("/", i+1) { while i < a.count && a[i] != "\n" { i += 1 }; continue }
            if c == "/" && has("*", i+1) {
                i += 2; var depth = 1
                while i < a.count && depth > 0 {
                    if has("/", i) && has("*", i+1) { depth += 1; i += 2 }
                    else if has("*", i) && has("/", i+1) { depth -= 1; i += 2 }
                    else { i += 1 }
                }; continue
            }
            if c == "\"" {
                if has("\"",i+1) && has("\"",i+2) {
                    i += 3; while i < a.count && !(has("\"",i) && has("\"",i+1) && has("\"",i+2)) { i += 1 }; i = min(i+3,a.count)
                } else {
                    i += 1; while i < a.count { if a[i] == "\\" { i = min(i+2,a.count) } else if a[i] == "\"" { i += 1; break } else { i += 1 } }
                }
            } else if c.isLetter || c.isNumber || c == "_" || c == "$" {
                i += 1; while i < a.count && (a[i].isLetter || a[i].isNumber || a[i] == "_" || a[i] == "$") { i += 1 }
            } else { i += 1 }
            out.append(.init(text: String(a[start..<i]), start: start, end: i))
        }; return out
    }
    func slice(_ range: Range<Int>) -> String { String(chars[range]) }
    func match(_ i: Int, _ left: String, _ right: String) -> Int? {
        guard i < tokens.count, tokens[i].text == left else { return nil }; var d = 0
        for j in i..<tokens.count { if tokens[j].text == left { d += 1 }; if tokens[j].text == right { d -= 1; if d == 0 { return j } } }; return nil
    }
    func text(_ i: Int) -> String { i < tokens.count ? tokens[i].text : "" }
    static func unquote(_ s: String) -> String { guard s.hasPrefix("\""), s.hasSuffix("\""), s.count >= 2 else { return s }; return String(s.dropFirst().dropLast()).replacingOccurrences(of: "\\\"", with: "\"").replacingOccurrences(of: "\\n", with: "\n") }
    static func quoted(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"").replacingOccurrences(of: "\n", with: "\\n") + "\"" }
    var roots: [ViewNode] {
        var result: [ViewNode] = []; var i = 0
        while i < tokens.count {
            if text(i) == "var", text(i+1) == "body" {
                var j = i+2; while j < tokens.count && text(j) != "{" && text(j) != "=" { j += 1 }
                if let end = match(j,"{","}") { result += nodes(j+1,end); i = end+1; continue }
            }; i += 1
        }; return result
    }
    func nodes(_ from: Int, _ to: Int) -> [ViewNode] {
        var out: [ViewNode] = []; var i = from
        while i < to {
            if Self.kinds.contains(text(i)), (text(i+1) == "(" || text(i+1) == "{") , let (node,next) = parse(i,to) { out.append(node); i = next }
            else if text(i) == "if" || text(i) == "ForEach" || text(i) == "switch" { // Do not render both branches as if unconditional.
                let start = i; var j = i+1
                while j < to && text(j) != "{" { j += 1 }
                if let e = match(j,"{","}"), e < to {
                    var end = e; if text(e+1) == "else", let e2 = match(e+2,"{","}"), e2 < to { end = e2 }
                    out.append(.init(kind:"Unsupported",start:tokens[start].start,end:tokens[end].end,label:text(start)+" (not simulated)")); i = end+1
                } else { i += 1 }
            } else if text(i+1) == "(" || text(i+1) == "{" {
                let open = i+1; let left = text(open); let right = left == "(" ? ")" : "}"
                if var end = match(open,left,right), end < to {
                    if text(end+1) == "{", let e = match(end+1,"{","}"), e < to { end = e }
                    out.append(.init(kind:"Unsupported",start:tokens[i].start,end:tokens[end].end,label:text(i))); i = end+1
                } else { i += 1 }
            } else { i += 1 }
        }; return out
    }
    func parse(_ i: Int, _ limit: Int) -> (ViewNode,Int)? {
        var n = ViewNode(kind:text(i),start:tokens[i].start,end:tokens[i].end); var j = i+1
        if text(j) == "(" {
            guard let e = match(j,"(",")"), e < limit else { return nil }
            for k in (j+1)..<e {
                let t = tokens[k]
                if n.labelRange == nil && t.text.hasPrefix("\"") { n.label = Self.unquote(t.text); n.labelRange = t.start..<t.end }
                if n.binding == nil && t.text.hasPrefix("$") { n.binding = String(t.text.dropFirst()) }
            }
            if n.labelRange == nil && j+1 < e && n.kind == "Text" { n.label = slice(tokens[j+1].start..<tokens[e-1].end) }
            n.end = tokens[e].end; j = e+1
        }
        if text(j) == "{" {
            guard let e = match(j,"{","}"), e < limit else { return nil }
            let range = tokens[j].end..<tokens[e].start
            if n.kind == "Button" { n.action = range } else { n.children = nodes(j+1,e); n.contentRange = range }
            n.end = tokens[e].end; j = e+1
        }
        // Include chained modifiers in the node's source span; preview only understands a few.
        while j+2 < limit && text(j) == "." && text(j+2) == "(" {
            guard let e = match(j+2,"(",")"), e < limit else { break }
            n.modifiers[text(j+1)] = slice(tokens[j+2].end..<tokens[e].start)
            n.end = tokens[e].end; j = e+1
        }; return (n,j)
    }
    func replacing(_ range: Range<Int>, with value: String) -> String { var a = chars; a.replaceSubrange(range, with: Array(value)); return String(a) }
    func rename(_ n: ViewNode, _ title: String) -> String? { n.labelRange.map { replacing($0, with: Self.quoted(title)) } }
    func remove(_ n: ViewNode) -> String { replacing(n.start..<n.end, with: "") }
    func add(_ code: String, to n: ViewNode) -> String? { guard let range = n.contentRange else { return nil }; return replacing(range.upperBound..<range.upperBound, with: "\n            " + code + "\n        ") }
    func disableAction(_ n: ViewNode) -> String? { guard let r = n.action else { return nil }; return replacing(r, with: "\n            // Disabled by Visual Editor\n" + slice(r).split(separator:"\n",omittingEmptySubsequences:false).map { "            // " + $0 }.joined(separator:"\n") + "\n        ") }
    func duplicate(_ n: ViewNode) -> String { replacing(n.end..<n.end, with: "\n            " + slice(n.start..<n.end)) }
    func siblings(of n:ViewNode, in nodes:[ViewNode]) -> [ViewNode]? {
        if nodes.contains(where:{$0.id == n.id}) { return nodes }
        for parent in nodes { if let result = siblings(of:n,in:parent.children) { return result } }; return nil
    }
    func move(_ n:ViewNode, by delta:Int) -> String? {
        guard let siblings = siblings(of:n,in:roots), let i = siblings.firstIndex(where:{$0.id == n.id}), siblings.indices.contains(i+delta), abs(delta) == 1 else { return nil }
        let other = siblings[i+delta]; guard other.kind != "Unsupported" else { return nil }
        let a = n.start < other.start ? n : other; let b = n.start < other.start ? other : n
        let gap = slice(a.end..<b.start); guard gap.allSatisfy({$0.isWhitespace || $0 == ";"}) else { return nil }
        return replacing(a.start..<b.end,with:slice(b.start..<b.end)+gap+slice(a.start..<a.end))
    }
    func simpleActionLines(_ n:ViewNode) -> [Range<Int>] {
        guard let r = n.action else { return [] }; var lines:[Range<Int>] = []; var start = r.lowerBound
        for i in r.lowerBound...r.upperBound {
            if i == r.upperBound || chars[i] == "\n" {
                let raw = slice(start..<i); let t = raw.trimmingCharacters(in:.whitespaces)
                if !t.isEmpty && !t.hasPrefix("//") && !t.contains("{") && !t.contains("}") && !t.hasPrefix("/*") && !t.contains(";") && !t.contains("\"\"\"") { lines.append(start..<i) }
                start = i+1
            }
        }; return lines
    }
    func disableLine(_ range:Range<Int>, in n:ViewNode) -> String? {
        guard simpleActionLines(n).contains(range) else { return nil }; return replacing(range,with:"// " + slice(range) + (range.upperBound == n.action?.upperBound ? "\n" : ""))
    }
    func appendModifier(_ n: ViewNode, _ modifier: String) -> String { replacing(n.end..<n.end, with: modifier) }
    var initialState: [String:String] {
        var result: [String:String] = [:]
        for i in tokens.indices where text(i) == "@" && text(i+1) == "State" {
            var j = i+2; if text(j) == "private" { j += 1 }; guard text(j) == "var", j+1 < tokens.count else { continue }; let name = text(j+1); j += 2
            if text(j) == ":" { j += 2 }; guard text(j) == "=", j+1 < tokens.count else { continue }
            let value = text(j+1); if value.hasPrefix("\"") || value == "true" || value == "false" || Double(value) != nil { result[name] = Self.unquote(value) }
        }; return result
    }
    func simulate(_ n: ViewNode, state: inout [String:String]) -> String {
        guard let range = n.action else { return "No supported action body" }; let ts = Self.lex(Array(slice(range))).map(\.text); var i = 0; var count = 0; var skipped = 0
        while i < ts.count {
            if ts[i] == ";" { i += 1; continue }
            let name = ts[i]; guard state[name] != nil else { skipped += 1; break }
            if i+4 < ts.count, Array(ts[(i+1)...(i+4)]) == [".","toggle","(",")"], let v = state[name], v == "true" || v == "false" { state[name] = v == "true" ? "false" : "true"; i += 5; count += 1 }
            else if i+2 < ts.count, ts[i+1] == "=", ts[i+2].hasPrefix("\"") || ts[i+2] == "true" || ts[i+2] == "false" || Double(ts[i+2]) != nil {
                if i+3 < ts.count && ["+","-","*","/",".","?","&","|"].contains(ts[i+3]) { skipped += 1; break }
                state[name] = Self.unquote(ts[i+2]); i += 3; count += 1
            } else if i+3 < ts.count, ["+","-"].contains(ts[i+1]), ts[i+2] == "=", let a = Double(state[name] ?? ""), let b = Double(ts[i+3]) {
                let v = ts[i+1] == "+" ? a+b : a-b; state[name] = v.rounded() == v && abs(v) < Double(Int.max) ? String(Int(v)) : String(v); i += 4; count += 1
            } else { skipped += 1; break }
        }; return skipped > 0 ? "Simulated \(count) operation(s); stopped at unsupported code." : "Simulated \(count) operation(s)."
    }
    func display(_ n: ViewNode, state: [String:String]) -> String {
        var s = n.label; if n.labelRange == nil, let v = state[s] { return v }
        for (key,value) in state { s = s.replacingOccurrences(of: "\\("+key+")", with:value) }; return s
    }
}
