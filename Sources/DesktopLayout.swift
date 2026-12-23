import AppKit

extension NSScreen {
    var radishID: String? {
        guard let number = ScreenLayout.id(self), let uuid = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, uuid) as String
    }
}
extension NoteWindowController {
    var editableMinimum: CGSize {
        let font=FontBook.font(note.chineseFont,size:note.fontSize,chinese:true)
        let line=ceil(font.ascender-font.descender+font.leading)
        return CGSize(width:AppPreferences.zodiac ? 216 : 190,height:max(100, 70 + line + 8 + (AppPreferences.zodiac ? 26 : 0)))
    }
    func rememberHome(force:Bool=false) {
        // AppKit can emit a resize completion while rerouting a window to a
        // different display. That is not a new user-selected home display.
        guard pendingGatherFrame==nil,!applying,let w=window, let screen=w.screen, let key=screen.radishID else { return }
        if !force, let home=note.homeDisplay, !NSScreen.screens.contains(where:{$0.radishID==home}), screen.radishID==note.temporaryDisplay { captureFrame();return }
        let relative=w.frame.offsetBy(dx:-screen.visibleFrame.minX,dy:-screen.visibleFrame.minY)
        guard note.homeDisplay != key || note.homeRect != relative || note.temporaryDisplay != nil else { return }
        app.store.update(id) { $0.homeDisplay=key;$0.homeRect=relative;$0.temporaryDisplay=nil;$0.frame=w.frame;$0.screenID=ScreenLayout.id(screen) }
    }
    func reconcileScreen() {
        guard let w=window,!editor.hasMarkedText(), !gestureBusy else {return}
        if note.homeDisplay == nil { rememberHome(); return }
        if let home=NSScreen.screens.first(where:{$0.radishID==note.homeDisplay}), let relative=note.homeRect {
            let target=relative.offsetBy(dx:home.visibleFrame.minX,dy:home.visibleFrame.minY)
            w.setFrame(ScreenLayout.fit(target,in:[home.visibleFrame],minimum:editableMinimum),display:true)
            if note.temporaryDisplay != nil { app.store.update(id){$0.temporaryDisplay=nil} }
        } else if let fallback=w.screen ?? NSScreen.screens.first {
            w.setFrame(ScreenLayout.fit(w.frame,in:[fallback.visibleFrame],minimum:editableMinimum),display:true)
            if note.temporaryDisplay != fallback.radishID { app.store.update(id){$0.temporaryDisplay=fallback.radishID} }
        }
        captureFrame()
    }
}
extension AppDelegate {
    @objc func scheduleScreenRepair() {
        endGatherPreview()
        screenRepair?.cancel()
        let work=DispatchWorkItem { [weak self] in
            guard let self else{return}
            physics.stop()
            for c in controllers.values { c.reconcileScreen() }
            if controllers.values.contains(where:{$0.gestureBusy || $0.editor.hasMarkedText()}) {scheduleScreenRepair()}
        }
        screenRepair=work;DispatchQueue.main.asyncAfter(deadline:.now()+0.65,execute:work)
    }
}
