import AppKit
import SwiftUI

struct DesktopIndex:View {
    @ObservedObject var store:NoteStore
    let reveal:(UUID)->Void
    let dismiss:()->Void
    @State private var hover:UUID?
    @SwiftUI.FocusState private var searching:Bool
    @State private var query=""
    @State private var selectedCategory:NoteCategory?
    private var matches:[Note] {
        store.notes.reversed().filter { !$0.archived && NoteCategory.matches($0,category:selectedCategory,search:query) }
    }
    var body:some View {
        VStack(spacing:0) {
            HStack {
                Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                TextField("查找便签内容",text:$query).textFieldStyle(.plain).focused($searching)
                    .onSubmit {if let first=matches.first {reveal(first.id)}}
            }.padding(10).background(.quaternary,in:RoundedRectangle(cornerRadius:8)).padding(12)
            CategoryFilter(selection:$selectedCategory).padding(.horizontal,12).padding(.bottom,10)
            Divider()
            if matches.isEmpty {
                Text(!query.isEmpty ? "没有找到这段文字":selectedCategory != nil ? "这个分类里还没有便签":"桌面上还没有便签").foregroundStyle(.secondary).frame(maxWidth:.infinity,maxHeight:.infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing:0) {
                        ForEach(matches) { n in
                            let lines=n.text.split(whereSeparator:{$0.isNewline})
                            HStack(spacing:8) {
                              Button {reveal(n.id)} label:{
                                HStack(spacing:12) {
                                    RoundedRectangle(cornerRadius:3).fill(Color(nsColor:(Paper(rawValue:n.color) ?? .cream).color))
                                        .frame(width:21,height:25).overlay(RoundedRectangle(cornerRadius:3).stroke(.primary.opacity(0.12)))
                                    VStack(alignment:.leading,spacing:3) {
                                        Text(lines.first.map(String.init) ?? "空白便签").lineLimit(1)
                                        if lines.count>1 {Text(String(lines[1])).font(.caption).foregroundStyle(.secondary).lineLimit(1)}
                                    }
                                    Spacer()
                                    if n.completed {Image(systemName:"checkmark.circle").accessibilityLabel("已完成")}
                                    if n.pinned {Image(systemName:"pin").accessibilityLabel("已置顶")}
                                }.frame(minHeight:47).contentShape(Rectangle())
                              }.buttonStyle(.plain).help("前往这张便签")
                              CategoryMenu(note:n,store:store)
                            }.padding(.horizontal,12).background(hover==n.id ? Color.accentColor.opacity(0.10):.clear,in:RoundedRectangle(cornerRadius:6))
                                .onHover{inside in if inside {hover=n.id} else if hover==n.id {hover=nil}}
                            Divider().padding(.leading,45)
                        }
                    }.padding(.horizontal,6)
                }
            }
        }.background(Color(nsColor:.windowBackgroundColor)).onAppear{searching=true}.onExitCommand(perform:dismiss)
    }
}

extension AppDelegate {
    @objc func openDesktopIndex() {
        guard let last=recentDesktopNoteID else{return}
        guard controllers.count>1 else {revealDesktopNote(last);return}
        let screen=NSScreen.screens.first{$0.frame.contains(NSEvent.mouseLocation)} ?? NSScreen.main
        let view=DesktopIndex(store:store,reveal:{[weak self] id in self?.revealDesktopNote(id)},dismiss:{[weak self] in self?.inspectorWindows["desktopIndex"]?.orderOut(nil)})
        inspector("desktopIndex",title:"桌面便签",view:view,width:404,height:min(512,CGFloat(controllers.count)*50+103))
        if let w=inspectorWindows["desktopIndex"],let area=screen?.visibleFrame {
            w.collectionBehavior=[.moveToActiveSpace,.fullScreenAuxiliary]
            w.setFrameOrigin(CGPoint(x:area.midX-w.frame.width/2,y:area.midY-w.frame.height/2))
        }
    }
    func revealDesktopNote(_ id:UUID) {
        guard let c=controllers[id] else{return}
        inspectorWindows["desktopIndex"]?.orderOut(nil)
        physics.stop()
        if hidden {toggleVisibility()}
        c.show(focus:true)
        guard let layer=c.paper.layer else{return}
        let ring=CAShapeLayer()
        ring.path=CGPath(roundedRect:c.paper.paperRect.insetBy(dx:2,dy:2),cornerWidth:4,cornerHeight:4,transform:nil)
        ring.strokeColor=NSColor(hex:0x986144).cgColor;ring.fillColor=nil;ring.lineWidth=2
        layer.addSublayer(ring)
        if !PaperDesign.reduceMotion {
            let fade=CABasicAnimation(keyPath:"opacity");fade.fromValue=1;fade.toValue=0.12;fade.duration=0.9;fade.fillMode = .forwards;fade.isRemovedOnCompletion=false;ring.add(fade,forKey:"locate")
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+0.9){ring.removeFromSuperlayer()}
    }
}
