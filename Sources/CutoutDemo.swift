import AppKit
import ScreenCaptureKit

extension DeskDemo {
    // Called only from the isolated, opt-in DeskDemo entry.
    @MainActor static func cutouts(_ app:AppDelegate,first:NoteWindowController) async {
        guard let folder=RuntimeEvidence.folder,let screen=first.window?.screen else{return}
        func wait(_ ms:UInt64) async {try? await Task.sleep(nanoseconds:ms*1_000_000)}
        func snap(_ name:String,_ view:NSView){if let img=RuntimeEvidence.image(view){RuntimeEvidence.save(img,name:name)}}
        func windowShot(_ name:String,_ win:NSWindow) async {
            guard CGPreflightScreenCaptureAccess(),let content=try? await SCShareableContent.current,
                  let match=content.windows.first(where:{$0.windowID==CGWindowID(win.windowNumber)}) else{return}
            let cfg=SCStreamConfiguration();cfg.width=Int(win.frame.width*2);cfg.height=Int(win.frame.height*2);cfg.showsCursor=false
            let filter=SCContentFilter(desktopIndependentWindow:match)
            if let image=try? await SCScreenshotManager.captureImage(contentFilter:filter,configuration:cfg) {
                RuntimeEvidence.save(NSImage(cgImage:image,size:win.frame.size),name:name+"-window")
            }
        }
        var results=[String:Any]()
        let prefs=AppPreferences.defaults
        prefs.set(false,forKey:"globalNewNote");prefs.set("paper",forKey:"desktopStyle");prefs.set(true,forKey:"companionCat")
        app.createNote(nil)
        guard let second=app.controllers.values.first(where:{$0 !== first}),let w=first.window,let other=second.window else{return}
        for (c,text) in [(first,"阅读清单\n• 读完第二章"),(second,"购物清单\n☐ 牛奶\n☐ 苹果")] {
            _=app.store.transaction(c.id){$0.text=text};c.editor.string=text;c.apply()
        }
        let area=screen.visibleFrame
        let origin=CGRect(x:area.minX+100,y:area.midY+150,width:270,height:169)
        w.setFrame(origin,display:true);other.setFrame(origin.offsetBy(dx:35,dy:-300),display:true)
        if !backgroundOnly {
            let menu=NSMenu();app.rebuildStatusMenu(menu);menu.performActionForItem(at:0);await wait(450)
            if let index=app.inspectorWindows["desktopIndex"],let view=index.contentView {
                results["indexVisible"]=index.isVisible
                snap("desktop-index",view);await windowShot("desktop-index",index)
                func field(in v:NSView)->NSTextField? {
                    if let f=v as? NSTextField,f.isEditable{return f}
                    for child in v.subviews {if let f=field(in:child){return f}}
                    return nil
                }
                if let search=field(in:view) {
                    index.makeFirstResponder(search)
                    if let editor=search.currentEditor() as? NSTextView {
                        editor.insertText("牛奶",replacementRange:editor.selectedRange());await wait(180)
                        snap("index-search",view);await windowShot("index-search",index)
                        editor.insertNewline(nil);await wait(250)
                        results["returnRevealedMatch"] = !index.isVisible && other.isKeyWindow
                    }
                }
                index.orderOut(nil)
            }
        }
        for breed in CatBreed.allCases {
            prefs.set(breed.rawValue,forKey:"catBreed");app.catHost=first.id;app.appearanceChanged();await wait(100)
            snap("cat-"+breed.rawValue,first.paper)
        }
        prefs.set("ragdoll",forKey:"catBreed")
        for (label,dx) in [("catch",CGFloat(35)),("miss",min(area.width-420,CGFloat(640)))] {
            other.setFrame(origin.offsetBy(dx:dx,dy:-300),display:true)
            app.catHost=first.id;app.appearanceChanged();app.startCatTrip()
            guard let trip=app.catTrip,let fall=trip.fall else{results[label+"Started"]=false;continue}
            var rows=[[String:Any]](),caughtAtEdge=false
            // Recompose only our real test windows; keep the complete display height to show re-entry.
            let world=CGRect(x:origin.minX-56,y:screen.frame.minY,width:other.frame.maxX-origin.minX+112,height:screen.frame.height)
            let scale=min(1,650/world.height)
            while app.catTrip===trip && CACurrentMediaTime()-trip.started<12 {
                let box=trip.carrier.frame
                rows.append(["t":CACurrentMediaTime()-trip.started,"x":fall.center.x,"y":fall.center.y,"phase":String(describing:fall.stage),"wraps":fall.wraps])
                if fall.stage == .hang,let ledge=fall.caught {
                    let offset=CatCutout.clawOffset(trip.pet.frame.size,left:trip.pet.facingLeft)
                    let tipX=box.minX+trip.pet.frame.midX+offset.x
                    caughtAtEdge=ledge.id==second.id && abs(tipX-second.catLedge.edge(left:fall.left))<=1
                }
                let canvas=NSImage(size:CGSize(width:world.width*scale,height:world.height*scale))
                canvas.lockFocus();NSColor(hex:0xE6E4DC).setFill();CGRect(origin:.zero,size:canvas.size).fill()
                for (window,v) in [(w,first.paper as NSView),(other,second.paper as NSView),(trip.carrier,trip.carrier.contentView!)] where window.isVisible {
                    let f=window.frame.offsetBy(dx:-world.minX,dy:-world.minY)
                    RuntimeEvidence.image(v)?.draw(in:CGRect(x:f.minX*scale,y:f.minY*scale,width:f.width*scale,height:f.height*scale))
                }
                canvas.unlockFocus();RuntimeEvidence.save(canvas,name:label+String(format:"-%03d",rows.count))
                if fall.stage == .hang {snap(label+"-grip",trip.pet)}
                await wait(52)
            }
            results[label+"Trace"]=rows;results[label+"GripOnPaper"]=caughtAtEdge
            results[label+"Landed"]=app.catHost==second.id && second.paper.catHere
            results[label+"Wraps"]=fall.wraps
        }
        if let json=try? JSONSerialization.data(withJSONObject:results,options:[.sortedKeys,.prettyPrinted]) {
            try? json.write(to:folder.appendingPathComponent("cutout-demo.json"),options:.atomic)
        }
    }
}
