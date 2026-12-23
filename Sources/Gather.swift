import AppKit

extension NSScreen {
    var gatherKey:String {radishID ?? "display-\(ScreenLayout.id(self) ?? 0)"}
    static func gatherTarget(_ key:String)->NSScreen? {screens.first{$0.gatherKey==key}}
}

// Only keep geometry in the undo record. In particular, never restore old text,
// categories, deadlines, task state or ordering over changes made after a move.
struct GatherPosition {
    let frame:CGRect
    let screenID:UInt32?
    let home:String?
    let relative:CGRect?
    let temporary:String?
    init(_ n:Note,actual:CGRect) {
        frame=actual;screenID=n.screenID;home=n.homeDisplay;relative=n.homeRect;temporary=n.temporaryDisplay
    }
    init(_ rect:CGRect,on screen:NSScreen) {
        frame=rect;screenID=ScreenLayout.id(screen);home=screen.radishID;temporary=nil
        relative=rect.offsetBy(dx:-screen.visibleFrame.minX,dy:-screen.visibleFrame.minY)
    }
}

struct GatherSnapshot {
    let positions:[UUID:GatherPosition]
    let all:Bool
    let hidden:Bool
}

enum GatherLayout {
    // Keep every overlap and offset when the group fits, even if the original
    // placement was off centre. If it spans displays, give each row a grab edge.
    static func frames(_ frames:[CGRect],in area:CGRect)->[CGRect] {
        guard !frames.isEmpty else{return []}
        let group=frames.reduce(CGRect.null){$0.union($1)}
        if group.width<=area.width && group.height<=area.height {
            let dx=max(area.minX-group.minX,min(0,area.maxX-group.maxX))
            let dy=max(area.minY-group.minY,min(0,area.maxY-group.maxY))
            return frames.map{$0.offsetBy(dx:dx,dy:dy)}
        }
        var rows=[[CGRect]](),width:CGFloat=0
        for var frame in frames {
            frame.size.width=min(frame.width,area.width)
            frame.size.height=min(frame.height,area.height)
            if rows.isEmpty || width+frame.width>area.width {
                rows.append([]);width=0
            }
            frame.origin.x=area.minX+width
            rows[rows.count-1].append(frame)
            width+=frame.width+8
        }
        let heights=rows.map{$0.map(\.height).max() ?? 0}
        var scale:CGFloat=1,offset:CGFloat=0
        for h in heights {
            if offset>0 {scale=min(scale,(area.height-h)/offset)}
            offset+=h+8
        }
        offset=0
        var result=[CGRect]()
        for (i,row) in rows.enumerated() {
            let top=area.maxY-floor(offset*scale)
            for var frame in row {frame.origin.y=top-frame.height;result.append(frame)}
            offset+=heights[i]+8
        }
        return result
    }
}

extension AppDelegate {
    private var menuScreen:NSScreen? {
        NSScreen.screens.first{$0.frame.contains(NSEvent.mouseLocation)} ?? status?.button?.window?.screen
    }
    func menuWillOpen(_ menu:NSMenu) {
        guard menu===status?.menu else{return}
        menuDisplayKey=menuScreen?.gatherKey
        if let action=menu.items.first(where:{$0.action == #selector(gatherFromMenu(_:))}),
           let key=menuDisplayKey,let screen=NSScreen.gatherTarget(key) {
            action.title="把便签集中到这里 · "+screen.localizedName
            action.representedObject=key
        }
    }
    func menuDidClose(_ menu:NSMenu) {
        if menu===status?.menu {menuDisplayKey=nil}
    }
    func addGatherCommands(to menu:NSMenu) {
        func entry(_ screen:NSScreen,here:Bool)->NSMenuItem {
            let label=(here ? "把便签集中到这里 · ":"")+screen.localizedName
            let action=item(label,#selector(gatherFromMenu(_:)))
            action.representedObject=screen.gatherKey
            action.isEnabled = !controllers.isEmpty
            action.toolTip="在这个屏幕的当前桌面显示所有未收起的便签，包括隐藏及已完成的便签。可撤销。"
            return action
        }
        let target=menuDisplayKey == nil ? menuScreen:menuDisplayKey.flatMap(NSScreen.gatherTarget)
        if let target {menu.addItem(entry(target,here:true))}
        if NSScreen.screens.count>1 || target==nil {
            let submenu=NSMenu()
            for screen in NSScreen.screens {submenu.addItem(entry(screen,here:false))}
            let choice=NSMenuItem(title:"集中到指定屏幕",action:nil,keyEquivalent:"")
            choice.submenu=submenu;choice.isEnabled = !controllers.isEmpty;menu.addItem(choice)
        }
        if let gatherProblem {
            let warning=NSMenuItem(title:gatherProblem,action:nil,keyEquivalent:"")
            warning.isEnabled=false;menu.addItem(warning)
        }
    }
    @objc func gatherFromMenu(_ sender:NSMenuItem) {
        // The status menu may already be closed by the time this action runs.
        let key=sender.representedObject as? String
        DispatchQueue.main.async { [weak self] in self?.gatherByKey(key) }
    }
    func gatherFromArchive() {
        let point=NSEvent.mouseLocation
        let underButton=archiveWindow?.frame.contains(point)==true ? NSScreen.screens.first{$0.frame.contains(point)}:nil
        gatherByKey((underButton ?? archiveWindow?.screen)?.gatherKey)
    }
    private func gatherByKey(_ key:String?) {
        guard let key,let screen=NSScreen.gatherTarget(key) else{
            gatherError("找不到目标屏幕，请重新选择");return
        }
        gather(on:screen)
    }
    private func gatherError(_ message:String,on screen:NSScreen?=nil) {
        gatherProblem=message
        guard let area=(screen ?? menuScreen)?.visibleFrame else{return}
        toast?.close();toast=UndoToast(frame:area,label:message)
    }
    func endGatherPreview() {
        guard gatherToken != nil else{return}
        gatherToken=nil
        for c in controllers.values where c.pendingGatherFrame != nil || c.gathering || c.showingGatherPreview {
            c.gathering=false;c.showingGatherPreview=false;c.applyDesktopBehavior();c.updateWindowLevel()
            c.pendingGatherFrame=nil
        }
    }
    private var gatherBusy:Bool {
        controllers.values.contains{$0.editor.hasMarkedText() || $0.gestureBusy || $0.tearing || $0.window?.inLiveResize==true}
    }
    // Persist once before applying the live frames. A failed write leaves all
    // windows, home displays and the previous undo intact.
    private func place(_ positions:[UUID:GatherPosition],movingTo target:NSScreen?=nil)->Bool {
        guard store.flush() else{return false}
        var notes=store.notes
        for i in notes.indices {
            guard !notes[i].archived,let p=positions[notes[i].id],let c=controllers[notes[i].id] else{continue}
            var n=notes[i]
            n.frame=ScreenLayout.fit(p.frame,in:target.map{[$0.visibleFrame]} ?? ScreenLayout.frames,minimum:c.editableMinimum)
            n.homeDisplay=p.home;n.homeRect=p.relative;n.temporaryDisplay=p.temporary
            n.screenID=n.frame==p.frame ? p.screenID:ScreenLayout.id(NSScreen.screens.first{$0.frame.contains(n.frame)})
            if n != notes[i] {n.updatedAt=now();n.revision+=1;notes[i]=n}
        }
        guard notes==store.notes || store.replaceNotes(notes) else{return false}
        for n in notes where !n.archived && positions[n.id] != nil {
            guard let c=controllers[n.id],let w=c.window else{continue}
            if let target {
                c.pendingGatherFrame=n.frame
                if (!w.isOnActiveSpace || w.screen?.gatherKey != target.gatherKey) && !w.isKeyWindow {w.orderOut(nil)}
                c.gathering=true;c.showingGatherPreview = !DeskDemo.backgroundOnly
                c.applyDesktopBehavior();c.updateWindowLevel()
            }
            if w.frame != n.frame {c.applying=true;w.setFrame(n.frame,display:true);c.applying=false}
        }
        return true
    }
    func gather(on requested:NSScreen) {
        guard let screen=NSScreen.gatherTarget(requested.gatherKey) else{gatherError("请重新选择显示器");return}
        guard !gatherBusy else{gatherError("请先结束选词或拖动，再集中便签",on:screen);return}
        let ids=store.notes.filter{!$0.archived}.map(\.id)
        guard !ids.isEmpty else{gatherError("桌面暂无便签",on:screen);return}
        guard ids.allSatisfy({controllers[$0]?.window != nil}) else{gatherError("便签窗口正在变化，请重试",on:screen);return}
        endGatherPreview();physics.stop()
        var saved=[UUID:GatherPosition]()
        let original=ids.compactMap {id -> CGRect? in
            guard let c=controllers[id],let w=c.window else{return nil}
            saved[id]=GatherPosition(c.note,actual:w.frame)
            return w.frame
        }
        let frames=GatherLayout.frames(original,in:screen.visibleFrame)
        let positions=Dictionary(uniqueKeysWithValues:zip(ids,frames.map{GatherPosition($0,on:screen)}))
        guard place(positions,movingTo:screen) else{gatherError("未能保存布局，便签仍在原位",on:screen);return}
        gatherUndo=GatherSnapshot(positions:saved,all:AppPreferences.notesOnAllDesktops,hidden:hidden)
        let token=UUID()
        gatherToken=token;hidden=false;gatherProblem=nil
        toast?.close()
        if NSApp.isHidden && !DeskDemo.backgroundOnly {NSApp.unhideWithoutActivation()}
        for id in ids {controllers[id]?.frontForGather()}
        verifyGather(ids,on:screen.gatherKey,token:token,stage:.ordered)
    }
    private enum GatherStage {case ordered,retried,settled}
    // Ordering a window across Spaces is asynchronous. Do not use its saved
    // coordinates or NSWindow.isVisible alone as evidence of a successful move.
    private func verifyGather(_ ids:[UUID],on key:String,token:UUID,stage:GatherStage) {
        DispatchQueue.main.asyncAfter(deadline:.now()+(stage == .retried ? 0.26:0.16)) { [weak self] in
            guard let self,self.gatherToken==token else{return}
            guard let screen=NSScreen.gatherTarget(key) else{
                endGatherPreview();gatherError("屏幕已断开，请重新选择");return
            }
            let targets=ids.compactMap{self.controllers[$0]}
            let visible=Self.onscreenWindowIDs()
            let onScreen=targets.filter{$0.onDisplay(screen)}
            let missing=targets.filter{!$0.gatherVisible(on:screen,ids:visible)}
            if stage == .ordered && !missing.isEmpty {
                for c in missing where !c.gestureBusy && !c.editor.hasMarkedText() && c.window?.isKeyWindow != true {
                    c.rehostForGather();c.frontForGather()
                }
                verifyGather(ids,on:key,token:token,stage:.retried)
                return
            }
            if stage != .settled && missing.isEmpty {
                // Return to stationary placement, then recheck. The preference
                // remains intact until both the move and the new scope work.
                for c in targets {
                    c.gathering=false
                    c.applyDesktopBehavior(allDesktops:false)
                }
                verifyGather(ids,on:key,token:token,stage:.settled)
                return
            }
            let count=targets.count
            guard count>0 else{endGatherPreview();return}
            let message:String
            if missing.isEmpty {
                if AppPreferences.notesOnAllDesktops {AppPreferences.defaults.set(false,forKey:"notesOnAllDesktops")}
                message="已集中 \(count) 张到 \(screen.localizedName)" + (targets.contains{$0.showingGatherPreview && !$0.note.pinned} ? " · 5 秒后回到桌面":"")
            } else {
                targets.forEach{$0.gathering=false}
                message="\(screen.localizedName) 上 \(onScreen.count)/\(count) 张，当前桌面可见 \(count-missing.count) 张，请在普通桌面重试"
                gatherProblem=message
            }
            controllers.values.forEach{$0.applyDesktopBehavior()}
            targets.forEach{$0.pendingGatherFrame=nil}
            updateCat()
            toast?.close()
            toast=UndoToast(frame:screen.visibleFrame,label:message){[weak self] in self?.undoGather()}
            DispatchQueue.main.asyncAfter(deadline:.now()+5){[weak self] in
                guard self?.gatherToken==token else{return}
                self?.endGatherPreview()
            }
        }
    }
    static func onscreenWindowIDs()->Set<Int> {
        let list=CGWindowListCopyWindowInfo(.optionOnScreenOnly,kCGNullWindowID) as? [[String:Any]] ?? []
        return Set(list.compactMap{row in
            guard (row[kCGWindowOwnerPID as String] as? Int32)==getpid() else{return nil}
            return row[kCGWindowNumber as String] as? Int
        })
    }
    @objc func undoGather() {
        guard let saved=gatherUndo else{return}
        guard !gatherBusy else{gatherError("请先结束选词或拖动，再撤销集中");return}
        physics.stop()
        guard place(saved.positions) else{gatherError("未能保存布局，请稍后撤销集中");return}
        endGatherPreview()
        AppPreferences.defaults.set(saved.all,forKey:"notesOnAllDesktops")
        for c in controllers.values {c.applyDesktopBehavior()}
        if hidden != saved.hidden {toggleVisibility()}
        gatherUndo=nil;gatherProblem=nil;toast?.close();updateCat()
    }
}

extension NoteWindowController {
    fileprivate func frontForGather() {
        guard let w=window else{return}
        if w.isMiniaturized {w.deminiaturize(nil)}
        if DeskDemo.backgroundOnly {w.orderFront(nil)} else {w.orderFrontRegardless()}
        if let desired=pendingGatherFrame, w.frame != desired {w.setFrame(desired,display:true)}
    }
    func onDisplay(_ screen:NSScreen)->Bool {
        guard let w=window else{return false}
        return w.screen?.gatherKey==screen.gatherKey && screen.visibleFrame.insetBy(dx:-1,dy:-1).contains(w.frame)
    }
    func gatherVisible(on screen:NSScreen,ids:Set<Int>)->Bool {
        guard let w=window else{return false}
        return onDisplay(screen) && w.isVisible && w.isOnActiveSpace && ids.contains(w.windowNumber)
    }
}
