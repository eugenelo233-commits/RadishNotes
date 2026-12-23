import AppKit
import SwiftUI

extension NoteCategory {
    var tint:NSColor {
        switch self {
        case .work:return NSColor(hex:0x365C83)
        case .study:return NSColor(hex:0x286453)
        case .life:return NSColor(hex:0x9F4E2D)
        case .unfiled:return .secondaryLabelColor
        }
    }
    // A label printed on the stock. It never becomes a pointer target.
    func drawTab(on rect:CGRect,car:Bool,pinned:Bool) {
        guard self != .unfiled else{return}
        let tab=CGRect(x:car ? rect.maxX-48:(pinned ? 60:33),y:car ? 5:4,width:35,height:17)
        let outline=Surface.round(tab,4)
        Surface.cast(outline,color:.black.opacity(0.22),blur:1.4,dx:0.4,dy:0.8,fill:tint)
        Surface.linear(outline,[tint.mix(.white,0.13),tint,tint.mix(.black,0.09)])
        Surface.line(Surface.round(tab.insetBy(dx:0.8,dy:0.8),3),.white.opacity(0.32),0.65)
        let attrs:[NSAttributedString.Key:Any]=[.font:NSFont.systemFont(ofSize:10.4,weight:.semibold),.foregroundColor:NSColor(hex:0xFFF6DC)]
        let size=(title as NSString).size(withAttributes:attrs)
        (title as NSString).draw(at:CGPoint(x:round(tab.midX-size.width/2),y:round(tab.midY-size.height/2)),withAttributes:attrs)
    }
}

struct CategoryFilter:View {
    @Binding var selection:NoteCategory?
    var body:some View {
        Picker("分类",selection:$selection) {
            Text("全部").tag(nil as NoteCategory?)
            ForEach(NoteCategory.allCases,id:\.self) {c in Text(c.title).tag(Optional(c))}
        }.pickerStyle(.segmented).labelsHidden().accessibilityLabel("按分类筛选")
    }
}

struct CategoryMenu:View {
    let note:Note
    let store:NoteStore
    @Environment(\.colorScheme) private var scheme
    var body:some View {
        let current=note.category
        let empty=current == .unfiled
        let swatch=empty ? Color.secondary:Color(nsColor:current.tint)
        Menu {
            Picker("分类",selection:Binding(get:{current},set:{ value in
                store.categorize(note.id,as:value)
            })) {
                ForEach(NoteCategory.allCases,id:\.self) { c in Label(c.title,systemImage:c.symbol).tag(c) }
            }.pickerStyle(.inline)
        } label:{
            HStack(spacing:4) {
                Image(systemName:empty ? "tag":current.symbol)
                Text(empty ? "分类":current.title)
            }
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).controlSize(.small).fixedSize()
        .padding(.horizontal,8).frame(minWidth:62,minHeight:24)
        .background(swatch.opacity(empty ? 0.11:scheme == .dark ? 0.53:0.12),in:Capsule())
        .overlay(Capsule().strokeBorder(swatch.opacity(0.26),lineWidth:0.6).allowsHitTesting(false))
        .accessibilityLabel("更改分类，当前"+current.title).help("更改这张便签的分类")
    }
}

extension NoteWindowController {
    func categoryMenu()->NSMenuItem {
        let value=note.category
        let parent=NSMenuItem(title:value == .unfiled ? "分类":"分类 · "+value.title,action:nil,keyEquivalent:"")
        parent.image=NSImage(systemSymbolName:"tag",accessibilityDescription:nil)
        let menu=NSMenu()
        for c in NoteCategory.allCases {
            if c == .unfiled {menu.addItem(.separator())}
            let item=NSMenuItem(title:c.title,action:#selector(pickCategory(_:)),keyEquivalent:"")
            item.target=self;item.representedObject=c.rawValue
            item.image=NSImage(systemSymbolName:c.symbol,accessibilityDescription:nil)
            item.state=value==c ? .on:.off
            menu.addItem(item)
        }
        parent.submenu=menu
        return parent
    }
    @objc func pickCategory(_ sender:NSMenuItem) {
        guard let raw=sender.representedObject as? String,let c=NoteCategory(rawValue:raw) else{return}
        app.store.categorize(id,as:c)
    }
    func addNoteCommands(to menu:NSMenu) {
        menu.insertItem(appItemAbandon(),at:0)
        menu.insertItem(categoryMenu(),at:0)
        menu.insertItem(taskMenu(),at:0)
    }
}
