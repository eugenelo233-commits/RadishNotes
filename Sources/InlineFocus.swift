import AppKit

// No timer window or overlay panel. The ribbon owns just the unused footer
// between the tear corner and the grip. Repaint only this view on each tick.
enum FocusTone {
    case work, paused, rest, warning, ready

    var color:NSColor {
        switch self {
        case .work:return NSColor(hex:0x4DDBBC)
        case .paused:return NSColor(hex:0xABBDC3)
        case .rest:return NSColor(hex:0x78CFFA)
        case .warning:return NSColor(hex:0xFFB95B)
        case .ready:return NSColor(hex:0xBEDE87)
        }
    }
    var ink:NSColor {
        switch self {
        case .work: return NSColor(hex:0x10433F)
        case .warning: return NSColor(hex:0x67381E)
        case .rest: return NSColor(hex:0x234D67)
        case .paused:return NSColor(hex:0x444746)
        case .ready:return NSColor(hex:0x324C32)
        }
    }
    func trace(_ path:NSBezierPath) {
        let dim=self == .paused || self == .ready
        let color=self.color
        for (size,alpha) in [(10.0,0.06),(6.5,0.12),(4.0,0.20)] {
            Surface.line(path,color.opacity(dim ? alpha*0.38:alpha),size)
        }
        Surface.line(path,ink.opacity(0.68),3.3)
        Surface.line(path,color.opacity(dim ? 0.75:1),2.0)
        Surface.line(path,.white.opacity(0.52),0.65)
    }
}

extension FocusStore {
    var displayTone:FocusTone {
        if warning || error != nil {return .warning}
        if state.waitingForBreak || state.readyForNext {return .ready}
        if !state.running {return .paused}
        return state.phase == .focus ? .work:.rest
    }
    var clockText:String {
        let seconds=state.readyForNext ? 25*60:max(0,Int(ceil(remaining)))
        return String(format:"%02d:%02d",seconds/60,seconds%60)
    }
    var roundDetail:String {
        guard let plan=state.rounds else{return ""}
        let completed=state.phase == .focus ? plan.current-1:plan.current
        return "\(state.sessionMinutes ?? 25) 分钟 × \(plan.total) 轮 · 已完成 \(completed) 轮"
    }
    var menuClock:String {
        let count=state.rounds.map{" "+$0.progress} ?? ""
        return badgeTitle+count+(state.waitingForBreak && state.rounds != nil ? " 轮":" "+clockText)
    }
    var badgeTitle:String {
        if error != nil {return "未保存"}
        if warning {return "分心？"}
        if state.readyForNext {return "下一轮"}
        if state.waitingForBreak {return state.rounds==nil ? "休息？":"已完成"}
        if !state.running {return "已暂停"}
        return state.phase.title
    }
    var playTitle:String {
        if state.running {return "暂停"+state.phase.title}
        if state.waitingForBreak {return "开始"+state.phase.title}
        if state.readyForNext {return "开始新一轮"}
        return "继续"+state.phase.title
    }
}

final class FocusRibbon:NSView {
    override var isFlipped:Bool {true}
    weak var controller:NoteWindowController?
    let play=FirstClickButton(),options=FirstClickButton(),due=FirstClickButton()
    private var clock="25:00",caption="专注"
    private var counter=""
    private var fraction:CGFloat=0
    private var tone:FocusTone = .work
    private var labelWidth:CGFloat=0
    private var dueTint=NSColor.white
    private var dateString=""
    override init(frame r:NSRect) {
        super.init(frame:r)
        wantsLayer=true
        for b in [play,options,due] {
            b.isBordered=false;b.target=self;b.refusesFirstResponder=true
            b.imageScaling = .scaleProportionallyDown
            addSubview(b)
        }
        play.action = #selector(toggle)
        due.action = #selector(editDeadline)
        options.action = #selector(showOptions)
        options.image=NSImage(systemSymbolName:"ellipsis",accessibilityDescription:"专注操作")
        options.contentTintColor=NSColor(hex:0xF5F4E8)
        options.toolTip="专注操作";options.setAccessibilityLabel("专注操作")
        isHidden=true
    }
    required init?(coder:NSCoder){fatalError()}
    @objc private func toggle(){controller?.toggleSession()}
    @objc private func editDeadline(){controller?.showDeadline()}
    @objc private func showOptions(){
        guard let controller,let menu=controller.taskMenu().submenu else{return}
        menu.popUp(positioning:nil,at:CGPoint(x:options.frame.minX,y:bounds.maxY),in:self)
    }
    override func menu(for event:NSEvent)->NSMenu? {controller?.taskMenu().submenu}
    override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
    override func mouseDown(with event:NSEvent) {showOptions()}

    func update(_ focus:FocusStore,note:Note,at now:Date) {
        let state=focus.state
        tone=focus.displayTone
        clock=focus.clockText;caption=focus.badgeTitle
        counter=state.rounds?.progress ?? ""
        if state.waitingForBreak && !counter.isEmpty {
            clock=counter+" 轮";counter=""
        }
        fraction=state.waitingForBreak || state.readyForNext ? 1:min(1,max(0,1-focus.remaining/state.seconds))
        let help=focus.playTitle
        if play.toolTip != help {
            play.toolTip=help;play.setAccessibilityLabel(help)
            let icon=NSImage(systemSymbolName:state.running ? "pause.fill":"play.fill",accessibilityDescription:help)
            play.image=icon?.withSymbolConfiguration(.init(pointSize:10,weight:.bold))
        }
        play.contentTintColor=tone.ink
        let detail=focus.error ?? (focus.warning ? "当前应用或网站不在学习名单，可在更多中选择本轮放行" : focus.status)
        let hint=[focus.roundDetail,detail].filter{!$0.isEmpty}.joined(separator:" · ")
        setAccessibilityLabel(focus.menuClock+" · "+hint)
        if toolTip != hint {toolTip=hint}
        if focus.warning {options.toolTip="这是学习 · 本轮放行"} else {options.toolTip="专注操作"}
        due.isHidden=note.dueAt==nil || bounds.width<119
        if let deadline=note.dueAt {
            let urgency=DeadlineState.evaluate(note,now:now)
            let late=urgency == .overdue
            dueTint=late || urgency == .urgent ? NSColor(hex:0xFFB699):NSColor(hex:0xF5D99B)
            let c=Calendar.current.dateComponents([.hour,.minute],from:deadline)
            dateString=late ? "逾期":String(format:"%02d:%02d",c.hour ?? 0,c.minute ?? 0)
            due.contentTintColor=dueTint
            let text="截止与提醒 · \(deadline.formatted())"
            if due.toolTip != text {due.toolTip=text;due.setAccessibilityLabel(text)}
        }
        placeButtons()
        needsDisplay=true
    }
    func placeButtons() {
        let w=bounds.width,h=bounds.height
        options.frame=CGRect(x:w-24,y:0,width:23,height:h-1)
        play.frame=CGRect(x:w-47,y:0,width:23,height:h-1)
        var right=play.frame.minX
        due.isHidden=controller?.note.dueAt==nil || w<119
        if !due.isHidden {
            let wide=w >= (counter.isEmpty ? 195:213)
            let width:CGFloat=wide ? 52:20
            right-=width
            due.frame=CGRect(x:right,y:0,width:width,height:h-1)
            if wide {
                due.image=nil
                due.attributedTitle=NSAttributedString(string:"◷ "+dateString,attributes:[.font:NSFont.monospacedDigitSystemFont(ofSize:10,weight:.semibold),.foregroundColor:dueTint])
            } else {
                due.title=""
                due.image=NSImage(systemSymbolName:"clock",accessibilityDescription:"截止与提醒")?.withSymbolConfiguration(.init(pointSize:12,weight:.semibold))
            }
        }
        labelWidth=right
    }
    override func draw(_ dirtyRect:NSRect) {
        let b=bounds.insetBy(dx:1,dy:1)
        let shell=Surface.round(b,9)
        Surface.cast(shell,color:NSColor.black.opacity(0.32),blur:1.8,dx:0,dy:1,fill:tone.ink)
        Surface.linear(shell,[tone.ink.mix(.white,0.14),tone.ink,tone.ink.mix(.black,0.22)])
        Surface.line(shell,tone.ink.mix(.black,0.45),1.1)
        Surface.line(Surface.round(b.insetBy(dx:0.9,dy:0.9),8),tone.color.opacity(0.48),0.8)
        let y=b.midY-1
        let key=NSBezierPath(ovalIn:CGRect(x:play.frame.midX-8.5,y:y-8.5,width:17,height:17))
        Surface.linear(key,[tone.color.mix(.white,0.68),tone.color])
        Surface.line(key,NSColor.white.opacity(0.58),0.6)
        let track=CGRect(x:9,y:b.maxY-3.9,width:max(1,b.width-16),height:1.9)
        Surface.fill(Surface.round(track,1),.black.opacity(0.42))
        if fraction>0 {
            Surface.fill(Surface.round(CGRect(x:track.minX,y:track.minY,width:max(2,track.width*fraction),height:track.height),1),tone.color)
        }
        func printText(_ s:String,_ center:CGFloat,_ font:NSFont,_ color:NSColor,dy:CGFloat=0) {
            let attr:[NSAttributedString.Key:Any]=[.font:font,.foregroundColor:color]
            let size=(s as NSString).size(withAttributes:attr)
            (s as NSString).draw(at:CGPoint(x:round(center-size.width/2),y:round(y+dy-size.height/2)),withAttributes:attr)
        }
        if due.isHidden && controller?.note.dueAt != nil {
            Surface.fill(NSBezierPath(ovalIn:CGRect(x:b.maxX-14,y:y-8,width:4,height:4)),dueTint)
        }
        let size:CGFloat=labelWidth<62 ? (clock.count>5 ? 11:12.5):14.5
        let font=NSFont.monospacedDigitSystemFont(ofSize:size,weight:.semibold)
        let clockWidth=(clock as NSString).size(withAttributes:[.font:font]).width
        let wordFont=NSFont.systemFont(ofSize:10.5,weight:.semibold)
        var word=counter.isEmpty ? caption:caption+"  "+counter
        if !counter.isEmpty && labelWidth<clockWidth+(word as NSString).size(withAttributes:[.font:wordFont]).width+14 {
            word=counter
        }
        let wordWidth=(word as NSString).size(withAttributes:[.font:wordFont]).width
        let hasWord=labelWidth>=clockWidth+wordWidth+14
        if !hasWord && !counter.isEmpty {
            // Even a narrow note beside a cat keeps both the round and time.
            let center=labelWidth/2+2
            printText(counter,center,.monospacedDigitSystemFont(ofSize:9,weight:.semibold),tone.color.mix(.white,0.58),dy:-5.5)
            printText(clock,center,.monospacedDigitSystemFont(ofSize:10.7,weight:.bold),NSColor(hex:0xFFFBEB),dy:4.5)
            return
        }
        let hasIcon=labelWidth>=clockWidth+(hasWord ? wordWidth+7:0)+28
        let group=clockWidth+(hasWord ? wordWidth+7:0)+(hasIcon ? 18:0)
        var x=2+(labelWidth-group)/2
        if hasIcon {
            let fruit=NSBezierPath(ovalIn:CGRect(x:x,y:y-5,width:13,height:11.8))
            Surface.shade(fruit,[NSColor(hex:0xFFD7A9),NSColor(hex:0xFE7657),NSColor(hex:0xAC3428)],
                          center:CGPoint(x:x+4,y:y-2),radius:9)
            for dx:CGFloat in [-1,1] {
                let leaf=NSBezierPath();leaf.move(to:CGPoint(x:x+6.5,y:y-3))
                leaf.curve(to:CGPoint(x:x+6.5+dx*4,y:y-7),controlPoint1:CGPoint(x:x+6+dx*3,y:y-3),controlPoint2:CGPoint(x:x+6+dx*4,y:y-4))
                leaf.close();Surface.fill(leaf,NSColor(hex:0xA8DE75))
            }
            x+=18
        }
        if hasWord {
            printText(word,x+wordWidth/2,wordFont,tone.color.mix(.white,0.46))
            x+=wordWidth+7
        }
        printText(clock,x+clockWidth/2,font,NSColor(hex:0xFFFBEB))
    }
}

extension NoteWindowController {
    func positionRibbon() {
        let s=paper.bounds.size
        let left:CGFloat=34
        let right=paper.catHere && !AppPreferences.zodiac ? paper.catZone.minX-3:s.width-22
        let width=min(right-left,238)
        ribbon.frame=CGRect(x:floor((left+right-width)/2),y:s.height-36,width:width,height:29)
        ribbon.placeButtons()
    }
    func refreshFocus() {
        let focus=app.focus
        let owns=focus.state.owner==id && note.activeTask
        let before=paper.focusTone != nil
        paper.focusTone=owns ? focus.displayTone:nil
        if before != owns {layout()}
        let peeling=corner.gesture.active || paper.tearProgress>0
        let visible=owns && !peeling && app.store.saveError==nil
        ribbon.isHidden = !visible
        deadlineButton.isHidden=peeling || visible || note.dueAt==nil
        footer.isHidden=visible
        if visible {
            positionRibbon()
            ribbon.update(focus,note:note,at:paper.now)
        }
    }
}

extension AppDelegate {
    func focusDidChange() {
        syncSpotlight()
        let id=focus.state.owner,old=previousFocusID
        previousFocusID=id
        if old != id,let old {controllers[old]?.updateFooter()}
        if let id {controllers[id]?.updateFooter()}
        if focus.state.running && focus.state.phase == .focus,let id {
            controllers[id]?.paper.cancelEncounter()
        }
        catWalkTimer?.invalidate();catWalkTimer=nil
        updateCat()
    }

    func addFocusMenu(to menu:NSMenu) {
        if let id=focus.state.owner {
            let archived=store.notes.first(where:{$0.id==id})?.archived==true
            let title=(archived ? "查看归档中的计时":"定位当前便签")+" · "+focus.menuClock
            menu.addItem(item(title,#selector(locateFocusTask),key:"P"))
            let more=NSMenuItem(title:"番茄操作",action:nil,keyEquivalent:"")
            let actions=NSMenu()
            if focus.state.rounds != nil {actions.addItem(.sectionHeader(title:focus.roundDetail))}
            if focus.warning {actions.addItem(item("这是学习 · 本轮放行",#selector(allowCurrent)))}
            actions.addItem(item(focus.playTitle,#selector(toggleCurrent)))
            if focus.state.betweenRounds {actions.addItem(item("跳过休息，开始下一轮",#selector(skipCurrentBreak)))}
            actions.addItem(item(focus.state.endLabel,#selector(stopCurrent)))
            more.submenu=actions;menu.addItem(more)
        } else if focus.state.phase != .focus {
            // Older versions could leave a paused break without a note.
            menu.addItem(item("结束上一版休息",#selector(stopCurrent)))
        } else {
            let option=item("选择便签开始专注…",#selector(showFocus),key:"P")
            option.isEnabled=controllers.values.contains{$0.note.activeTask}
            menu.addItem(option)
        }
    }
    @objc func toggleCurrent(){focus.toggle()}
    @objc func skipCurrentBreak(){focus.nextRound()}
    @objc func stopCurrent(){focus.endTask()}
    @objc func allowCurrent(){if focus.warning {focus.allowThisSession()}}
    @objc func showFocus() {
        if focus.state.owner != nil {locateFocusTask();return}
        let menu=NSMenu()
        for n in store.notes.reversed() where !n.archived && n.activeTask {
            guard let controller=controllers[n.id] else{continue}
            let option=controller.taskMenu()
            let title=String(n.text.split(separator:"\n").first ?? "").prefix(26)
            option.title=title.isEmpty ? "空白便签":String(title)
            menu.addItem(option)
        }
        if !menu.items.isEmpty {menu.popUp(positioning:nil,at:NSEvent.mouseLocation,in:nil)}
    }
}
