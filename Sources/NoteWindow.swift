import AppKit
import QuartzCore
final class PaperWindow: NSWindow {
    override var canBecomeKey: Bool { !DeskDemo.backgroundOnly }
    override var canBecomeMain: Bool { !DeskDemo.backgroundOnly }
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown && event.keyCode == 53, let c = windowController as? NoteWindowController, c.corner.gesture.active { c.corner.cancel(); return }
        super.sendEvent(event)
    }
    override func cancelOperation(_ sender: Any?) {
        if let c = windowController as? NoteWindowController, c.corner.gesture.active { c.corner.cancel() }
        else { super.cancelOperation(sender) }
    }
}
final class PaperTextView: NSTextView {
    var compositionEnded: (() -> Void)?
    private var taskPress: (location:Int, point:NSPoint)?
    private var taskDragged = false
    override func keyDown(with event:NSEvent) {
        let modifiers = event.modifierFlags.intersection([.shift,.control,.option,.command])
        if (event.keyCode == 36 || event.keyCode == 76), modifiers == .shift,
           !hasMarkedText(), isEditable,
           let edit = Lists.preferredNewline(string,selection:selectedRange(),kind:AppPreferences.shiftReturnListKind) {
            performListEdit(edit,name:"换行并开始清单")
            return
        }
        super.keyDown(with:event)
    }
    override func unmarkText() { super.unmarkText(); DispatchQueue.main.async { [weak self] in self?.compositionEnded?() } }
    override func insertText(_ insertString: Any, replacementRange: NSRange) { super.insertText(insertString,replacementRange:replacementRange); if !hasMarkedText() { compositionEnded?() } }
    override func menu(for event:NSEvent)->NSMenu? {
        let m=super.menu(for:event)?.copy() as? NSMenu ?? NSMenu()
        if let c=window?.windowController as? NoteWindowController {c.addNoteCommands(to:m)}
        return m
    }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        (window?.windowController as? NoteWindowController)?.paper.layer?.removeAnimation(forKey:"arrival")
        (window?.windowController as? NoteWindowController)?.app.physics.stop()
        window?.makeKeyAndOrderFront(nil); window?.makeMain()
        if event.clickCount == 1, event.modifierFlags.intersection([.shift,.command,.option,.control]).isEmpty,
           !hasMarkedText(), let index = checkbox(at:convert(event.locationInWindow,from:nil)) {
            window?.makeFirstResponder(self)
            taskPress = (index,convert(event.locationInWindow,from:nil)); taskDragged = false
            return
        }
        super.mouseDown(with: event)
    }
    override func mouseDragged(with event: NSEvent) {
        guard let press = taskPress else { super.mouseDragged(with:event); return }
        let p = convert(event.locationInWindow,from:nil)
        guard hypot(p.x-press.point.x,p.y-press.point.y) > 3 else { return }
        taskDragged = true
        let end = characterIndexForInsertion(at:p)
        setSelectedRange(NSRange(location:min(press.location,end),length:abs(end-press.location)))
    }
    override func mouseUp(with event: NSEvent) {
        guard let press = taskPress else { super.mouseUp(with:event); return }
        taskPress = nil
        if !taskDragged, checkbox(at:convert(event.locationInWindow,from:nil)) == press.location {
            performListEdit(Lists.toggle(string,at:press.location,selection:selectedRange()),name:"勾选待办")
        }
    }
    func checkbox(at point:NSPoint) -> Int? {
        guard let layout = layoutManager, let container = textContainer, !string.isEmpty else { return nil }
        let origin = textContainerOrigin
        let local = NSPoint(x:point.x-origin.x,y:point.y-origin.y)
        let index = layout.characterIndex(for:local,in:container,fractionOfDistanceBetweenInsertionPoints:nil)
        let text = string as NSString
        guard index < text.length else { return nil }
        let range = Lists.lineRange(text,at:index)
        guard let item = ListLine.parse(Lists.contents(text,range:range)), item.kind == .task else { return nil }
        let glyph = layout.glyphRange(forCharacterRange:NSRange(location:range.location,length:1),actualCharacterRange:nil)
        let rect = layout.boundingRect(forGlyphRange:glyph,in:container).insetBy(dx:-2,dy:-2)
        return rect.contains(local) ? range.location : nil
    }
    // Go through NSTextView's editing path: native undo/redo, delegate saves and selection stay intact.
    func performListEdit(_ edit:ListEdit?, name:String) {
        guard !hasMarkedText(), isEditable, let edit else { return }
        if edit.text == string { setSelectedRange(edit.selection); scrollRangeToVisible(edit.selection); return }
        let before = Array(string), after = Array(edit.text)
        var prefix = 0, suffix = 0
        while prefix < min(before.count,after.count), before[prefix] == after[prefix] { prefix += 1 }
        while suffix < min(before.count,after.count)-prefix, before[before.count-1-suffix] == after[after.count-1-suffix] { suffix += 1 }
        let start = String(before.prefix(prefix)).utf16.count
        let length = String(before[prefix..<(before.count-suffix)]).utf16.count
        let replacement = String(after[prefix..<(after.count-suffix)])
        breakUndoCoalescing()
        super.insertText(replacement,replacementRange:NSRange(location:start,length:length))
        setSelectedRange(edit.selection); scrollRangeToVisible(edit.selection)
        undoManager?.setActionName(name); breakUndoCoalescing()
        compositionEnded?()
    }
    override func insertNewline(_ sender:Any?) {
        guard !hasMarkedText(), let edit = Lists.newline(string,selection:selectedRange()) else { super.insertNewline(sender); return }
        performListEdit(edit,name:"继续清单")
    }
    override func deleteBackward(_ sender:Any?) {
        guard !hasMarkedText(), let edit = Lists.backspace(string,selection:selectedRange()) else { super.deleteBackward(sender); return }
        performListEdit(edit,name:"取消清单格式")
    }
}
final class DragEdge: NSView {
    override func menu(for event:NSEvent)->NSMenu? {
        let m=super.menu(for:event)?.copy() as? NSMenu ?? NSMenu()
        if let c=window?.windowController as? NoteWindowController {c.addNoteCommands(to:m)}
        return m
    }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    private var start = NSPoint.zero
    private var original = NSRect.zero
    private var physical=false
    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        let c=window.windowController as? NoteWindowController
        c?.app.physics.stop()
        c?.app.physics.protectedEditor=(NSApp.keyWindow?.windowController as? NoteWindowController)?.id
        window.makeKeyAndOrderFront(nil); window.makeMain()
        start = window.convertPoint(toScreen: event.locationInWindow); original = window.frame
        c?.gestureBusy=true;c?.setLifted(true)
        physical=c?.app.physics.enabled == true
        if physical,let c { c.app.physics.begin(c,time:event.timestamp) }
    }
    override func mouseDragged(with event: NSEvent) {
        guard let window else { return }
        let point = window.convertPoint(toScreen: event.locationInWindow)
        let target=NSPoint(x:original.minX+point.x-start.x,y:original.minY+point.y-start.y)
        if physical,let c=window.windowController as? NoteWindowController,c.app.physics.enabled { c.app.physics.target(target,time:event.timestamp) }
        else { window.setFrameOrigin(target);(window.windowController as? NoteWindowController)?.projectShadow() }
    }
    override func mouseUp(with event: NSEvent) {
        guard let window else { return }
        let owner=window.windowController as? NoteWindowController;owner?.projectShadow(clear:true);owner?.gestureBusy=false;owner?.rememberHome()
        if physical,let c=window.windowController as? NoteWindowController { c.app.physics.release(time:event.timestamp);physical=false;return }
        window.setFrame(ScreenLayout.fit(window.frame, in: ScreenLayout.frames), display: true)
        (window.windowController as? NoteWindowController)?.setLifted(false)
        (window.windowController as? NoteWindowController)?.app.store.flush()
    }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
    override func draw(_ dirtyRect: NSRect) {
        guard !AppPreferences.zodiac,(window?.windowController as? NoteWindowController)?.note.category == .unfiled else {return}
        NSColor.black.withAlphaComponent(0.15).setFill()
        let y = bounds.midY
        for i in -2...2 { NSBezierPath(ovalIn: NSRect(x: bounds.midX + CGFloat(i)*5-0.75, y: y, width: 1.5, height: 1.5)).fill() }
    }
}
final class ResizeGrip: NSView {
    var start: NSPoint = .zero
    var original: NSRect = .zero
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { guard let window else { return }; (window.windowController as? NoteWindowController)?.app.physics.stop(); (window.windowController as? NoteWindowController)?.gestureBusy=true;start = window.convertPoint(toScreen: event.locationInWindow); original = window.frame }
    override func mouseDragged(with event: NSEvent) {
        guard let window else { return }
        let point = window.convertPoint(toScreen: event.locationInWindow)
        let area = NSScreen.screens.max { a,b in
            let x=a.visibleFrame.intersection(original),y=b.visibleFrame.intersection(original)
            return (x.isNull ? 0:x.width*x.height) < (y.isNull ? 0:y.width*y.height)
        }?.visibleFrame ?? original
        let width = min(max(window.minSize.width, original.width + point.x-start.x),max(window.minSize.width,area.maxX-original.minX))
        let height = min(max(window.minSize.height, original.height - (point.y-start.y)),max(window.minSize.height,original.maxY-area.minY))
        let frame = NSRect(x: original.minX, y: original.maxY-height, width: width, height: height)
        window.setFrame(ScreenLayout.fit(frame, in: ScreenLayout.frames,minimum:window.minSize), display: true)
    }
    override func mouseUp(with event: NSEvent) { if let c=window?.windowController as? NoteWindowController {c.gestureBusy=false;c.rememberHome();c.app.store.flush()} }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.24).setStroke()
        for i in 0...2 {
            let p = NSBezierPath(); p.move(to: NSPoint(x: bounds.maxX-4-CGFloat(i)*4, y: 4)); p.line(to: NSPoint(x: bounds.maxX-4, y: 4+CGFloat(i)*4)); p.lineWidth = 1; p.stroke()
        }
    }
}
final class NoteWindowController: NSWindowController, NSWindowDelegate, NSTextViewDelegate {
    let id: UUID
    unowned let app: AppDelegate
    let paper = PaperView()
    let editor = PaperTextView()
    let scroll = NSScrollView()
    let edge = DragEdge()
    let grip = ResizeGrip()
    let done = NSButton()
    let more = NSButton()
    let listButton = NSButton()
    let ribbon=FocusRibbon(frame:.zero)
    let footer = NSTextField(labelWithString: "")
    let deadlineButton = NSButton()
    let corner = TearCorner()
    var styleSignature = ""
    var lastCatState=DeadlineState.none
    private var faceTimer:Timer?
    deinit {faceTimer?.invalidate()}
    var lastTyped = -Double.infinity
    var gestureBusy = false {
        didSet {if gestureBusy && pendingGatherFrame != nil {app.endGatherPreview()}}
    }
    var tearing = false
    static var desktopLevel: NSWindow.Level { NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1) }
    var hovered = false
    var applying = false
    var gathering = false
    var pendingGatherFrame:CGRect?
    var showingGatherPreview = false
    private let editorUndo = UndoManager()
    func windowWillReturnUndoManager(_ window:NSWindow)->UndoManager? {editorUndo}
    var note: Note { app.store.notes.first { $0.id == id } ?? paper.note }
    init(note: Note, app: AppDelegate) {
        self.id = note.id; self.app = app
        let w = PaperWindow(contentRect: ScreenLayout.fit(note.frame, in: ScreenLayout.frames), styleMask: [.borderless, .resizable], backing: .buffered, defer: false)
        super.init(window: w)
        configure(w,title:"萝卜便签 · \(note.text.prefix(24))")
        paper.focusDimmed=app.spotlightID.map{$0 != note.id} ?? false
        paper.appearance = NSAppearance(named: .aqua)
        paper.hoverChanged = { [weak self] value in self?.hovered = value; self?.updateChrome() }
        edge.toolTip = "拖动上沿，摆放纸条"
        paper.addSubview(edge)
        setupButton(done, symbol: "circle", help: "标记完成", action: #selector(toggleDone))
        setupButton(more, symbol: "ellipsis", help: "颜色、比例、置顶与归档", action: #selector(showMore))
        setupButton(listButton, symbol: "list.bullet", help: "清单：待办、圆点、编号", action: #selector(showLists))
        footer.font = .systemFont(ofSize: 9); footer.textColor = NSColor.black.withAlphaComponent(0.38); paper.addSubview(footer)
        editor.isRichText = false; editor.importsGraphics = false; editor.allowsUndo = true
        editor.isAutomaticQuoteSubstitutionEnabled = false; editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticSpellingCorrectionEnabled = false
        editor.drawsBackground = false; editor.textContainerInset = NSSize(width: 0, height: 2)
        editor.isVerticallyResizable = true; editor.isHorizontallyResizable = false
        editor.autoresizingMask = [.width]; editor.textContainer?.widthTracksTextView = true
        editor.textContainer?.lineFragmentPadding = 0
        editor.minSize = .zero; editor.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        editor.font = .systemFont(ofSize:note.fontSize)
        editor.string = note.text; editor.delegate = self
        editor.compositionEnded = { [weak self] in
            guard let self,!self.editor.hasMarkedText() else { return }
            if self.note.text != self.editor.string { self.app.store.update(self.id) { $0.text=self.editor.string } }
            self.applyTextStyle(force:true)
        }
        editor.setAccessibilityLabel("便签正文")
        scroll.documentView = editor; scroll.drawsBackground = false; scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true; scroll.scrollerStyle = .overlay
        paper.addSubview(scroll); paper.addSubview(grip)
        corner.controller = self; paper.addSubview(corner)
        deadlineButton.isBordered = false; deadlineButton.alignment = .left; deadlineButton.target = self; deadlineButton.action = #selector(showDeadline)
        deadlineButton.setAccessibilityLabel("截止与提醒"); paper.addSubview(deadlineButton)
        ribbon.controller=self;paper.addSubview(ribbon)
        grip.toolTip = "拖动右下角，自由调整大小"
        apply(); layout()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    private func configure(_ w:PaperWindow,title:String) {
        w.title=title
        w.acceptsMouseMovedEvents=true
        w.isReleasedWhenClosed = false; w.isOpaque = false; w.backgroundColor = .clear; w.hasShadow = false
        w.minSize = editableMinimum; w.hidesOnDeactivate = false
        w.ignoresMouseEvents=DeskDemo.backgroundOnly
        w.isMovableByWindowBackground = false; w.isMovable = true
        w.animationBehavior = .none; w.delegate = self
        w.contentView = paper; paper.wantsLayer = true
    }
    // Use only when macOS left this particular window in a previous Space.
    // Reattach the actual view tree, including NSTextView, scroll, and clock.
    func rehostForGather() {
        guard let old=window,!old.isKeyWindow,!editor.hasMarkedText(),!gestureBusy,!tearing else{return}
        applying=true;defer{applying=false}
        let frame=pendingGatherFrame ?? old.frame,selection=editor.selectedRanges,offset=scroll.contentView.bounds.origin
        let fresh=PaperWindow(contentRect:frame,styleMask:old.styleMask,backing:.buffered,defer:false)
        old.delegate=nil
        old.orderOut(nil)
        old.contentView=nil
        window=fresh
        configure(fresh,title:old.title)
        updateWindowLevel();applyDesktopBehavior()
        fresh.setFrame(frame,display:true)
        layout()
        if editor.selectedRanges != selection {editor.selectedRanges=selection}
        scroll.contentView.scroll(to:offset)
        scroll.reflectScrolledClipView(scroll.contentView)
        hovered=false;updateChrome()
        old.close()
    }
    func updateWindowLevel() {
        guard let window else{return}
        let desktop=Self.desktopLevel.rawValue + (AppPreferences.defaults.bool(forKey:"widgetFront") ? 1:0)
        window.level=note.pinned ? .floating : (window.isKeyWindow || showingGatherPreview) ? .normal : NSWindow.Level(rawValue:desktop)
    }
    func setupButton(_ b: NSButton, symbol: String, help: String, action: Selector) {
        b.image = NSImage(systemSymbolName: symbol, accessibilityDescription: help)
        b.isBordered = false; b.contentTintColor = NSColor.black.withAlphaComponent(0.55)
        b.target = self; b.action = action; b.toolTip = help; b.setAccessibilityLabel(help); paper.addSubview(b)
    }
    func layout() {
        let size = paper.bounds.size
        let crown:CGFloat=AppPreferences.zodiac ? 28:0
        edge.frame = NSRect(x: 32, y: 0, width: max(30, size.width-94), height: 25+crown)
        done.frame = NSRect(x: 7, y: crown+2, width: 24, height: 21)
        more.frame = NSRect(x: size.width-31, y: crown+2, width: 24, height: 21)
        listButton.frame = NSRect(x:size.width-59,y:crown+2,width:24,height:21)
        edge.needsDisplay=true
        let footCat=paper.catHere && !AppPreferences.zodiac
        let catInset=footCat && paper.focusTone==nil ? max(0, paper.catZone.height-29):0
        let footerEnd=footCat ? paper.catZone.minX-7:size.width-26
        paper.positionCat()
        scroll.frame = NSRect(x: 17, y: 33+crown, width: size.width-36, height: max(26, size.height-70-crown-catInset))
        editor.setFrameSize(NSSize(width: scroll.contentSize.width, height: max(editor.frame.height, scroll.contentSize.height)))
        grip.frame = NSRect(x: size.width-19, y: size.height-19, width: 18, height: 18)
        let isCar=AppPreferences.zodiac
        footer.alignment = isCar ? .center:.left
        footer.font = .systemFont(ofSize:isCar ? 10:9,weight:isCar ? .medium:.regular)
        footer.textColor = isCar ? NSColor(hex:0xF2DDBC) : NSColor.black.withAlphaComponent(0.54)
        let tint=isCar ? NSColor(hex:0xFFF1D4) : NSColor.black.withAlphaComponent(0.55)
        for button in [more,listButton,done] {button.contentTintColor=tint}
        layoutFooter()
        corner.frame = NSRect(x:0,y:size.height-PaperDesign.tearHotspot,width:PaperDesign.tearHotspot,height:PaperDesign.tearHotspot)
        deadlineButton.frame = NSRect(x:39,y:size.height-36,width:max(24,footerEnd-39),height:19)
        if paper.focusTone != nil {positionRibbon()}
    }
    private func layoutFooter() {
        let size=paper.bounds.size
        let car=AppPreferences.zodiac
        let right=paper.catHere && !car ? paper.catZone.minX-6 : size.width-(car ? 38:26)
        let foldEnd = paper.tearProgress>0 && !car ? min(size.width*0.48,size.height*0.60,PaperDesign.restingCurl+paper.tearProgress*70)+8:0
        let left=max(39,foldEnd)
        footer.frame=NSRect(x:left,y:size.height-(car ? 17:19),width:max(28,right-left),height:12)
    }
    func apply() {
        guard let window else { return }
        applying = true; defer { applying = false }
        window.minSize=editableMinimum
        if window.frame.width < editableMinimum.width || window.frame.height < editableMinimum.height {
            window.setFrame(ScreenLayout.fit(window.frame,in:ScreenLayout.frames,minimum:editableMinimum),display:true)
        }
        layout()
        let n = note
        paper.note = n; paper.now = app.now()
        applyTextStyle()
        editor.insertionPointColor = (Ink(rawValue:n.ink) ?? .charcoal).color
        done.image = NSImage(systemSymbolName: n.completed ? "checkmark.circle.fill" : "circle", accessibilityDescription: n.completed ? "取消完成" : "标记完成")
        done.setAccessibilityLabel(n.completed ? "取消完成" : "标记完成"); done.toolTip = n.completed ? "取消完成" : "标记完成"
        edge.toolTip = n.pinned ? "已置顶，拖动上沿仍可移动" : "拖动上沿，摆放便签"
        // A public CoreGraphics desktop level, not a normal application window.
        updateWindowLevel()
        applyDesktopBehavior()
        refreshTime()
        updateChrome(); window.invalidateShadow()
    }
    func applyDesktopBehavior(allDesktops:Bool = AppPreferences.notesOnAllDesktops) {
        guard let window else { return }
        var behavior: NSWindow.CollectionBehavior = [.stationary, .ignoresCycle]
        if gathering {behavior.formUnion([.fullScreenAuxiliary,.canJoinAllApplications])}
        else {behavior.insert(.fullScreenNone)}
        // Locating a note must visit its Space. Only an explicit gather moves it.
        if gathering {behavior.insert(.moveToActiveSpace)}
        else if allDesktops { behavior.insert(.canJoinAllSpaces) }
        if window.collectionBehavior != behavior { window.collectionBehavior = behavior }
    }
    func updateChrome() {
        let active = hovered || window?.isKeyWindow == true
        paper.inspecting=hovered
        paper.chromeVisible = active || note.completed
        done.alphaValue = active || note.completed ? 1 : 0
        more.alphaValue = active ? 1 : 0
        listButton.alphaValue = active ? 1 : 0
        edge.alphaValue = active ? 1 : 0
        grip.alphaValue = active ? 0.7 : 0.2
        updateFooter()
    }
    func show(focus: Bool = false) {
        guard let window else { return }
        refreshTime()
        if focus && !DeskDemo.backgroundOnly {
            // Choose the requested window before activation, so macOS can switch to its Space.
            window.level = note.pinned ? .floating : .normal
            window.makeKeyAndOrderFront(nil); window.makeMain(); window.makeFirstResponder(editor)
            NSApp.activate(ignoringOtherApps: true)
        } else { window.orderFront(nil) }
    }
    func textDidChange(_ notification: Notification) {
        lastTyped=CACurrentMediaTime()
        paper.layer?.removeAnimation(forKey:"arrival")
        guard !editor.hasMarkedText() else { return }
        app.store.update(id) { $0.text = editor.string }; applyTextStyle(force:true)
        window?.title = "萝卜便签 · \(editor.string.prefix(24))"
    }
    func textViewDidChangeSelection(_ notification:Notification) { updateTypingStyle() }
    func updateTypingStyle() {
        guard !editor.hasMarkedText() else { return }
        let text = editor.string as NSString, n = note
        let r = Lists.lineRange(text,at:editor.selectedRange().location)
        let item = ListLine.parse(Lists.contents(text,range:r))
        let size = item == nil ? n.fontSize : Lists.itemSize(n.fontSize)
        editor.typingAttributes = [.font:FontBook.font(n.chineseFont,size:size,chinese:true),
                                  .foregroundColor:(Ink(rawValue:n.ink) ?? .charcoal).color,
                                  .paragraphStyle:FontBook.paragraph(item:item,size:size)]
    }
    @objc func showLists() {
        let menu = NSMenu()
        let text = editor.string as NSString
        let r = Lists.lineRange(text,at:editor.selectedRange().location)
        let current = ListLine.parse(Lists.contents(text,range:r))?.kind ?? .plain
        for kind in ListKind.allCases {
            let item = NSMenuItem(title:kind.title,action:#selector(selectList(_:)),keyEquivalent:"")
            item.target = self; item.representedObject = kind.rawValue
            item.state = kind == current ? .on : .off
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let hint = NSMenuItem(title:"回车继续 · 空项回车退出 · 点方框勾选",action:nil,keyEquivalent:"")
        menu.addItem(hint)
        menu.popUp(positioning:nil,at:NSPoint(x:0,y:listButton.bounds.maxY),in:listButton)
    }
    @objc func selectList(_ sender:NSMenuItem) {
        guard !editor.hasMarkedText() else { NSSound.beep(); return }
        guard let raw = sender.representedObject as? String, let kind = ListKind(rawValue:raw) else { return }
        window?.makeKeyAndOrderFront(nil); window?.makeFirstResponder(editor)
        editor.performListEdit(Lists.convert(editor.string,selection:editor.selectedRange(),to:kind),name:kind.title)
    }
    func captureFrame() {
        guard !applying, pendingGatherFrame==nil, !app.physics.isApplying, !app.physics.isRunning, let window else { return }
        guard note.frame != window.frame || note.screenID != ScreenLayout.id(window.screen) else { return }
        app.store.update(id) { $0.frame = window.frame; $0.screenID = ScreenLayout.id(window.screen) }
    }
    func windowDidMove(_ notification: Notification) { captureFrame() }
    func windowDidResize(_ notification: Notification) { layout(); captureFrame() }
    func windowDidEndLiveResize(_ notification: Notification) { rememberHome();captureFrame(); app.store.flush() }
    func windowDidBecomeKey(_ notification: Notification) { apply(); app.bringForward(id) }
    func windowDidResignKey(_ notification: Notification) { apply(); app.store.flush() }
    func windowShouldClose(_ sender: NSWindow) -> Bool { app.archive(id); return false }
    @objc func toggleDone() { guard prepareTear(),note.abandonedAt==nil else{return};let date=app.now(); if app.store.transaction(id,{ $0.setCompleted(!$0.completed,at:date) }) { apply();app.updateCat() } }
    @objc func togglePin() { if app.store.transaction(id,{ $0.pinned.toggle() }) { apply(); window?.orderFront(nil);settleAnimation("pin",pin:true) } }
    @objc func archiveNote() { app.archive(id) }
    func appItemAbandon()->NSMenuItem {let i=NSMenuItem(title:"放弃这件事",action:#selector(abandonNote),keyEquivalent:"");i.target=self;i.isEnabled=note.activeTask;return i}
    @objc func showMore() {
        let menu = NSMenu()
        if AppPreferences.zodiac {
            let parent=NSMenuItem(title:"更换生肖",action:nil,keyEquivalent:"");let choices=NSMenu()
            for (index,name) in AnimalPaper.names.enumerated() {
                let item=NSMenuItem(title:name,action:#selector(setSpecies(_:)),keyEquivalent:"")
                item.tag=index;item.target=self;item.state=note.species==index ? .on:.off
                item.image=NSImage(size:CGSize(width:30,height:23),flipped:false){rect in
                    CompanionArt.draw(DriverFace.idle.resource(index),in:rect,flipped:false);return true
                }
                choices.addItem(item)
            }
            parent.submenu=choices;menu.addItem(parent)
        }
        menu.addItem(taskMenu());menu.addItem(categoryMenu());menu.addItem(appItemAbandon())
        for (title, action) in [("笔迹与纸材…",#selector(showStyle)),("截止与提醒…",#selector(showDeadline))] {
            let i=NSMenuItem(title:title,action:action,keyEquivalent:"");i.target=self;menu.addItem(i)
        }
        menu.addItem(.separator())
        let colors = NSMenu()
        for p in Paper.allCases {
            let i = NSMenuItem(title: p.title, action: #selector(setColor(_:)), keyEquivalent: ""); i.target = self; i.representedObject = p.rawValue; i.state = note.color == p.rawValue ? .on : .off
            let swatch = AppPreferences.zodiac ? AnimalPaper.enamel(p):p.color
            let image = NSImage(size: NSSize(width: 13, height: 13), flipped: false) { rect in swatch.setFill(); NSBezierPath(ovalIn: rect.insetBy(dx: 1, dy: 1)).fill(); return true }; i.image = image; colors.addItem(i)
        }
        let colorItem = NSMenuItem(title: "纸张颜色", action: nil, keyEquivalent: ""); colorItem.submenu = colors; menu.addItem(colorItem)
        let sizes = NSMenu()
        for s in Shape.allCases { let i = NSMenuItem(title: "\(s.title)  \(Int(s.size.width)) × \(Int(s.size.height))", action: #selector(setShape(_:)), keyEquivalent: ""); i.target = self; i.representedObject = s.rawValue; sizes.addItem(i) }
        let shapeItem = NSMenuItem(title: "纸条比例", action: nil, keyEquivalent: ""); shapeItem.submenu = sizes; menu.addItem(shapeItem)
        let fonts = NSMenu()
        for f in [14, 16, 17, 19, 22, 26] { let i = NSMenuItem(title: "\(f) 点", action: #selector(setFont(_:)), keyEquivalent: ""); i.target = self; i.tag = f; i.state = note.fontSize == Double(f) ? .on : .off; fonts.addItem(i) }
        let fontItem = NSMenuItem(title: "文字大小", action: nil, keyEquivalent: ""); fontItem.submenu = fonts; menu.addItem(fontItem)
        menu.addItem(.separator())
        for (title, action) in [(note.pinned ? "取消置顶，放回桌面" : "单张置顶", #selector(togglePin)), (note.completed ? "取消完成" : "标记完成", #selector(toggleDone)), ("收起到归档", #selector(archiveNote))] {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: ""); i.target = self; menu.addItem(i)
        }
        menu.addItem(.separator())
        for (title,action) in [("撕下并完成",#selector(commitTear)),("换张新纸 · 只更新纸龄和纸纹",#selector(renewPaper))] {
            let i=NSMenuItem(title:title,action:action,keyEquivalent:"");i.target=self;menu.addItem(i)
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: more.bounds.maxY), in: more)
    }
    @objc func setSpecies(_ sender:NSMenuItem){guard prepareTear() else{return};if app.store.transaction(id,{$0.animal=sender.tag}){apply()}}
    @objc func setColor(_ sender: NSMenuItem) { app.store.update(id, immediate: true) { $0.color = sender.representedObject as! String }; apply() }
    @objc func setFont(_ sender: NSMenuItem) { app.store.update(id, immediate: true) { $0.fontSize = Double(sender.tag) }; apply() }
    @objc func setShape(_ sender: NSMenuItem) {
        guard let s = Shape(rawValue: sender.representedObject as! String), let window else { return }
        var f = window.frame; f.origin.y = f.maxY-s.size.height; f.size = s.size
        window.setFrame(ScreenLayout.fit(f, in: ScreenLayout.frames,minimum:editableMinimum), display: true)
        rememberHome();captureFrame(); app.store.flush()
    }
    func applyTextStyle(force: Bool = false) {
        guard !editor.hasMarkedText(), let storage = editor.textStorage else { return }
        let n=note
        let signature="\(n.chineseFont)|\(n.latinFont)|\(FontBook.resolved(n.chineseFont,chinese:true))|\(FontBook.resolved(n.latinFont,chinese:false))|\(n.ink)|\(n.fontSize)|\(n.completed)"
        guard force || signature != styleSignature else { return }
        let ranges=editor.selectedRanges
        editor.undoManager?.disableUndoRegistration()
        FontBook.style(storage,note:n)
        editor.undoManager?.enableUndoRegistration()
        editor.selectedRanges=ranges
        updateTypingStyle()
        styleSignature=signature
    }
    func refreshTime() {
        paper.note=note;paper.now=app.now()
        scheduleFaceBoundary()
        if corner.gesture.active { return }
        let n=note;let state=DeadlineState.evaluate(n,now:paper.now)
        let formatter=DateFormatter();formatter.locale=Locale(identifier:"zh_CN");formatter.dateFormat="M月d日 HH:mm"
        if let due=n.dueAt {
            deadlineButton.title=(state == .overdue ? "◷ 已逾期 · " : "◷ ")+formatter.string(from:due)
            deadlineButton.toolTip="截止时间：\(due.formatted()) · \(n.dueTimeZone ?? TimeZone.current.identifier)\n\(n.reminderEnabled ? app.scheduler.permission : "系统提醒关闭")"
            if AppPreferences.zodiac,let remaining=paper.mood.readout,state != .overdue {
                deadlineButton.title=remaining+" · "+formatter.string(from:due)
            }
            deadlineButton.font=FontBook.font("kalam",size:11,chinese:false)
            deadlineButton.contentTintColor = state == .urgent || state == .overdue ? NSColor(hex:0x9D302A) : state == .soon ? NSColor(hex:0x9D5E21) : NSColor(hex:0x6A6256)
            deadlineButton.isHidden=false
        } else { deadlineButton.isHidden=true }
        updateFooter()
    }
    // One-shot presentation timer only. It never changes a notification or writes a note.
    // The normal minute tick, wake and clock-change hooks also refresh this projection.
    private func scheduleFaceBoundary() {
        faceTimer?.invalidate();faceTimer=nil
        guard AppPreferences.zodiac,paper.note.activeTask,let due=paper.note.dueAt else{return}
        let delta=due.timeIntervalSince(paper.now)
        guard delta>0,delta<=3*3600+61 else{return}
        let wait=delta>3*3600 ? delta-3*3600 : delta-(ceil(delta/60)-1)*60
        let timer=Timer(timeInterval:max(0.1,wait+0.04),repeats:false){[weak self] _ in
            guard let self,self.window?.isVisible==true else{return}
            self.refreshTime()
        }
        faceTimer=timer;RunLoop.main.add(timer,forMode:.common)
    }
    func updateFooter() {
        refreshFocus()
        guard !corner.gesture.active,paper.tearProgress==0 else{return}
        let n=note
        if app.store.saveError != nil {footer.stringValue="保存失败 · 请查看菜单栏"}
        else if n.abandonedAt != nil {footer.stringValue="已放弃"}
        else if n.completed {footer.stringValue="✓ 已完成，留在这里也很好"}
        else if AppPreferences.zodiac && (hovered || paper.catEncounter) {
            footer.stringValue=paper.mood.quip
        } else {footer.stringValue=""}
        if AppPreferences.zodiac {
            let state=paper.mood
            let remaining=state.readout.map{" · "+$0} ?? ""
            edge.setAccessibilityLabel(DeskMood.voices[n.species].badge+remaining+" · 拖动便签")
        } else {edge.setAccessibilityLabel("拖动便签")}
    }
    @objc func showStyle() { app.showStyle(id) }
    @objc func showDeadline() { app.showDeadline(id) }
    @objc func renewPaper() { if app.store.transaction(id,{ $0.renewPaper(at:app.now()) }) { apply() } }
    func prepareTear() -> Bool {
        app.physics.stop()
        guard !tearing else { return false }
        guard !editor.hasMarkedText() else { footer.stringValue="请先确认输入法候选，再撕纸"; return false }
        // Drain the current plain-text edit before the atomic task-state transition.
        if note.text != editor.string { app.store.update(id) { $0.text=editor.string } }
        return app.store.flush()
    }
    func tearPreview(_ progress:CGFloat,ready:Bool) {
        paper.tearProgress=PaperDesign.reduceMotion ? min(progress,0.35) : progress
        layoutFooter()
        refreshFocus()
        if progress==0 {footer.stringValue="";updateFooter();return}
        let narrow=footer.frame.width<116
        footer.stringValue=ready ? (narrow ? "松手完成" : "松手完成 · 拖回或 Esc 取消") :
            (narrow ? "向右上拉" : "继续向右上拉 · 松手可取消")
    }
    @objc func commitTear() {
        guard prepareTear() else { corner.cancel();return }
        app.tear(id)
    }
    func projectShadow(clear:Bool=false) {
        for c in app.controllers.values where c !== self {
            guard !clear,!AppPreferences.zodiac,!PaperDesign.reduceMotion,let from=window,let to=c.window,to.isVisible,to.isOnActiveSpace,from.frame.intersects(to.frame) else {if c.paper.projection != nil {c.paper.projection=nil};continue}
            c.paper.projection=c.paper.convert(to.convertFromScreen(from.frame.offsetBy(dx:7,dy:-7)),from:nil)
        }
    }
    func settleAnimation(_ key:String,pin:Bool=false) {
        guard !PaperDesign.reduceMotion,!editor.hasMarkedText() else{return}
        let a=CAKeyframeAnimation(keyPath:pin ? "transform.rotation.z":"transform.translation.y")
        a.values=pin ? [0,0.023,-0.017,0.009,0]:[-11,3,-1,0];a.duration=0.34;paper.layer?.add(a,forKey:key)
    }
    func setLifted(_ value:Bool) {
        if PaperDesign.reduceMotion { paper.lifted=false;return }
        if value { paper.lifted=true }
        else { settleAnimation("landing");DispatchQueue.main.asyncAfter(deadline:.now()+PaperDesign.landingTime) { [weak self] in self?.paper.lifted=false } }
    }
    func animateTear(completion:@escaping()->Void) {
        tearing=true;corner.gesture.cancel();window?.ignoresMouseEvents=true
        paper.tearProgress=1.2
        let duration=PaperDesign.reduceMotion ? 0.08 : PaperDesign.tearTime
        let opacity=CABasicAnimation(keyPath:"opacity");opacity.fromValue=1;opacity.toValue=0
        let scale=CABasicAnimation(keyPath:"transform.scale");scale.fromValue=1;scale.toValue=PaperDesign.reduceMotion ? 1 : 0.87
        let drop=CABasicAnimation(keyPath:"transform.translation.y");drop.fromValue=0;drop.toValue=PaperDesign.reduceMotion ? 0 : 12
        let group=CAAnimationGroup();group.animations=[opacity,scale,drop];group.duration=duration;group.fillMode = .forwards;group.isRemovedOnCompletion=false;group.timingFunction=CAMediaTimingFunction(name:.easeInEaseOut)
        paper.layer?.add(group,forKey:"tear")
        DispatchQueue.main.asyncAfter(deadline:.now()+duration) { [self] in window?.orderOut(nil);paper.layer?.removeAnimation(forKey:"tear");completion() }
    }

}
