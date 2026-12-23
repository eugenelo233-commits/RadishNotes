import AppKit
import QuartzCore

extension DeskDemo {
    // Run the actual menu handlers, first-click buttons and timer in a non-key QA application.
    @MainActor static func inline(_ app:AppDelegate,first a:NoteWindowController) async {
        guard backgroundOnly,Bundle.main.object(forInfoDictionaryKey:"RadishRequiresIsolatedData") as? Bool==true,
              let dir=RuntimeEvidence.folder,let w=a.window,let screen=w.screen else{return}
        let prefs=AppPreferences.defaults,focus=app.focus
        prefs.set(false,forKey:"agingEnabled");prefs.set(false,forKey:"reduceMotion")
        prefs.set("zodiac",forKey:"desktopStyle");prefs.set(false,forKey:"companionCat")
        prefs.set("ragdoll",forKey:"catBreed")
        _=focus.change{$0.monitor=false;$0.systemReminders=false;$0.focusMinutes=25;$0.breakMinutes=1}
        app.appearanceChanged()
        var checks=[String:Bool]()
        func wait(_ ms:UInt64) async {try? await Task.sleep(nanoseconds:ms*1_000_000)}
        func snap(_ title:String,_ c:NoteWindowController) {
            if let image=RuntimeEvidence.image(c.paper) {RuntimeEvidence.save(image,name:title)}
        }
        func save() {
            try? JSONSerialization.data(withJSONObject:checks,options:[.sortedKeys,.prettyPrinted])
                .write(to:dir.appendingPathComponent("inline.json"),options:.atomic)
        }
        func start(_ c:NoteWindowController,_ mins:Int,_ rounds:Int=1) {
            c.startPlan(minutes:mins,rounds:rounds)
        }
        func prepare(_ c:NoteWindowController,_ kind:Int,_ text:String,_ due:Double?=nil) {
            _=app.store.transaction(c.id){n in
                n.animal=kind;n.color=kind==2 ? "apricot":kind==10 ? "blue":"sage";n.textureSeed=526;n.text=text
                n.pinned=false;n.draft=false;n.reminderEnabled=false;n.dueAt=due.map{Date().addingTimeInterval($0)}
            }
            c.editor.string=c.note.text;c.apply();c.applyTextStyle(force:true)
            c.hovered=false;c.updateChrome()
        }
        let area=screen.visibleFrame
        let frame=CGRect(x:floor(area.midX)-296,y:floor(area.midY)-94,width:278,height:194)
        w.setFrame(frame,display:true);w.orderFront(nil)
        let copy="下午的提案\n☐ 整理访谈记录\n☐ 发出初稿"
        prepare(a,2,copy)
        snap("before",a)
        for (name,seconds) in [("green",21600),("lime",15900),("yellow",10800),("amber",5400),("orange",1800),("red",180),("late",-1)] {
            prepare(a,2,copy,Double(seconds))
            snap("lamp-"+name,a)
        }
        prepare(a,2,copy,65*60)
        app.createNote(nil)
        guard let b=app.controllers.values.first(where:{$0 !== a}),let v=b.window else {return}
        v.setFrame(frame.offsetBy(dx:304,dy:0),display:true);v.orderFront(nil)
        prepare(b,3,"晚点买菜\n☐ 青菜、牛奶\n☐ 一盒鸡蛋")
        let neighbor=b.note,otherEditor=b.editor
        snap("normal-b",b)
        prefs.set(true,forKey:"companionCat");app.catHost=b.id;app.appearanceChanged()
        await wait(340)
        let original=a.note,editor=a.editor,body=a.scroll.frame
        let originalSelection=NSRange(location:0,length:3)
        a.editor.setSelectedRange(originalSelection)
        let visibleBefore=Set(NSApp.windows.filter{$0.isVisible}.map(\.windowNumber))
        let starters=a.taskMenu().submenu!.items.filter{!$0.isSeparatorItem}
        checks["only25AndCustom"]=starters.map(\.title)==["25 分钟 × 1 轮","25 分钟 × 2 轮","25 分钟 × 3 轮","25 分钟 × 4 轮","自定义…"]
        if let option=starters.first(where:{$0.tag==25 && $0.representedObject as? Int==3}),let action=option.action {
            _=NSApp.sendAction(action,to:option.target,from:option)
        }
        await wait(180)
        checks["25MinuteStart"]=focus.state.running && focus.state.taskID==a.id && focus.remaining>1498
        checks["threeRoundsFromMenu"]=focus.state.rounds?.progress=="1/3" && focus.menuClock.contains("1/3")
        checks["onlyNeighborsDim"]=b.paper.focusDimmed && !a.paper.focusDimmed && v.alphaValue==1 && b.note==neighbor && b.editor===otherEditor
        checks["noNewWindow"]=visibleBefore==Set(NSApp.windows.filter{$0.isVisible}.map(\.windowNumber))
        checks["singleRibbon"]=(!a.ribbon.isHidden && b.ribbon.isHidden && a.paper.focusTone == .work)
        checks["sameNoteAndSelection"]=a.note==original && a.editor===editor && a.editor.selectedRange()==originalSelection &&
            a.scroll.frame==body && !a.ribbon.frame.intersects(body) && a.note.text==a.editor.string
        a.editor.setSelectedRange(NSRange(location:0,length:0))
        snap("start",a);snap("neighbor",b)
        if ProcessInfo.processInfo.environment["RADISH_QUIT_PROBE"]=="1" {
            save()
            return // Normal app quit is delivered externally, while this clock runs.
        }
        app.createNote(nil)
        guard let extra=app.controllers.values.first(where:{$0 !== a && $0 !== b}),let u=extra.window else{return}
        u.setFrame(frame.offsetBy(dx:-304,dy:0),display:true);u.orderFront(nil)
        prepare(extra,10,"会后跟进\n☐ 确认会议时间\n☐ 更新共享日历")
        checks["newNoteDimming"]=extra.paper.focusDimmed && extra.paper.focusTone==nil
        let timeout=Date().addingTimeInterval(9)
        while app.catHost != a.id && Date()<timeout && !PaperDesign.reduceMotion {await wait(80)}
        await wait(1120)
        checks["clockAdvances"]=focus.remaining<1499
        if !PaperDesign.reduceMotion {
            checks["companionSettled"]=app.catHost==a.id && a.paper.catHere && app.catWalkTimer==nil && !a.paper.catEncounter
        }
        snap("work",a);snap("other",b);snap("extra",extra)
        a.ribbon.play.performClick(nil);let seconds=focus.remaining
        await wait(1180)
        checks["pauseButton"]=(!focus.state.running && focus.remaining==seconds && a.paper.focusTone == .paused)
        checks["pauseRestoresOthers"]=(!b.paper.focusDimmed && !extra.paper.focusDimmed && focus.state.rounds?.current==1)
        snap("pause",a);snap("other-paused",b);snap("extra-paused",extra)
        a.ribbon.play.performClick(nil);await wait(1200)
        checks["resumeButton"]=focus.state.running && focus.remaining<seconds && b.paper.focusDimmed && extra.paper.focusDimmed
        let menu=NSMenu();app.rebuildStatusMenu(menu)
        checks["locateFromStatus"]=menu.items.contains{$0.action == #selector(AppDelegate.locateFocusTask)}
        a.tearPreview(0.4,ready:false)
        checks["peelHidesRibbon"]=a.ribbon.isHidden && !a.footer.isHidden
        a.tearPreview(0,ready:false)
        checks["cancelPeelRestoresRibbon"]=(!a.ribbon.isHidden && focus.state.running)
        for style in ["zodiac","paper"] {
            prefs.set(style,forKey:"desktopStyle");app.appearanceChanged()
            w.setContentSize(a.editableMinimum);a.layout()
            snap("minimum-"+style,a)
            checks["clear-"+style]=[a.scroll.frame,a.grip.frame,a.corner.frame,a.paper.catZone].allSatisfy{!$0.intersects(a.ribbon.frame)}
                && a.paper.bounds.contains(a.ribbon.frame) && !a.ribbon.isHidden
            w.setFrame(frame,display:true);a.layout();snap("full-"+style,a);snap("other-"+style,b)
            checks["preservesDim-"+style]=b.paper.focusDimmed && !a.paper.focusDimmed && b.note==neighbor
        }
        prefs.set(true,forKey:"reduceMotion");app.appearanceChanged()
        checks["reducedMotion"]=a.paper.focusTone == .work && app.catTrip==nil && app.catWalkTimer==nil
        prefs.set("zodiac",forKey:"desktopStyle");app.appearanceChanged()
        start(b,15)
        checks["handoff"]=a.ribbon.isHidden && a.paper.focusTone==nil && !b.ribbon.isHidden && focus.state.taskID==b.id &&
            focus.state.records?.last?.note==a.id && focus.state.records?.last?.full==false
        checks["handoffDimming"]=a.paper.focusDimmed && !b.paper.focusDimmed && extra.paper.focusDimmed && focus.state.rounds==nil
        checks["defaultNotChanged"]=focus.state.focusMinutes==25 && focus.state.sessionMinutes==15
        snap("handoff",b)
        b.toggleDone()
        checks["completionStopsClock"]=(!focus.state.running && focus.state.owner==nil && b.ribbon.isHidden && app.spotlightID==nil && !extra.paper.focusDimmed)
        b.toggleDone()
        prefs.set(false,forKey:"companionCat");prefs.set(false,forKey:"reduceMotion");app.appearanceChanged()
        prepare(a,2,copy)
        start(a,1)
        let count=focus.state.tomatoes,session=focus.state.sessionID
        let began=CACurrentMediaTime()
        checks["nonKey"]=(!NSApp.isActive && NSApp.keyWindow==nil && !w.canBecomeKey)
        save()
        if ProcessInfo.processInfo.environment["RADISH_FULL_MINUTE"]=="1" {
            while focus.state.running && CACurrentMediaTime()-began<66 {
                await wait(400)
                if (29...31).contains(focus.remaining) {snap("halfway",a)}
            }
            let elapsed=CACurrentMediaTime()-began
            checks["elapsedMinute"]=(59.9...65).contains(elapsed)
            checks["oneFullRecord"]=focus.state.records?.filter{$0.session==session && $0.full && $0.seconds==60}.count==1 &&
                focus.state.tomatoes==count+1
            checks["naturalEndLeavesTaskOpen"]=focus.state.waitingForBreak && !focus.state.running && a.note.activeTask &&
                focus.state.owner==a.id && !a.ribbon.isHidden && !b.paper.focusDimmed
            snap("rest-offer",a)
            a.ribbon.play.performClick(nil);await wait(1250)
            checks["startBreakOnSameNote"]=focus.state.phase == .shortBreak && focus.state.running && focus.state.owner==a.id
            snap("break",a)
            a.ribbon.play.performClick(nil);await wait(90)
            a.nextSession()
            checks["nextUsesDefault"]=focus.state.running && focus.state.taskID==a.id && focus.state.seconds==1500
            let timing:[String:Any]=["elapsed":elapsed,"sessionID":session.uuidString,"fullRecords":focus.state.records?.filter{$0.full}.count ?? 0]
            try? JSONSerialization.data(withJSONObject:timing,options:[.sortedKeys,.prettyPrinted]).write(to:dir.appendingPathComponent("minute.json"))
        }
        a.endSession();checks["explicitEnd"]=a.ribbon.isHidden && focus.state.owner==nil
        checks["explicitEndRestores"]=app.controllers.values.allSatisfy{!$0.paper.focusDimmed}
        if ProcessInfo.processInfo.environment["RADISH_FULL_SERIES"]=="1" {
            let initial=focus.state.tomatoes
            let begin=CACurrentMediaTime()
            start(a,1,2)
            var transitions=[[String:Any]]()
            func capture(_ name:String) {
                let state=focus.state
                snap(name,a);snap(name+"-neighbor",b)
                transitions.append(["name":name,"elapsed":CACurrentMediaTime()-begin,"running":state.running,
                                    "phase":state.phase.rawValue,"round":state.rounds?.progress ?? "",
                                    "completed":state.tomatoes-initial,"dimmed":b.paper.focusDimmed,
                                    "menuClock":focus.menuClock])
                try? JSONSerialization.data(withJSONObject:transitions,options:[.sortedKeys,.prettyPrinted])
                    .write(to:dir.appendingPathComponent("rounds.json"),options:.atomic)
            }
            capture("round-one")
            checks["seriesStart"]=focus.state.rounds?.progress=="1/2" && b.paper.focusDimmed
            while focus.state.running && CACurrentMediaTime()-begin<190 {
                await wait(200)
                if transitions.count==1 && focus.state.betweenRounds {
                    checks["autoRest"]=focus.state.running && focus.state.taskID==nil && !b.paper.focusDimmed && !extra.paper.focusDimmed
                        && focus.state.owner==a.id && focus.state.tomatoes==initial+1 && focus.state.phase == .shortBreak
                    capture("interval")
                }
                if transitions.count==2 && focus.state.phase == .focus && focus.state.rounds?.current==2 {
                    checks["autoResume"]=focus.state.running && focus.state.seconds==60 && b.paper.focusDimmed
                        && !a.paper.focusDimmed && focus.state.taskID==a.id && focus.state.tomatoes==initial+1
                    capture("round-two")
                }
            }
            capture("series-end")
            await wait(1200)
            checks["seriesNaturalFinish"]=transitions.count==4 && (180...189).contains(CACurrentMediaTime()-begin)
                && focus.state.waitingForBreak && focus.state.rounds?.progress=="2/2" && focus.state.owner==a.id && a.note.activeTask
                && focus.state.tomatoes==initial+2 && !b.paper.focusDimmed && !extra.paper.focusDimmed && !focus.state.running
            let completed=(focus.state.records ?? []).filter{$0.full}.suffix(2)
            checks["exactlyTwoIntervals"]=completed.count==2 && completed.allSatisfy{$0.note==a.id && $0.seconds==60}
                && Set(completed.map(\.session)).count==2
            a.endSession()
        }
        checks["samePlacement"]=w.frame==frame && a.note.text==copy && a.editor===editor
        start(b,25,2);app.archive(b.id)
        checks["archiveRestoresBrightness"]=focus.state.running && focus.state.owner==b.id && !a.paper.focusDimmed && !extra.paper.focusDimmed
        app.restore(b.id)
        checks["restoredNoteRelights"]=app.controllers[b.id]?.paper.focusDimmed==false && a.paper.focusDimmed && extra.paper.focusDimmed
        focus.endTask()
        checks["finalDeskRestored"]=app.controllers.values.allSatisfy{!$0.paper.focusDimmed && $0.ribbon.isHidden}
        // Do not start the AppKit termination loop from inside a main-actor
        // job which still has pending notification callbacks on the same queue.
        let deadline=Date().addingTimeInterval(5)
        while (focus.isReconciling || app.scheduler.isReconciling) && Date()<deadline {await wait(50)}
        checks["notificationQueueDrained"]=(!focus.isReconciling && !app.scheduler.isReconciling)
        save()
        RunLoop.main.perform {NSApp.terminate(nil)}
    }
}
