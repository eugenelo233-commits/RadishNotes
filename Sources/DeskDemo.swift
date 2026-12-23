// Runs only with an explicit demo flag, isolated storage, and an isolated capture directory.
import AppKit
import ScreenCaptureKit
enum DeskDemo {
    // A separate store alone cannot protect the frontmost user's keystrokes.
    // Visual captures never need keyboard focus or the system mouse pointer.
    static let backgroundOnly:Bool = {
        let env=ProcessInfo.processInfo.environment
        return env["RADISH_DEMO"]=="1" && env["RADISH_DATA_DIR"] != nil && env["RADISH_CAPTURE_DIR"] != nil
            && env["RADISH_INTERACTIVE_DEMO"] != "1"
    }()
    @MainActor static func run(_ app:AppDelegate) async {
        guard RuntimeEvidence.folder != nil,ProcessInfo.processInfo.environment["RADISH_DEMO"]=="1",let first=app.controllers.values.first else{return}
        if ProcessInfo.processInfo.environment["RADISH_GATHER_DEMO"]=="1" {await gatherChecks(app,first:first);return}
        if ProcessInfo.processInfo.environment["RADISH_INLINE_DEMO"]=="1" {await inline(app,first:first);return}
        if ProcessInfo.processInfo.environment["RADISH_MOOD_DEMO"]=="1" {await moods(app,first:first);return}
        if ProcessInfo.processInfo.environment["RADISH_MATERIAL_DEMO"]=="1" {await materials(app,first:first);return}
        if ProcessInfo.processInfo.environment["RADISH_CUTOUT_DEMO"]=="1" {await cutouts(app,first:first);return}
        if ProcessInfo.processInfo.environment["RADISH_COMPANION_DEMO"]=="1" {
            guard !backgroundOnly else {
                NSLog("Companion pointer test requires explicit RADISH_INTERACTIVE_DEMO=1")
                return
            }
            await companions(app,first:first)
            return
        }
        func wait(_ ms:UInt64) async {try? await Task.sleep(nanoseconds:ms*1_000_000)}
        func snap(_ name:String,_ c:NoteWindowController) {
            if let img=RuntimeEvidence.image(c.paper){RuntimeEvidence.save(img,name:name)}
        }
        func movieFrames(_ label:String,_ c:NoteWindowController,action:()->Void) async {
            guard CGPreflightScreenCaptureAccess() else {
                action()
                for i in 0..<6 {
                    await wait(45)
                    guard let layer=c.paper.layer?.presentation() else{continue}
                    let image=NSImage(size:c.paper.bounds.size);image.lockFocus()
                    if let canvas=NSGraphicsContext.current?.cgContext {layer.render(in:canvas)}
                    image.unlockFocus();RuntimeEvidence.save(image,name:label+"-layer-"+String(i))
                }
                return
            }
            guard let w=c.window,let content=try? await SCShareableContent.current,
                  let match=content.windows.first(where:{$0.windowID==CGWindowID(w.windowNumber)}) else {action();return}
            let filter=SCContentFilter(desktopIndependentWindow:match)
            let config=SCStreamConfiguration();config.width=Int(w.frame.width*2);config.height=Int(w.frame.height*2);config.showsCursor=false
            action()
            for i in 0..<6 {
                guard let cg=try? await SCScreenshotManager.captureImage(contentFilter:filter,configuration:config) else{break}
                RuntimeEvidence.save(NSImage(cgImage:cg,size:w.frame.size),name:label+"-"+String(i))
                await wait(25)
            }
        }
        let prefs=AppPreferences.defaults
        prefs.set(false,forKey:"globalNewNote")
        prefs.set(true,forKey:"companionCat")
        _=app.store.transaction(first.id){$0.text="今日清单\n☐ 读两章书\n☐ 整理桌面";$0.color="sage";$0.dueAt=Date().addingTimeInterval(1200)}
        first.editor.string=first.note.text;first.apply();app.updateCat();await wait(180);snap("01-paper-cat",first)
        app.createNote(nil);guard let second=app.controllers.values.first(where:{$0.id != first.id}),let w=second.window,let origin=first.window?.frame else{return}
        _=app.store.transaction(second.id){$0.text="下一件事";$0.animal=2;$0.color="apricot"}
        second.editor.string=second.note.text;second.apply();second.setLifted(true)
        for i in 0..<4 {w.setFrameOrigin(CGPoint(x:origin.minX+origin.width-40-CGFloat(i)*23,y:origin.midY));second.projectShadow();await wait(50);snap("02-shadow-\(i)",first)}
        second.projectShadow(clear:true);second.setLifted(false)
        await movieFrames("05-pin",second){second.togglePin()}
        await movieFrames("06-arrival",second){second.settleAnimation("arrival")}
        var screens=[[String:Any]]()
        for screen in NSScreen.screens {
            app.gather(on:screen);await wait(450)
            screens.append(["target":screen.localizedName,"allOnTarget":app.controllers.values.allSatisfy{$0.window?.screen?.radishID==screen.radishID},"allOnActiveSpace":app.controllers.values.allSatisfy{$0.window?.isOnActiveSpace==true}])
            app.undoGather()
        }
        prefs.set("zodiac",forKey:"desktopStyle");app.appearanceChanged()
        for (label,size) in [("wide",CGSize(width:330,height:150)),("standard",CGSize(width:245,height:240)),("tall",CGSize(width:216,height:312))] {
            let sheet=NSImage(size:CGSize(width:4*(size.width+8),height:3*(size.height+8)))
            for i in 0..<12 {
                _=app.store.transaction(first.id){$0.animal=i;$0.text=AnimalPaper.names[i]+" · 今日清单";$0.dueAt=nil}
                first.editor.string=first.note.text;first.apply()
                first.window?.setContentSize(size);first.layout();await wait(28)
                if let img=RuntimeEvidence.image(first.paper) {sheet.lockFocus();img.draw(at:CGPoint(x:(size.width+8)*CGFloat(i%4),y:(size.height+8)*CGFloat(2-i/4)),from:.zero,operation:.sourceOver,fraction:1);sheet.unlockFocus()}
            }
            RuntimeEvidence.save(sheet,name:"03-zodiac-"+label)
        }
        try? JSONSerialization.data(withJSONObject:screens,options:.prettyPrinted).write(to:RuntimeEvidence.folder!.appendingPathComponent("two-displays.json"))
        _=app.store.transaction(first.id){$0.animal=3;$0.text="今天的计划"}
        first.editor.string=first.note.text;first.apply();first.applyTextStyle(force:true)
        second.togglePin()
        let area=w.screen!.visibleFrame
        first.window?.setFrame(CGRect(x:area.midX-210,y:area.midY,width:216,height:180),display:true)
        w.setFrame(CGRect(x:area.midX+20,y:area.midY,width:216,height:180),display:true)
        first.show(focus:true)
        app.physics.begin(first,time:ProcessInfo.processInfo.systemUptime)
        for i in 0..<8 {
            app.physics.target(CGPoint(x:area.midX-190+CGFloat(i)*11,y:area.midY),time:ProcessInfo.processInfo.systemUptime);await wait(35)
            let sheet=NSImage(size:CGSize(width:614,height:200))
            sheet.lockFocus()
            NSColor(hex:0x34454A).setFill();CGRect(origin:.zero,size:sheet.size).fill()
            for c in [first,second] {if let img=RuntimeEvidence.image(c.paper),let f=c.window?.frame {img.draw(at:CGPoint(x:f.minX-area.midX+212,y:f.minY-area.midY+4),from:.zero,operation:.sourceOver,fraction:1)}}
            sheet.unlockFocus();RuntimeEvidence.save(sheet,name:"08-bump-"+String(i))
        }
        await wait(240);app.physics.release(time:ProcessInfo.processInfo.systemUptime);await wait(450);app.physics.stop()
        prefs.set("paper",forKey:"desktopStyle");app.appearanceChanged();app.updateCat()
        await movieFrames("07-burn",second){app.abandon(second.id)}
        await wait(850);app.undoAbandon()
        let safety:[String:Any]=["backgroundOnly":backgroundOnly,"active":NSApp.isActive,
                                  "keyWindow":NSApp.keyWindow != nil,"testWindowAcceptsFocus":w.canBecomeKey]
        try? JSONSerialization.data(withJSONObject:safety,options:.sortedKeys).write(to:RuntimeEvidence.folder!.appendingPathComponent("background.json"))
        RuntimeEvidence.save(RuntimeEvidence.image(first.paper)!,name:"04-restored-paper")
    }
}

extension DeskDemo {
    // Entry guard above requires an isolated store and capture folder. Only synthetic note content is sampled.
    @MainActor static func companions(_ app:AppDelegate,first:NoteWindowController) async {
        guard let folder=RuntimeEvidence.folder,let screen=first.window?.screen else{return}
        func wait(_ ms:UInt64) async {try? await Task.sleep(nanoseconds:ms*1_000_000)}
        func snap(_ name:String,_ view:NSView) {
            if let img=RuntimeEvidence.image(view){RuntimeEvidence.save(img,name:name)}
        }
        let prefs=AppPreferences.defaults
        prefs.set(false,forKey:"globalNewNote")
        prefs.set("paper",forKey:"desktopStyle");prefs.set(true,forKey:"companionCat")
        let area=screen.visibleFrame
        let start=CGRect(x:area.minX+80,y:area.midY,width:280,height:205)
        app.createNote(nil)
        guard let second=app.controllers.values.first(where:{$0 !== first}),let w=first.window,let neighbor=second.window else{return}
        _=app.store.transaction(first.id){$0.text="写一张阅读清单\n• 重读喜欢的一章";$0.color="cream";$0.dueAt=nil;$0.pinned=true}
        _=app.store.transaction(second.id){$0.text="整理读书笔记";$0.pinned=true;$0.dueAt=Date().addingTimeInterval(-3600)}
        first.editor.string=first.note.text;second.editor.string=second.note.text
        w.setFrame(start,display:true);neighbor.setFrame(start.offsetBy(dx:310,dy:0),display:true)
        first.show(focus:true);app.catHost=first.id;app.appearanceChanged();await wait(300)
        var result=[String:Any]()
        // Move the actual WindowServer pointer, with no clicks or global keystrokes.
        let oldCursor=CGEvent(source:nil)?.location
        func move(_ c:NoteWindowController,_ p:CGPoint) {
            guard let window=c.window else{return}
            let loc=window.convertPoint(toScreen:c.paper.convert(p,to:nil))
            let global=CGPoint(x:loc.x,y:(NSScreen.screens.first?.frame.maxY ?? 0)-loc.y)
            CGEvent(mouseEventSource:nil,mouseType:.mouseMoved,mouseCursorPosition:global,mouseButton:.left)?.post(tap:.cghidEventTap)
        }
        let zone=first.paper.catZone,otherZone=second.paper.catZone
        move(second,CGPoint(x:otherZone.midX,y:otherZone.midY));await wait(260)
        result["hoverOtherPaper"]=second.hovered
        result["pointerLeavesHostInPlace"]=app.catHost==first.id && !second.paper.catHere
        move(first,CGPoint(x:zone.midX-12,y:zone.midY));await wait(180)
        result["swatOnResidentPaper"]=first.paper.cat.pounces>0 && first.paper.cat.pose == .swat && app.catHost==first.id
        snap("swat",first.paper)
        await wait(680)
        move(first,CGPoint(x:zone.midX+18,y:zone.midY));await wait(140)
        result["secondSwat"]=first.paper.cat.pounces>=2
        if let oldCursor {CGEvent(mouseEventSource:nil,mouseType:.mouseMoved,mouseCursorPosition:oldCursor,mouseButton:.left)?.post(tap:.cghidEventTap)}
        for breed in CatBreed.allCases {
            prefs.set(breed.rawValue,forKey:"catBreed");app.appearanceChanged();await wait(260)
            snap("cat-"+breed.rawValue,first.paper)
        }
        result["catClearOfEditor"]=first.paper.catHere && !first.scroll.frame.intersects(first.paper.cat.frame)
        result["catHitPassesThrough"]=first.paper.cat.hitTest(.zero)==nil
        // Observe the normal randomized rest timer twice without advancing its clock.
        func follow(_ label:String,source:NoteWindowController,dest:NoteWindowController) async {
            let begin=CACurrentMediaTime()
            while app.catTrip==nil && CACurrentMediaTime()-begin<21 {await wait(55)}
            guard let trip=app.catTrip else {result[label+"Started"]=false;return}
            result[label+"IsWalk"]=trip.walk;result[label+"WaitSeconds"]=CACurrentMediaTime()-begin
            let world=w.frame.union(neighbor.frame).insetBy(dx:-12,dy:-70)
            var samples=[[Double]]()
            while app.catTrip===trip && CACurrentMediaTime()-trip.started<6 {
                let box=trip.carrier.frame
                samples.append([CACurrentMediaTime()-trip.started,box.midX,box.midY])
                let canvas=NSImage(size:world.size)
                canvas.lockFocus()
                NSColor(hex:0xE6E5DD).setFill();CGRect(origin:.zero,size:world.size).fill()
                for (win,view) in [(w,first.paper as NSView),(neighbor,second.paper as NSView),(trip.carrier,trip.pet as NSView)] {
                    if let img=RuntimeEvidence.image(view) {img.draw(in:win.frame.offsetBy(dx:-world.minX,dy:-world.minY))}
                }
                canvas.unlockFocus();RuntimeEvidence.save(canvas,name:label+String(format:"-%03d",samples.count))
                await wait(75)
            }
            result[label+"Trace"]=samples
            result[label+"Landed"]=app.catHost==dest.id && dest.paper.catHere && !source.paper.catHere
            result[label+"ClickThrough"]=trip.carrier.ignoresMouseEvents && !trip.carrier.canBecomeKey
        }
        await follow("jump",source:first,dest:second)
        w.setFrameOrigin(CGPoint(x:neighbor.frame.minX-w.frame.width+16,y:neighbor.frame.minY))
        await follow("walk",source:second,dest:first)
        // A stacked pair also uses the outside edge. Remove the destination mid-trip to verify cleanup.
        neighbor.setFrameOrigin(CGPoint(x:w.frame.minX,y:w.frame.minY-w.frame.height-30))
        app.startCatTrip()
        if let vertical=app.catTrip {
            result["verticalUsesGravity"]=vertical.fall != nil
            await wait(850);neighbor.orderOut(nil);await wait(180)
            result["hiddenTargetCannotSupportCat"]=vertical.fall?.caught?.id != second.id
            neighbor.orderFront(nil)
        }
        prefs.set(true,forKey:"reduceMotion");app.appearanceChanged()
        result["reducedMotionStopsRoaming"]=app.catWalkTimer==nil && app.catTrip==nil
        prefs.set(false,forKey:"reduceMotion");app.appearanceChanged()
        result["roamingResumes"]=app.catWalkTimer != nil
        _=app.focus.change{$0.pinned=false;$0.monitor=false;$0.systemReminders=false}
        first.startPlan(minutes:25,rounds:2);await wait(300)
        result["ribbonVisible"]=(!first.ribbon.isHidden && app.focus.state.taskID==first.id && app.focus.state.running)
        snap("inline-focus",first.paper)
        second.startPlan(minutes:25,rounds:1);await wait(120)
        result["ribbonMoved"]=first.ribbon.isHidden && !second.ribbon.isHidden && app.focus.state.taskID==second.id
        app.focus.endTask()
        _=app.store.transaction(second.id){$0.pinned=false}
        _=app.store.transaction(first.id){$0.pinned=false}
        prefs.set("zodiac",forKey:"desktopStyle");app.appearanceChanged()
        // Park eighteen additional real windows outside the throw path.
        var parked=[UUID:CGPoint]()
        for index in 0..<18 {
            var note=Note();note.text="静置验收纸";note.animal=index%12
            note.frame=CGRect(x:area.minX+20+CGFloat(index)*9,y:area.minY+15,width:230,height:155)
            app.store.notes.append(note)
            let c=NoteWindowController(note:note,app:app);app.controllers[note.id]=c;c.show()
            parked[note.id]=c.window?.frame.origin
        }
        app.store.changed(immediate:true)
        w.setFrame(start,display:true);let otherFrame=start.offsetBy(dx:304,dy:0)
        neighbor.setFrame(otherFrame,display:true);first.show(focus:true);await wait(500)
        // Native grab-strip handlers, real windows and run-loop timer. No per-frame screenshot work.
        let down=w.convertPoint(toScreen:first.edge.convert(CGPoint(x:20,y:12),to:nil))
        func dragEvent(_ type:NSEvent.EventType,offset:CGFloat)->NSEvent {
            let p=w.convertPoint(fromScreen:CGPoint(x:down.x+offset,y:down.y))
            return NSEvent.mouseEvent(with:type,location:p,modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:w.windowNumber,context:nil,eventNumber:0,clickCount:1,pressure:0.8)!
        }
        first.edge.mouseDown(with:dragEvent(.leftMouseDown,offset:0))
        for i in 1...10 {
            first.edge.mouseDragged(with:dragEvent(.leftMouseDragged,offset:CGFloat(i)*8))
            await wait(16)
        }
        first.edge.mouseUp(with:dragEvent(.leftMouseUp,offset:80))
        let released=w.frame.minX,contact=neighbor.frame.minX
        var path=[[Double]]();let begun=ProcessInfo.processInfo.systemUptime
        for _ in 0..<180 {
            await wait(16)
            path.append([ProcessInfo.processInfo.systemUptime-begun,w.frame.minX,neighbor.frame.minX])
            if !app.physics.isRunning {break}
        }
        result["visibleWindows"]=app.controllers.values.filter{$0.window?.isVisible==true}.count
        result["stationaryNeighbors"]=parked.filter{app.controllers[$0.key]?.window?.frame.origin==$0.value}.count
        result["samplesSecondsAndWindowXs"]=path
        result["sourceAfterReleasePoints"]=w.frame.minX-released
        result["neighborAfterReleasePoints"]=neighbor.frame.minX-contact
        result["neighborTotalPoints"]=neighbor.frame.minX-otherFrame.minX
        result["settled"] = !app.physics.isRunning
        result["neighborSavedAtRest"]=second.note.frame.origin==neighbor.frame.origin
        if let json=try? JSONSerialization.data(withJSONObject:result,options:[.prettyPrinted,.sortedKeys]) {
            try? json.write(to:folder.appendingPathComponent("companions.json"),options:.atomic)
        }
    }
}
