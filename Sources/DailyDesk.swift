import AppKit
import SwiftUI

extension AppDelegate {
    var dailyLimit:Int { max(1,AppPreferences.defaults.object(forKey:"dailyLimit") as? Int ?? 9) }
    func abandon(_ id:UUID) {
        guard let c=controllers[id],c.prepareTear(),c.note.activeTask else{return}
        let before=c.note
        guard store.transaction(id,{$0.abandonedAt=self.now();$0.archived=true}) else{return}
        lastAbandoned=before;controllers[id]=nil;updateCat()
        c.burn()
        toast?.close();toast=UndoToast(frame:before.frame,label:"已放弃"){[weak self] in self?.undoAbandon()}
    }
    @objc func undoAbandon() {
        guard let n=lastAbandoned,store.notes.first(where:{$0.id==n.id})?.abandonedAt != nil,
              store.transaction(n.id,{ $0.abandonedAt=nil;$0.archived=false }) else{return}
        lastAbandoned=nil;toast?.close()
        showRestored(n.id)
    }
    func showRestored(_ id:UUID) {
        guard let n=store.notes.first(where:{$0.id==id}),!n.archived else{return}
        let c=controllers[id] ?? NoteWindowController(note:n,app:self);controllers[id]=c
        c.apply();if hidden {toggleVisibility()};c.show(focus:true)
    }
    func resumeTask(_ id:UUID) {
        guard store.transaction(id,{$0.abandonedAt=nil;$0.setCompleted(false,at:self.now());$0.archived=false;$0.draft=false}) else{return}
        showRestored(id)
    }
    @objc func showUsage() {
        inspector("dailyUsage",title:"今日份额",view:UsageView(store:store),width:360,height:340)
    }
    @objc func locateFocusTask() {
        guard let id=focus.state.owner else{return}
        if store.notes.first(where:{$0.id==id})?.archived==true {showArchive()} else {revealDesktopNote(id)}
    }
    func clearDeskHistory() {
        let a=NSAlert();a.messageText="清空历史？"
        a.informativeText="将清理 \(store.events.count) 条历史事件、\(store.notes.filter{$0.archived && !$0.activeTask}.count) 张仅存于历史的便签和已结束的专注记录。保留当前便签和收起待办；清空历史不会重置今天的份额。不可撤销。"
        a.addButton(withTitle:"取消");a.addButton(withTitle:"清空历史")
        guard a.runModal() == .alertSecondButtonReturn else{return}
        guard let sanitized=focus.sanitizedForHistoryCleanup(),store.clearHistory(focus:sanitized) else {showError(focus.error ?? store.saveError ?? "清理未完成");return}
        focus.state.records=[]
        toast?.close();lastArchived=nil;lastAbandoned=nil;gatherUndo=nil
        inspectorWindows.values.forEach{$0.close()};inspectorWindows.removeAll()
    }
}
extension NoteWindowController {
    private func addPlans(to menu:NSMenu) {
        for count in 1...4 {
            let option=NSMenuItem(title:"25 分钟 × \(count) 轮",action:#selector(startTask(_:)),keyEquivalent:"")
            option.tag=25
            option.representedObject=count
            option.target=self
            menu.addItem(option)
        }
        menu.addItem(.separator())
        let custom=NSMenuItem(title:"自定义…",action:#selector(startTask(_:)),keyEquivalent:"")
        custom.target=self
        menu.addItem(custom)
    }
    func taskMenu()->NSMenuItem {
        let item=NSMenuItem(title:"专注这件事",action:nil,keyEquivalent:"")
        let menu=NSMenu()
        let focus=app.focus
        let state=focus.state
        if state.owner==id {
            func entry(_ title:String,_ action:Selector) {
                let option=NSMenuItem(title:title,action:action,keyEquivalent:"")
                option.target=self;menu.addItem(option)
            }
            if let plan=state.rounds {
                menu.addItem(.sectionHeader(title:focus.roundDetail))
                if state.betweenRounds && state.running {
                    menu.addItem(.sectionHeader(title:"休息后自动进入第 \(plan.current+1) 轮"))
                }
            }
            if focus.warning {entry("这是学习 · 本轮放行",#selector(allowSession))}
            if !state.readyForNext {
                entry(focus.playTitle+" · "+focus.clockText,#selector(toggleSession))
            }
            if state.betweenRounds {
                entry("跳过休息，开始下一轮",#selector(nextSession))
            }
            if state.taskID==id {entry("本轮重新计时",#selector(restartSession))}
            if let date=note.dueAt {entry("截止与提醒 · "+date.formatted(),#selector(showDeadline))}
            entry(state.endLabel,#selector(endSession))
            menu.addItem(.separator())
            if state.waitingForBreak || state.readyForNext {
                addPlans(to:menu)
            } else {
                let choose=NSMenuItem(title:"结束并重新选择…",action:nil,keyEquivalent:"")
                let choices=NSMenu()
                addPlans(to:choices)
                choose.submenu=choices
                menu.addItem(choose)
            }
        } else {
            if !state.waitingForBreak,!state.readyForNext,let other=state.owner,
               let previous=app.store.notes.first(where:{$0.id==other}) {
                let title=previous.text.split(separator:"\n").first.map{String($0.prefix(12))} ?? "上一张便签"
                menu.addItem(.sectionHeader(title:"将结束「"+title+"」的计时"))
            }
            addPlans(to:menu)
        }
        item.submenu=menu;item.isEnabled=note.activeTask;return item
    }
    @objc func toggleSession(){if app.focus.state.owner==id {app.focus.toggle()}}
    @objc func endSession(){if app.focus.state.owner==id {app.focus.endTask()}}
    @objc func allowSession(){if app.focus.state.owner==id && app.focus.warning {app.focus.allowThisSession()}}
    @objc func nextSession(){
        let focus=app.focus
        guard focus.state.owner==id,focus.state.phase != .focus else{return}
        if focus.state.betweenRounds {focus.nextRound()}
        else if !focus.state.running {focus.startTask(id,minutes:25)}
    }
    @objc func restartSession(){
        guard app.focus.state.taskID==id else{return}
        app.focus.restartRound()
    }
    @objc func startTask(_ sender:NSMenuItem) {
        guard note.activeTask else{return}
        if sender.tag==0 {
            let state=app.focus.state
            let same=state.owner==id
            let picker=FocusPlanPicker(minutes:(same ? state.sessionMinutes:nil) ?? state.focusMinutes,
                                       rounds:(same ? state.rounds?.total:nil) ?? 1)
            guard let choice=picker.ask() else{return}
            startPlan(minutes:choice.minutes,rounds:choice.rounds)
        } else if sender.tag==25,let count=sender.representedObject as? Int {
            startPlan(minutes:25,rounds:count)
        }
    }
    func startPlan(minutes:Int,rounds:Int) {
        guard !note.archived,note.activeTask,(1...120).contains(minutes),FocusRounds.range.contains(rounds),
              prepareTear() else{return}
        if note.draft==true && !app.store.transaction(id,{$0.draft=false}) {return}
        app.focus.startTask(id,minutes:minutes,rounds:rounds)
        if let failure=app.focus.error {app.showError(failure)}
        else if app.hidden || window?.isOnActiveSpace==false {app.revealDesktopNote(id)}
        else {window?.orderFront(nil)}
    }
    @objc func abandonNote(){app.abandon(id)}
    func burn(){
        guard let w=window else{return};tearing=true;w.ignoresMouseEvents=true
        let duration=PaperDesign.reduceMotion ? 0.12:0.75
        if !PaperDesign.reduceMotion,let layer=paper.layer {
            let mask=CAGradientLayer();mask.frame=layer.bounds;mask.colors=[NSColor.clear.cgColor,NSColor.clear.cgColor,NSColor.black.cgColor,NSColor.black.cgColor]
            mask.startPoint=CGPoint(x:0,y:0);mask.endPoint=CGPoint(x:1,y:1);mask.locations=[0,0,0,1];layer.mask=mask
            let edge=CAGradientLayer();edge.frame=layer.bounds;edge.colors=[NSColor.clear.cgColor,NSColor(hex:0x805332).cgColor,NSColor.clear.cgColor,NSColor.clear.cgColor];edge.startPoint=mask.startPoint;edge.endPoint=mask.endPoint;edge.locations=mask.locations;layer.addSublayer(edge)
            for l in [edge,mask] {let a=CABasicAnimation(keyPath:"locations");a.fromValue=[0,0,0,0.025];a.toValue=[0.97,0.98,1,1];a.duration=duration;a.fillMode = .forwards;a.isRemovedOnCompletion=false;l.add(a,forKey:"burn")}
        } else {NSAnimationContext.runAnimationGroup{$0.duration=duration;w.animator().alphaValue=0}}
        DispatchQueue.main.asyncAfter(deadline:.now()+duration){[self] in window?.orderOut(nil)}
    }
}
struct DeskManager:View {
    var app:AppDelegate
    @ObservedObject var store:NoteStore
    @State private var search=""
    @State private var filter="全部"
    @State private var byDate=false
    @State private var date=Date()
    var body:some View {
        VStack {
            TabView {
                ArchiveView(store:store,restore:app.restore).tabItem{Text("收起待办")}
                VStack {
                    HStack { TextField("搜索历史正文",text:$search);Picker("结果",selection:$filter){ForEach(["全部","已完成","已放弃"],id:\.self){Text($0)}} }
                    HStack {Toggle("按日期查看",isOn:$byDate);if byDate {DatePicker("日期",selection:$date,displayedComponents:.date).labelsHidden()}}
                    List(store.events.reversed().filter{ event in
                        let matchesDate = !byDate || event.date.map{Calendar.current.isDate($0,inSameDayAs:date)}==true
                        return matchesDate && (filter=="全部" || event.result==filter) && (search.isEmpty || event.text.localizedCaseInsensitiveContains(search))}) { e in
                        VStack(alignment:.leading){ Text(e.text.isEmpty ? "空白便签":e.text).lineLimit(3)
                            Text(e.result+" · "+(e.date?.formatted() ?? "时间未知 · 旧版记录")).font(.caption)
                            let sessions=(app.focus.state.records ?? []).filter{$0.note==e.noteID}
                            if !sessions.isEmpty {Text("已投入 "+String(Int(sessions.reduce(0){$0+$1.seconds})/60)+" 分钟 · 完整番茄 "+String(sessions.filter{$0.full}.count)).font(.caption)}
                            if let n=store.notes.first(where:{$0.id==e.noteID}) {
                                HStack{if n.archived {Button("放回桌面"){app.restore(n.id)}};if !n.activeTask{Button("重新进行"){app.resumeTask(n.id)}}}
                            }
                        }
                    }
                    Button("清空历史…",action:app.clearDeskHistory)
                }.padding().tabItem{Text("历史")}
                UsageView(store:store).tabItem{Text("今日份额")}
            }
            Button("把便签集中到这里 · 此屏幕 · 当前桌面"){app.gatherFromArchive()}
                .help("显示所有未收起的便签，包括隐藏及已完成的便签。可撤销。").padding(.bottom,8)
        }
    }
}

struct UsageView:View {
    @ObservedObject var store:NoteStore
    var body:some View {
        VStack(alignment:.leading) {
            Text("今天已接下 \(store.used) 张").font(.headline)
            List(store.notes.filter{store.usage.ids.contains($0.id)}){Text($0.text.isEmpty ? "空白便签":String($0.text.prefix(48)))}
            if store.usage.anonymous>0 {Text("已清理的历史 · \(store.usage.anonymous) 张")}
        }.padding()
    }
}

