import AppKit
import QuartzCore

extension DeskDemo {
    // Background-only: one note for visual changes, then a second for a real visit.
    @MainActor static func moods(_ app:AppDelegate,first c:NoteWindowController) async {
        guard backgroundOnly,Bundle.main.object(forInfoDictionaryKey:"RadishRequiresIsolatedData") as? Bool==true,
              let folder=RuntimeEvidence.folder,let w=c.window,let screen=w.screen else{return}
        let prefs=AppPreferences.defaults
        prefs.set(false,forKey:"globalNewNote")
        prefs.set(false,forKey:"companionCat")
        prefs.set("zodiac",forKey:"desktopStyle")
        prefs.set("ginger",forKey:"catBreed")
        prefs.set(false,forKey:"reduceMotion")
        prefs.set(false,forKey:"agingEnabled")
        app.appearanceChanged()
        let area=screen.visibleFrame
        let start=CGRect(x:area.midX-280,y:area.midY-85,width:262,height:178)
        var checks=[String:Bool](),cases=[[String:Any]]()
        func pause(_ ms:UInt64) async {try? await Task.sleep(nanoseconds:ms*1_000_000)}
        func snap(_ name:String,_ view:NSView) {
            if let image=RuntimeEvidence.image(view){RuntimeEvidence.save(image,name:name)}
        }
        func sample(_ name:String) {
            let mood=c.paper.mood
            snap(name,c.paper)
            cases.append(["name":name,"face":mood.face.rawValue,"phase":String(describing:mood.phase),
                          "textUnchanged":c.note.text==c.editor.string,"editor":NSStringFromRect(c.scroll.frame),
                          "visible":w.isVisible,"footer":c.footer.stringValue])
        }
        func setup(_ kind:Int,_ delay:TimeInterval?,hover:Bool=false) {
            _=app.store.transaction(c.id){n in
                n.animal=kind;n.text="周五交稿\n☐ 核对最后一版\n☐ 发给同事"
                n.color="sage";n.textureSeed=7712;n.paperStyle="fiber";n.pinned=false
                n.reminderEnabled=false;n.dueAt=delay.map{Date().addingTimeInterval($0)}
            }
            c.editor.string=c.note.text;c.apply();c.applyTextStyle(force:true)
            c.hovered=hover;c.updateChrome();w.displayIfNeeded()
        }
        w.setFrame(start,display:true);w.orderFront(nil)
        for kind in 0..<12 {
            setup(kind,nil);sample(String(format:"mood-%02d-idle",kind))
            let firstLook=c.paper.mood.face
            let event=NSEvent.enterExitEvent(with:.mouseEntered,location:NSPoint(x:120,y:70),modifierFlags:[],
                timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:w.windowNumber,context:nil,eventNumber:0,trackingNumber:1,userData:nil)!
            c.paper.mouseEntered(with:event)
            sample(String(format:"mood-%02d-relaxed",kind))
            let smile=c.paper.mood.face
            let greeting=c.footer.stringValue
            let exit=NSEvent.enterExitEvent(with:.mouseExited,location:NSPoint(x:-1,y:70),modifierFlags:[],
                timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:w.windowNumber,context:nil,eventNumber:1,trackingNumber:1,userData:nil)!
            c.paper.mouseExited(with:exit)
            checks["enterExit-\(kind)"]=firstLook == .idle && smile == .relaxed && greeting==DeskMood.greetings[kind]
                && c.paper.mood.face == .idle && c.footer.stringValue.isEmpty
            for (label,seconds) in [("worried",Double(6480)),("angry",Double(720))] {
                setup(kind,seconds);await pause(25)
                sample(String(format:"mood-%02d-",kind)+label)
            }
        }
        setup(8,nil,hover:true);sample("hover")
        setup(8,6480,hover:true);sample("hover-soon")
        setup(8,720,hover:true);sample("hover-urgent")
        // Exercise both actual clock boundaries in the run loop with no manual refresh.
        w.setContentSize(c.editableMinimum);c.layout()
        setup(9,180*60-1,hover:true);sample("narrow")
        checks["narrowTextAndClock"]=c.footer.intrinsicContentSize.width<=c.footer.frame.width &&
            c.deadlineButton.intrinsicContentSize.width<=c.deadlineButton.frame.width &&
            !c.deadlineButton.frame.intersects(c.footer.frame)
        setup(9,1799);sample("narrow-urgent")
        w.setFrame(start,display:true);c.layout()
        setup(8,10801.6);let original=c.editor
        checks["beforeThreeHours"]=c.paper.mood.face == .idle
        await pause(1980)
        checks["automaticThreeHourTransition"]=c.paper.mood.face == .worried
        sample("boundary-soon")
        setup(8,1801.6)
        checks["beforeThirtyMinutes"]=c.paper.mood.face == .worried
        await pause(1980)
        checks["automaticThirtyMinuteTransition"]=c.paper.mood.face == .angry
        sample("boundary-urgent")
        setup(8,1.6);await pause(1950)
        checks["automaticExpiry"]=c.paper.mood.phase == .late
        sample("late")
        c.toggleDone()
        checks["completionClearsWarning"]=c.paper.mood.phase == .finished && c.paper.mood.readout==nil
        sample("finished")
        c.toggleDone();setup(8,6*3600)
        checks["rescheduleClearsWarning"]=c.paper.mood.phase == .regular
        checks["sameEditor"]=c.editor === original
        setup(8,nil)
        prefs.set(true,forKey:"companionCat");app.catHost=c.id;app.appearanceChanged()
        await pause(130)
        if !PaperDesign.reduceMotion {
            for kind in 0..<12 {
                setup(kind,nil);c.paper.cancelEncounter();c.paper.exchangeWithDriver()
                await pause(320)
                sample(String(format:"mood-%02d-first",kind))
                checks["calm-\(kind)"]=c.paper.mood.face == .relaxed && !c.paper.catEncounter
                await pause(826)
                sample(String(format:"mood-%02d-heckled",kind))
                checks["exchange-\(kind)"]=c.paper.catEncounter && c.paper.mood.face == .heckled
                c.paper.cancelEncounter()
            }
            setup(3,nil)
            c.paper.cat.settle()
            app.createNote(nil)
            if let second=app.controllers.values.first(where:{$0 !== c}),let other=second.window {
                _=app.store.transaction(second.id){n in
                    n.animal=8;n.color="apricot";n.text="再改一版\n☐ 整理反馈";n.textureSeed=7811
                    n.dueAt=nil;n.reminderEnabled=false
                }
                second.editor.string=second.note.text;second.apply();second.applyTextStyle(force:true)
                w.setFrame(start,display:true);other.setFrame(start.offsetBy(dx:296,dy:0),display:true)
                app.catHost=c.id;app.updateCat()
                let saved=second.note,writing=second.scroll.frame
                let world=w.frame.union(other.frame).insetBy(dx:-10,dy:-44)
                let begin=CACurrentMediaTime()
                var rows=[[String:Any]](),frames=[NSImage]()
                var started=false,met=false,tapped=false,visibleHost=false
                while CACurrentMediaTime()-begin<7.0 {
                    let t=CACurrentMediaTime()-begin
                    if !started && t>0.30 {app.startCatTrip();started=true}
                    let trip=app.catTrip
                    let sheet=NSImage(size:world.size)
                    sheet.lockFocus();NSColor(hex:0xD5D1C5).setFill();CGRect(origin:.zero,size:sheet.size).fill()
                    for item in [c,second] {
                        let frame=item.window!.frame.offsetBy(dx:-world.minX,dy:-world.minY)
                        RuntimeEvidence.image(item.paper)?.draw(in:frame)
                    }
                    if let trip,trip.carrier.isVisible,let content=trip.carrier.contentView {
                        let frame=trip.carrier.frame.offsetBy(dx:-world.minX,dy:-world.minY)
                        RuntimeEvidence.image(content)?.draw(in:frame)
                    }
                    sheet.unlockFocus()
                    let reply=second.paper.catEncounter
                    if reply && !met {snap("visit",second.paper)}
                    met=met || reply;tapped=tapped || second.paper.cat.pose == .swat
                    visibleHost=visibleHost || (app.catHost==second.id && trip==nil && second.paper.catHere)
                    rows.append(["t":t,"travelling":trip != nil,"paw":second.paper.cat.pose.rawValue,
                                 "face":second.paper.mood.face.rawValue,"hostIsSecond":app.catHost==second.id])
                    frames.append(sheet)
                    if met && !reply && t>3.3 {break}
                    await pause(36)
                }
                checks["tripStarted"]=rows.contains{($0["travelling"] as? Bool)==true}
                checks["arrived"]=visibleHost;checks["catTapped"]=tapped;checks["driverAnswered"]=met
                checks["backToIdle"]=second.paper.mood.face == .idle
                checks["visitPreservedDataAndWritingArea"]=saved==second.note && writing==second.scroll.frame
                checks["clearOfTextAndControls"]=[second.scroll.frame,second.done.frame,second.listButton.frame,
                                                  second.more.frame,second.deadlineButton.frame].allSatisfy{!$0.intersects(second.paper.cat.frame)}
                // Repeat by pointer on a note that is already urgent.
                _=app.store.transaction(second.id){$0.dueAt=Date().addingTimeInterval(780)}
                second.apply()
                let zone=second.paper.catZone
                if let event=NSEvent.mouseEvent(with:.mouseMoved,location:second.paper.convert(CGPoint(x:zone.midX+4,y:zone.midY),to:nil),
                    modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:other.windowNumber,context:nil,
                    eventNumber:0,clickCount:0,pressure:0) {
                    second.paper.mouseMoved(with:event);await pause(1150)
                    checks["localPointerReply"]=second.paper.catEncounter
                    await pause(1420)
                    checks["backToUrgency"]=second.paper.mood.face == .angry && !second.paper.catEncounter
                }
                prefs.set(true,forKey:"reduceMotion");app.appearanceChanged()
                checks["reduceMotion"]=app.catTrip==nil && !second.paper.catEncounter && second.paper.mood.face == .angry && second.paper.cat.pose == .rest
                prefs.set(false,forKey:"companionCat");app.appearanceChanged()
                checks["disableRemovesCat"]=app.catHost==nil && !c.paper.catHere && !second.paper.catHere
                // Remove the lower window after takeoff. A second pass from the
                // screen top must return to a *visible* resident on the original car.
                w.setFrame(start.offsetBy(dx:0,dy:120),display:true)
                other.setFrame(start.offsetBy(dx:35,dy:-115),display:true)
                prefs.set(false,forKey:"reduceMotion");prefs.set(true,forKey:"companionCat")
                app.catHost=c.id;app.appearanceChanged();app.startCatTrip()
                if let fall=app.catTrip?.fall {
                    let limit=CACurrentMediaTime()+10
                    while fall.stage == .approach && CACurrentMediaTime()<limit {await pause(16)}
                    if fall.stage == .fall {other.orderOut(nil)}
                    while app.catTrip != nil && CACurrentMediaTime()<limit {await pause(32)}
                    checks["visibleAfterReturnToSource"]=fall.stage == .finished && fall.wraps>0 &&
                        fall.caught?.id==c.id && app.catHost==c.id && c.paper.catHere && !c.paper.cat.isHidden
                    await pause(1120)
                    snap("return-to-source",c.paper)
                } else {checks["visibleAfterReturnToSource"]=false}
                prefs.set(false,forKey:"companionCat");app.appearanceChanged()
                for (index,frame) in frames.enumerated() {
                    RuntimeEvidence.save(frame,name:String(format:"visit-%03d",index+1))
                }
                try? JSONSerialization.data(withJSONObject:rows,options:[.sortedKeys,.prettyPrinted]).write(to:folder.appendingPathComponent("visit.json"))
            }
        }
        checks["background"] = !NSApp.isActive && NSApp.keyWindow==nil && !w.canBecomeKey
        let results:[String:Any]=["checks":checks,"samples":cases,"reducedBySystem":NSWorkspace.shared.accessibilityDisplayShouldReduceMotion]
        try? JSONSerialization.data(withJSONObject:results,options:[.sortedKeys,.prettyPrinted]).write(to:folder.appendingPathComponent("shift.json"))
        RunLoop.main.perform {NSApp.terminate(nil)}
    }
}
