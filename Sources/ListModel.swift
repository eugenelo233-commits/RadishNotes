import Foundation

// Lists stay readable plain text. No schema change, hidden document or task database.
enum ListKind: String, CaseIterable {
    case task, bullet, ordered, plain
    var title: String {
        switch self {
        case .task: return "☐  待办清单"
        case .bullet: return "•  圆点列表"
        case .ordered: return "1.  编号列表"
        case .plain: return "普通正文"
        }
    }
    func prefix(_ number: Int = 1) -> String {
        switch self {
        case .task: return "☐ "
        case .bullet: return "• "
        case .ordered: return "\(number). "
        case .plain: return ""
        }
    }
}

struct ListLine {
    let kind: ListKind
    let prefixLength: Int
    let number: Int
    let checked: Bool
    static func parse(_ line: String) -> ListLine? {
        for (prefix, kind, checked) in [("☐ ", ListKind.task, false), ("☑ ", .task, true), ("• ", .bullet, false)] {
            if line.hasPrefix(prefix) { return ListLine(kind:kind, prefixLength:2, number:1, checked:checked) }
        }
        // Limit the marker to ordinary list numbers, never treat decimals as lists.
        let s = line as NSString
        var digits = 0
        while digits < s.length && digits < 6 && (48...57).contains(s.character(at:digits)) { digits += 1 }
        if digits > 0, digits + 2 <= s.length, s.substring(with:NSRange(location:digits,length:2)) == ". ",
           let number = Int(s.substring(to:digits)), number > 0 {
            return ListLine(kind:.ordered,prefixLength:digits+2,number:number,checked:false)
        }
        return nil
    }
}

struct ListEdit {
    let text: String
    let selection: NSRange
}

enum Lists {
    static func shortcutKind(_ raw:String?) -> ListKind {
        guard let raw, let kind = ListKind(rawValue:raw), kind != .plain else { return .bullet }
        return kind
    }
    // Shift+Return explicitly starts the preferred kind; ordinary Return keeps continuing the current kind.
    static func preferredNewline(_ text:String, selection:NSRange, kind:ListKind) -> ListEdit? {
        let s = text as NSString
        guard kind != .plain, valid(selection,in:s) else { return nil }
        let r = lineRange(s,at:selection.location), line = contents(s,range:r)
        let item = ListLine.parse(line)
        let body = (line as NSString).substring(from:item?.prefixLength ?? 0)
        if selection.length == 0 && body.trimmingCharacters(in:.whitespaces).isEmpty {
            // On a blank paragraph or empty item, use that line instead of leaving an extra blank row.
            var number = item?.kind == .ordered ? item!.number : 1
            if kind == .ordered, r.location > 0 {
                let previous = lineRange(s,at:r.location-1)
                if let p = ListLine.parse(contents(s,range:previous)), p.kind == .ordered { number = min(999999,p.number+1) }
            }
            let marker = kind.prefix(number)
            let edit = ListEdit(text:s.replacingCharacters(in:NSRange(location:r.location,length:(line as NSString).length),with:marker),
                                selection:NSRange(location:r.location+marker.utf16.count,length:0))
            return kind == .ordered ? renumber(edit) : edit
        }
        let number = kind == .ordered && item?.kind == .ordered ? min(999999,item!.number+1) : 1
        let inserted = "\n"+kind.prefix(number)
        let edit = ListEdit(text:s.replacingCharacters(in:selection,with:inserted),selection:NSRange(location:selection.location+inserted.utf16.count,length:0))
        return kind == .ordered ? renumber(edit) : edit
    }
    static func itemSize(_ body: Double) -> Double { max(8, body - 3) }
    static func lineRange(_ text: NSString, at position: Int) -> NSRange {
        text.lineRange(for:NSRange(location:min(max(0,position),text.length),length:0))
    }
    static func contents(_ text: NSString, range: NSRange) -> String {
        text.substring(with:range).trimmingCharacters(in:.newlines)
    }
    static func valid(_ selection: NSRange, in text: NSString) -> Bool {
        selection.location != NSNotFound && selection.location >= 0 && selection.length >= 0 && NSMaxRange(selection) <= text.length
    }
    static func convert(_ text: String, selection: NSRange, to kind: ListKind) -> ListEdit? {
        let s = text as NSString
        guard valid(selection,in:s) else { return nil }
        let first = lineRange(s,at:selection.location)
        let last = lineRange(s,at:selection.length == 0 ? selection.location : NSMaxRange(selection)-1)
        let block = NSRange(location:first.location,length:NSMaxRange(last)-first.location)
        let part = s.substring(with:block) as NSString
        var output = "", offset = 0, number = 1, cursor = selection.location
        if kind == .ordered, first.location > 0 {
            let previous = lineRange(s,at:first.location-1)
            if let p = ListLine.parse(contents(s,range:previous)), p.kind == .ordered { number = min(999999,p.number+1) }
        }
        repeat {
            let r = lineRange(part,at:offset)
            let raw = part.substring(with:r)
            let line = contents(part,range:r)
            let old = ListLine.parse(line)
            let oldPrefix = old?.prefixLength ?? 0
            let body = (line as NSString).substring(from:oldPrefix)
            let ending = (raw as NSString).substring(from:(line as NSString).length)
            let keepBlank = block.length > first.length && body.trimmingCharacters(in:.whitespaces).isEmpty
            let prefix = keepBlank ? "" : (kind == .task && old?.kind == .task && old?.checked == true ? "☑ " : kind.prefix(number))
            if selection.length == 0 {
                let inBody = max(0,selection.location-first.location-oldPrefix)
                cursor = first.location + (prefix as NSString).length + min(inBody,(body as NSString).length)
            }
            output += prefix + body + ending
            number = keepBlank ? 1 : min(999999,number+1)
            offset = NSMaxRange(r)
            if r.length == 0 { break }
        } while offset < part.length
        let changed = s.replacingCharacters(in:block,with:output)
        let selected = selection.length == 0 ? NSRange(location:cursor,length:0) : NSRange(location:first.location,length:(output as NSString).length)
        return kind == .ordered ? renumber(ListEdit(text:changed,selection:selected)) : ListEdit(text:changed,selection:selected)
    }
    static func newline(_ text: String, selection: NSRange) -> ListEdit? {
        let s = text as NSString
        guard valid(selection,in:s) else { return nil }
        let r = lineRange(s,at:selection.location), line = contents(s,range:r)
        guard let item = ListLine.parse(line), selection.location >= r.location+item.prefixLength,
              NSMaxRange(selection) <= r.location+(line as NSString).length else { return nil }
        if (line as NSString).substring(from:item.prefixLength).trimmingCharacters(in:.whitespaces).isEmpty {
            let range = NSRange(location:r.location,length:(line as NSString).length)
            return ListEdit(text:s.replacingCharacters(in:range,with:""),selection:NSRange(location:r.location,length:0))
        }
        let prefix = item.kind.prefix(min(999999,item.number+1))
        let inserted = "\n"+prefix
        let edit = ListEdit(text:s.replacingCharacters(in:selection,with:inserted),selection:NSRange(location:selection.location+(inserted as NSString).length,length:0))
        return item.kind == .ordered ? renumber(edit) : edit
    }
    static func backspace(_ text: String, selection: NSRange) -> ListEdit? {
        let s = text as NSString
        guard valid(selection,in:s), selection.length == 0 else { return nil }
        let r = lineRange(s,at:selection.location)
        guard let item = ListLine.parse(contents(s,range:r)), selection.location == r.location+item.prefixLength else { return nil }
        return ListEdit(text:s.replacingCharacters(in:NSRange(location:r.location,length:item.prefixLength),with:""),selection:NSRange(location:r.location,length:0))
    }
    static func toggle(_ text: String, at location: Int, selection: NSRange) -> ListEdit? {
        let s = text as NSString
        guard location >= 0, location < s.length, valid(selection,in:s) else { return nil }
        let r = lineRange(s,at:location)
        guard let item = ListLine.parse(contents(s,range:r)), item.kind == .task else { return nil }
        return ListEdit(text:s.replacingCharacters(in:NSRange(location:r.location,length:1),with:item.checked ? "☐" : "☑"),selection:selection)
    }
    // Renumber adjacent ordered items after structural operations, retaining each block's starting number.
    static func renumber(_ edit: ListEdit) -> ListEdit {
        let s = edit.text as NSString
        var offset = 0, output = "", next: Int?, start = edit.selection.location, end = NSMaxRange(edit.selection)
        while offset < s.length {
            let r = lineRange(s,at:offset), raw = s.substring(with:r)
            if let p = ListLine.parse(contents(s,range:r)), p.kind == .ordered {
                let number = next ?? p.number, marker = ListKind.ordered.prefix(number)
                let delta = (marker as NSString).length-p.prefixLength
                // Map original UTF-16 endpoints through each prefix replacement.
                if r.location < edit.selection.location { start += delta }
                if r.location < NSMaxRange(edit.selection) { end += delta }
                output += marker+(raw as NSString).substring(from:p.prefixLength)
                next = min(999999,number+1)
            } else { output += raw; next = nil }
            offset = NSMaxRange(r)
        }
        return ListEdit(text:output,selection:NSRange(location:max(0,start),length:max(0,end-start)))
    }
}
