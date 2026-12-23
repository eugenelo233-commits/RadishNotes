import AppKit
import SwiftUI

extension DeskDemo {
    // Synthetic notes only. Runs the shipped NSMenuItem actions on the real
    // displays, without activating the application or using the system pointer.
    @MainActor static func gatherChecks(_ app:AppDelegate,first a:NoteWindowController) async {
        guard backgroundOnly,Bundle.main.object(forInfoDictionaryKey:"RadishRequiresIsolatedData") as? Bool==true,
              let dir=RuntimeEvidence.folder,let screen=NSScreen.screens.first else{return}
        let prefs=AppPreferences.defaults
        prefs.set("paper",forKey:"desktopStyle");prefs.set(false,forKey:"companionCat")
        prefs.set(false,forKey:"globalNewNote");prefs.set(false,forKey:"notesOnAllDesktops")
        let screens=NSScreen.screens
        var checks=[String:Bool](),observations=[[String:Any]]()
        func wait(_ ms:UInt64) async {try? await Task.sleep(nanoseconds:ms*1_000_000)}
        func record(_ label:String,_ target:NSScreen) {
            let ids=AppDelegate.onscreenWindowIDs(),windows=app.controllers.values
            let visible=windows.filter{$0.gatherVisible(on:target,ids:ids)}.count
            let physical=windows.filter{$0.onDisplay(target)}.count
            let current=windows.filter{$0.window?.isOnActiveSpace==true}.count
            let listed=windows.filter{ids.contains($0.window?.windowNumber ?? -1)}.count
            observations.append(["step":label,"screen":target.localizedName,"onDisplay":physical,"onActiveSpace":current,"onscreenIDs":listed,"confirmed":visible,"total":windows.count,"warning":app.gatherProblem ?? ""])
            checks[label]=visible==13 && app.gatherProblem==nil
        }
        func snap(_ name:String,_ view:NSView) {
            if let image=RuntimeEvidence.image(view){RuntimeEvidence.save(image,name:name)}
        }
        func perform(_ target:NSScreen,explicit:Bool) {
            let menu=NSMenu();app.menuDisplayKey=target.gatherKey;app.rebuildStatusMenu(menu)
            app.menuDisplayKey=nil
            let choices=explicit && screens.count>1 ? menu.item(withTitle:"集中到指定屏幕")?.submenu:menu
            if let choices,let i=choices.items.firstIndex(where:{$0.representedObject as? String==target.gatherKey}) {
                choices.performActionForItem(at:i)
            }
        }
        func finish() async {
            let deadline=Date().addingTimeInterval(5)
            while (app.focus.isReconciling || app.scheduler.isReconciling) && Date()<deadline {await wait(50)}
            let data:[String:Any]=["checks":checks,"observations":observations,"separateSpaces":NSScreen.screensHaveSeparateSpaces,"syntheticNotes":true,"keyboardFocus":NSApp.isActive]
            try? JSONSerialization.data(withJSONObject:data,options:[.prettyPrinted,.sortedKeys]).write(to:dir.appendingPathComponent("gather.json"),options:.atomic)
            RunLoop.main.perform {NSApp.terminate(nil)}
        }
        let samples=["周五的提案\n☐ 对一遍预算\n☐ 把初稿发给小组","英语听力 · 第 8 课\n听两遍，记下三个短语","回家路上\n☐ 买牛奶和青菜","灵感随手记\n给窗台添一盆薄荷","约设计评审","午休读完第三章","周六去公园","明天要带的东西","看展览","周报","修剪绿萝","练习速写","定稿"]
        let categories:[NoteCategory]=[.work,.study,.life,.unfiled,.work,.study,.life,.unfiled,.life,.work,.life,.study,.work]
        var values=[Note]()
        for i in samples.indices {
            let display=screens[i%screens.count],area=display.visibleFrame
            var n=i==0 ? a.note:Note()
            n.frame=CGRect(x:area.minX+22+CGFloat(i%4)*292,y:area.maxY-224-CGFloat(i/4)*206,width:276,height:196)
            n.text=samples[i];n.draft=false;n.pinned=false;n.animal=i%12
            n.color=["apricot","sage","blue","cream"][i%4]
            n.category=categories[i]
            if i==12 {n.setCompleted(true,at:Date())}
            values.append(n)
        }
        var archived=Note();archived.text="收起来的待办";archived.archived=true;values.append(archived)
        guard app.store.replaceNotes(values) else{await finish();return}
        a.editor.string=a.note.text;a.window?.setFrame(a.note.frame,display:true)
        for n in values where !n.archived {
            let c=app.controllers[n.id] ?? NoteWindowController(note:n,app:app)
            app.controllers[c.id]=c;c.apply();c.show();c.rememberHome()
        }
        app.store.flush();await wait(440)
        let last=screens.last ?? screen
        if let seconds=Int(ProcessInfo.processInfo.environment["RADISH_WAIT_FOR_SPACE"] ?? ""),seconds>0 {
            let initial=AppDelegate.onscreenWindowIDs()
            checks["initialWindowsListed"]=app.controllers.values.allSatisfy{initial.contains($0.window!.windowNumber)}
            var changed=false
            let hub=NSWorkspace.shared.notificationCenter
            let token=hub.addObserver(forName:NSWorkspace.activeSpaceDidChangeNotification,object:nil,queue:.main){_ in changed=true}
            let end=Date().addingTimeInterval(TimeInterval(min(seconds,180)))
            while !changed && Date()<end {await wait(160)}
            hub.removeObserver(token)
            await wait(610)
            let visible=AppDelegate.onscreenWindowIDs()
            checks["observedSpaceChange"]=changed
            checks["lostFromSpace"]=app.controllers.values.allSatisfy{!visible.contains($0.window!.windowNumber)}
            if changed {
                perform(last,explicit:true);await wait(1200);record("afterObservedSpaceChange",last)
            }
            await finish();return
        }
        // Force a missing window in the interval before verification. This is
        // a recovery-path test, independent from the actual Space change above.
        let original=app.controllers.mapValues{$0.window!.frame}
        let oldHost=a.window!,editor=a.editor
        a.editor.setSelectedRange(NSRange(location:1,length:2))
        prefs.set(true,forKey:"notesOnAllDesktops");app.appearanceChanged()
        app.toggleVisibility()
        perform(last,explicit:true)
        await wait(55)
        oldHost.orderOut(nil)
        await wait(920)
        record("explicitMenuRecovery",last)
        checks["retrySameEditor"]=a.window !== oldHost && editor === a.editor && editor.selectedRange()==NSRange(location:1,length:2) && editor.window===a.window
        checks["hiddenCompletedNotArchived"] = !app.hidden && app.controllers[values[12].id]?.note.completed==true && app.controllers[archived.id]==nil
        checks["settlesAsSingleSpace"] = !AppPreferences.notesOnAllDesktops && app.controllers.values.allSatisfy{!$0.window!.collectionBehavior.contains(.moveToActiveSpace) && !$0.window!.collectionBehavior.contains(.canJoinAllSpaces)}
        let choices=a.categoryMenu().submenu!
        choices.performActionForItem(at:choices.indexOfItem(withTitle:"学习"))
        app.undoGather();await wait(200)
        checks["undoHiddenAndScope"]=app.hidden && AppPreferences.notesOnAllDesktops && app.controllers.values.allSatisfy{!$0.window!.isVisible && $0.window!.collectionBehavior.contains(.canJoinAllSpaces)}
        checks["undoFramesOnly"]=a.note.category == .study && app.controllers.allSatisfy{original[$0.key]==$0.value.window?.frame}
        app.toggleVisibility()
        for target in screens {
            perform(target,explicit:false);await wait(980)
            record("directMenu-"+target.localizedName,target)
            checks["home-"+target.localizedName]=app.controllers.values.allSatisfy{$0.note.homeDisplay==target.radishID && $0.note.temporaryDisplay==nil}
        }
        let frame=a.window!.frame
        let panel=ToastPanel(contentRect:CGRect(x:last.visibleFrame.minX+40,y:last.visibleFrame.minY+60,width:404,height:381),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.ignoresMouseEvents=true;panel.isReleasedWhenClosed=false;panel.level=NoteWindowController.desktopLevel
        let view=NSHostingView(rootView:DesktopIndex(store:app.store,reveal:{_ in},dismiss:{}))
        panel.contentView=view;panel.orderFront(nil)
        app.archiveWindow=panel
        app.gatherFromArchive();await wait(980)
        record("fromManager",last)
        checks["alreadyOnTargetUnchanged"]=a.window?.frame==frame
        _=app.store.categorize(a.id,as:.work)
        await wait(240)
        snap("category-index",view);panel.orderOut(nil);app.archiveWindow=nil
        snap("category-paper",a.paper)
        prefs.set("zodiac",forKey:"desktopStyle");app.appearanceChanged();await wait(260)
        if let b=app.controllers[values[1].id] {snap("category-zodiac",b.paper)}
        let reload=NoteStore(directory:app.store.directory)
        checks["categoriesOnDisk"]=(try? reload.load())==true && reload.notes.map(\.category)==values.map(\.category)
        // Keep the background QA sheets away from the user's work. Exercise
        // the preview level on one noninteractive window behind ordinary work.
        a.showingGatherPreview=true;a.updateWindowLevel();a.window?.orderBack(nil)
        checks["normalLevelDuringPreview"]=a.window?.level == .normal && !a.note.pinned && app.gatherToken != nil
        await wait(4500)
        checks["desktopAfterTimeout"]=a.window?.level == NoteWindowController.desktopLevel && app.gatherToken==nil && !a.showingGatherPreview
        record("afterPreview",last)
        checks["doesNotActivate"] = !NSApp.isActive && NSApp.keyWindow==nil
        // A second failure after retry must not produce a success message or
        // switch off a previously enabled all-desktop preference.
        prefs.set(true,forKey:"notesOnAllDesktops");app.appearanceChanged()
        app.gather(on:last);a.window?.orderOut(nil);await wait(300);a.window?.orderOut(nil);await wait(560)
        checks["persistentFailureReported"]=app.gatherProblem?.contains("可见 12 张")==true && AppPreferences.notesOnAllDesktops
        app.undoGather()
        app.gather(on:screen);app.undoGather();await wait(780)
        checks["undoCancelsDeferredOrders"]=app.gatherToken==nil && AppPreferences.notesOnAllDesktops && a.window?.frame==frame
        await finish()
    }
}
