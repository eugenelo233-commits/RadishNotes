import AppKit
// The test bundle must never write the standard application preference domain.
guard let testPath=ProcessInfo.processInfo.environment["RADISH_DATA_DIR"], !testPath.isEmpty else { fatalError("Isolated test store required") }
let testDomain="local.radishnotes.test."+String(testPath.utf8.reduce(UInt64(14695981039346656037)){($0 ^ UInt64($1)) &* 1099511628211})
AppPreferences.defaults.removePersistentDomain(forName:testDomain)
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
var count = 0
func settle() { RunLoop.current.run(until:Date().addingTimeInterval(0.02)) }
func check(_ condition:Bool,_ title:String) { guard condition else { fputs("FAIL: \(title)\n",stderr);exit(1) };count += 1;print("PASS \(count): \(title)") }
FontBook.register(in:URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/Fonts"))
let window = NSWindow(contentRect:NSRect(x:0,y:0,width:320,height:300),styleMask:[.titled],backing:.buffered,defer:false)
let text = PaperTextView(frame:NSRect(x:0,y:0,width:280,height:260))
text.isRichText=false;text.allowsUndo=true;text.isVerticallyResizable=true
window.contentView?.addSubview(text);window.makeFirstResponder(text)
var note=Note();note.fontSize=19
func style() { text.undoManager?.disableUndoRegistration();FontBook.style(text.textStorage!,note:note);text.undoManager?.enableUndoRegistration() }
func reset(_ value:String) { text.string=value;text.setSelectedRange(NSRange(location:(value as NSString).length,length:0));style();text.undoManager?.removeAllActions() }
text.compositionEnded={style()}
reset("购物清单\n牛奶")
text.performListEdit(Lists.convert(text.string,selection:text.selectedRange(),to:.task),name:"待办");settle()
check(text.string=="购物清单\n☐ 牛奶","NSTextView inserts task below untouched title")
check(text.undoManager?.canUndo == true,"List conversion registers native undo")
text.undoManager?.undo();check(text.string=="购物清单\n牛奶","Undo restores original text")
text.undoManager?.redo();settle();check(text.string=="购物清单\n☐ 牛奶","Redo restores task")
text.setSelectedRange(NSRange(location:(text.string as NSString).length,length:0))
text.insertNewline(nil);settle();check(text.string=="购物清单\n☐ 牛奶\n☐ ","Native Return continues checklist")
text.insertNewline(nil);settle();check(text.string=="购物清单\n☐ 牛奶\n","Second Return exits empty item")
text.undoManager?.undo();check(text.string=="购物清单\n☐ 牛奶\n☐ ","Undo restores exited list item")
reset("购物清单\n☐ 牛奶\n☐ 🥕 carrots")
let selected=text.selectedRange()
text.performListEdit(Lists.toggle(text.string,at:5,selection:selected),name:"勾选待办");settle()
check(text.string.hasPrefix("购物清单\n☑ 牛奶") && text.selectedRange()==selected,"Checkbox toggle preserves text and cursor")
style()
let storage=text.textStorage!
check((storage.attribute(.font,at:0,effectiveRange:nil) as? NSFont)?.pointSize==19,"Title keeps normal font size")
check((storage.attribute(.font,at:7,effectiveRange:nil) as? NSFont)?.pointSize==16,"List body renders three points smaller")
check((storage.attribute(.strikethroughStyle,at:7,effectiveRange:nil) as? Int)==1,"Checked task renders subtle strikethrough")
text.undoManager?.undo();style()
check(text.string.hasPrefix("购物清单\n☐ 牛奶") && storage.attribute(.strikethroughStyle,at:7,effectiveRange:nil)==nil,"Native undo removes checkbox state and strike")
text.layoutManager?.ensureLayout(for:text.textContainer!)
let glyph=text.layoutManager!.glyphRange(forCharacterRange:NSRange(location:5,length:1),actualCharacterRange:nil)
let rect=text.layoutManager!.boundingRect(forGlyphRange:glyph,in:text.textContainer!)
let point=NSPoint(x:rect.midX+text.textContainerOrigin.x,y:rect.midY+text.textContainerOrigin.y)
check(text.checkbox(at:point)==5,"Checkbox hit target matches actual laid-out glyph")
check(text.checkbox(at:NSPoint(x:point.x+60,y:point.y))==nil,"Body text is not a checkbox hit target")
check((storage.attribute(.paragraphStyle,at:7,effectiveRange:nil) as? NSParagraphStyle)?.headIndent ?? 0 > 0,"Wrapped list items use hanging indent")
reset("☐ ")
text.setMarkedText("ni",selectedRange:NSRange(location:2,length:0),replacementRange:text.selectedRange())
let marked=text.string
text.performListEdit(Lists.convert(text.string,selection:text.selectedRange(),to:.bullet),name:"圆点")
check(text.hasMarkedText() && text.string==marked,"List command does not interrupt marked composition (synthetic IME state)")
text.unmarkText()
reset("购物清单\n☐ 🥕 carrots")
text.performListEdit(Lists.convert(text.string,selection:NSRange(location:5,length:0),to:.plain),name:"正文")
style();check((text.textStorage!.attribute(.font,at:5,effectiveRange:nil) as? NSFont)?.pointSize==19,"Removing list restores normal text size")
func shiftReturn() {
    let e=NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:.shift,timestamp:0,windowNumber:window.windowNumber,context:nil,characters:"\r",charactersIgnoringModifiers:"\r",isARepeat:false,keyCode:36)!
    text.keyDown(with:e);settle()
}
AppPreferences.defaults.removeObject(forKey:"shiftReturnListKind")
reset("购物清单");shiftReturn()
check(text.string == "购物清单\n• ","Actual keyDown route maps Shift Return to default bullet")
text.undoManager?.undo();settle();check(text.string == "购物清单","Undo reverses Shift Return in one action")
text.undoManager?.redo();settle();check(text.string == "购物清单\n• ","Redo restores preferred list newline")
for (raw,marker) in [("ordered","1. "),("task","☐ ")] {
    AppPreferences.defaults.set(raw,forKey:"shiftReturnListKind")
    reset("购物清单");shiftReturn()
    check(text.string == "购物清单\n"+marker,"Changed preference takes effect without recreating editor: \(raw)")
}
reset("• 牛奶");text.insertNewline(nil);settle()
check(text.string == "• 牛奶\n• ","Plain Return continues current type despite task preference")
text.insertNewline(nil);settle();check(text.string == "• 牛奶\n","Plain Return still exits empty item")
AppPreferences.defaults.set("bullet",forKey:"shiftReturnListKind")
reset("• ");text.setSelectedRange(NSRange(location:0,length:0));shiftReturn()
check(text.string == "• " && text.selectedRange().location == 2,"Empty existing item moves caret after marker without duplicate prefix")
AppPreferences.defaults.removeObject(forKey:"shiftReturnListKind")
// Real NSWindow policy regression; system Space transitions are separately GUI-tested.
AppPreferences.defaults.removeObject(forKey:"notesOnAllDesktops")
let delegate = AppDelegate()
var desktopNote = Note(); desktopNote.text = "跨桌面测试\n☐ 牛奶"
delegate.store.notes = [desktopNote]
let controller = NoteWindowController(note:desktopNote,app:delegate)
delegate.controllers[desktopNote.id] = controller
let paperWindow = controller.window!
check(!AppPreferences.notesOnAllDesktops && !paperWindow.collectionBehavior.contains(.canJoinAllSpaces),"Existing installs default to current desktop only")
let originalFrame=paperWindow.frame
let originalEditor=controller.editor
controller.editor.setSelectedRange(NSRange(location:2,length:0))
AppPreferences.defaults.set(true,forKey:"notesOnAllDesktops");controller.apply()
check(paperWindow.collectionBehavior.contains(.canJoinAllSpaces) && !paperWindow.collectionBehavior.contains(.moveToActiveSpace),"All-desktop setting joins Spaces without moving on activation")
check(paperWindow.level == NoteWindowController.desktopLevel && paperWindow.collectionBehavior.contains(.fullScreenNone),"All-desktop mode preserves desktop level and full-screen opt-out")
check(controller.editor === originalEditor && controller.editor.selectedRange().location == 2 && paperWindow.frame == originalFrame,"Desktop setting preserves editor, selection and frame")
AppPreferences.defaults.set(false,forKey:"notesOnAllDesktops");controller.apply()
check(!paperWindow.collectionBehavior.contains(.canJoinAllSpaces),"Turning off removes all-Spaces policy immediately")
delegate.store.notes[0].pinned=true;controller.apply()
check(paperWindow.level == .floating && !paperWindow.collectionBehavior.contains(.canJoinAllSpaces),"Pinning remains independent from cross-desktop setting")
let statusMenu=NSMenu();delegate.rebuildStatusMenu(statusMenu)
check(statusMenu.items[0].isEnabled && statusMenu.items[0].action == #selector(AppDelegate.openDesktopIndex),"Menu count is an enabled locate action")
var archived = Note();archived.archived=true;delegate.store.notes.append(archived)
check(delegate.recentDesktopNoteID == desktopNote.id,"Locator ignores archived notes")
var second=Note();delegate.store.notes.append(second)
let secondController=NoteWindowController(note:second,app:delegate);delegate.controllers[second.id]=secondController
check(delegate.recentDesktopNoteID == second.id,"Locator chooses most recently ordered desktop note")
delegate.hidden=true;paperWindow.orderOut(nil);secondController.window?.orderOut(nil)
let locatedFrame=secondController.window!.frame
delegate.openDesktopIndex()
check(delegate.inspectorWindows["desktopIndex"]?.isVisible==true,"Multiple notes open the desktop index from the count command")
delegate.revealDesktopNote(second.id)
check(!delegate.hidden && secondController.window!.isVisible,"Locate action restores hidden notes and shows target")
check(secondController.window!.frame == locatedFrame && secondController.editor.string == second.text,"Locate action preserves target geometry and text")
delegate.controllers.removeAll();delegate.rebuildStatusMenu(statusMenu)
check(!statusMenu.items[0].isEnabled && delegate.recentDesktopNoteID == nil,"Empty desktop count is disabled without creating a note")
AppPreferences.defaults.removeObject(forKey:"notesOnAllDesktops")
print("ALL \(count) EDITOR CHECKS PASSED")

delegate.controllers[desktopNote.id]=controller
delegate.store.notes[0].fontSize=40
delegate.store.notes[0].dueAt=Date()
controller.apply()
let normalHeight=controller.editableMinimum.height
AppPreferences.defaults.set("zodiac",forKey:"desktopStyle")
controller.apply()
check(controller.editableMinimum.height>normalHeight && normalHeight>100,"Maximum font and animal crown increase the editable minimum")
check(!controller.scroll.frame.intersects(controller.deadlineButton.frame) && controller.scroll.frame.height>=40,"Time badge leaves a full large-font writing line")
let lockedEditor=controller.editor
controller.window?.setContentSize(controller.editableMinimum);controller.layout()
controller.window?.setContentSize(NSSize(width:230,height:370));controller.layout()
check(controller.editor === lockedEditor && controller.editor.string==desktopNote.text,"Narrow to tall resizing keeps native editor and text")
AppPreferences.defaults.set("paper",forKey:"desktopStyle")
check(!delegate.physics.enabled,"Realistic mode cannot start collisions")
AppPreferences.defaults.set("zodiac",forKey:"desktopStyle")
check(delegate.physics.enabled == !PaperDesign.reduceMotion,"Only animal mode enables collision solver")
AppPreferences.defaults.removeObject(forKey:"desktopStyle")
print("ALL \(count) WINDOW AND EDITOR CHECKS PASSED")

// The timer and the pointer use separate entry points. Exercise three real desktop-level windows
// without moving the system cursor, activating an editor or reading the user's own note store.
let roaming=AppDelegate()
let desk=NSScreen.screens.first!.visibleFrame
AppPreferences.defaults.set("paper",forKey:"desktopStyle")
AppPreferences.defaults.set(true,forKey:"companionCat")
AppPreferences.defaults.set(false,forKey:"reduceMotion")
var residents=[NoteWindowController]()
for offset in [0,215,438] {
    var n=Note()
    n.frame=CGRect(x:desk.minX+CGFloat(offset)+20,y:desk.midY,width:224,height:180)
    roaming.store.notes.append(n)
    let c=NoteWindowController(note:n,app:roaming)
    roaming.controllers[n.id]=c;c.show();residents.append(c)
}
roaming.updateCat()
check(roaming.catHost==residents[0].id && residents.filter{$0.paper.catHere}.count==1,"Only one resident cat appears across three papers")
residents[0].paper.cat.isHidden=true;residents[0].paper.cat.stop()
roaming.updateCat()
check(roaming.catHost==residents[0].id && !residents[0].paper.cat.isHidden,
      "A carrier returning to the original host makes the resident visible again")
let otherPaper=residents[2].paper
let mouse=NSEvent.mouseEvent(with:.mouseMoved,location:otherPaper.convert(CGPoint(x:otherPaper.catZone.midX,y:otherPaper.catZone.midY),to:nil),modifierFlags:[],timestamp:1,windowNumber:residents[2].window!.windowNumber,context:nil,eventNumber:0,clickCount:0,pressure:0)!
otherPaper.mouseMoved(with:mouse)
check(roaming.catHost==residents[0].id && otherPaper.cat.pounces==0,"Hover on an unoccupied paper leaves the cat at home")
if !PaperDesign.reduceMotion {
    var stops=[UUID]()
    for _ in 0..<3 {
        roaming.startCatTrip()
        let deadline=Date().addingTimeInterval(6)
        while roaming.catTrip != nil && Date()<deadline {settle()}
        if let id=roaming.catHost {stops.append(id)}
    }
    print("Trip order (zero-based)",stops.map{id in residents.firstIndex(where:{$0.id==id}) ?? -1})
    check(stops==[residents[1].id,residents[2].id,residents[0].id],"Independent trips visit each paper and return to the first")
}
roaming.toggleVisibility();roaming.toggleVisibility()
check(roaming.catHost != nil && residents.filter{$0.paper.catHere}.count==1,"Showing hidden windows immediately restores one cat")
AppPreferences.defaults.set(true,forKey:"reduceMotion");roaming.updateCat()
check(roaming.catTrip==nil && roaming.catWalkTimer==nil,"Reduced motion stops travel scheduling")
AppPreferences.defaults.set(false,forKey:"companionCat");roaming.updateCat()
check(roaming.catHost==nil && residents.allSatisfy{!$0.paper.catHere},"Disabling the companion removes it everywhere")
for c in residents {c.window?.orderOut(nil)}
for key in ["desktopStyle","companionCat","reduceMotion"] {AppPreferences.defaults.removeObject(forKey:key)}

print("FINAL \(count) WINDOW AND EDITOR CHECKS PASSED")

let fallScreen=CGRect(x:-300,y:-200,width:1500,height:950)
let upperFrame=CGRect(x:-185,y:435,width:240,height:180)
let departure=CGRect(x:-35,y:437,width:82,height:54)
let upper=CatLedge(id:UUID(),paper:upperFrame,home:CGPoint(x:departure.midX,y:departure.midY))
for gap:CGFloat in [35,660] {
    let lower=CatLedge(id:UUID(),paper:upperFrame.offsetBy(dx:gap,dy:-355),home:CGPoint(x:departure.midX+gap,y:departure.midY-355))
    let motion=CatFall(source:upper.id,target:lower,from:departure,sourcePaper:upperFrame,screen:fallScreen)
    var fear=false,gripped=false
    for _ in 0..<1200 {
        motion.advance(1.0/60,ledges:[upper,lower])
        fear = fear || motion.pose == .fall
        if motion.stage == .hang {
            gripped = motion.caught?.id==lower.id && abs(motion.paw.x-lower.edge(left:motion.left))<0.01 && (lower.paper.minY...lower.paper.maxY).contains(motion.paw.y)
        }
        if motion.stage == .finished {break}
    }
    check(fear && gripped && motion.stage == .finished && motion.center==lower.home,"Fall shows fear and grips an actual lower paper edge before settling, offset \(gap)")
    check(gap<100 ? motion.wraps==0 : motion.wraps>=1,"Only an unreachable initial path exits below and re-enters from the screen top")
}
let emptyFall=CatFall(source:upper.id,target:upper,from:departure,sourcePaper:upperFrame,screen:fallScreen)
for _ in 0..<400 {emptyFall.advance(1.0/60,ledges:[])}
check(emptyFall.wraps>0 && emptyFall.caught==nil && emptyFall.stage == .fall,"Empty desktop cannot support a hanging cat")
let ledge=CatLedge(id:UUID(),paper:upperFrame.offsetBy(dx:20,dy:-340),home:CGPoint(x:departure.midX+20,y:departure.midY-340))
let detached=CatFall(source:upper.id,target:ledge,from:departure,sourcePaper:upperFrame,screen:fallScreen)
for _ in 0..<400 {
    detached.advance(1.0/60,ledges:[upper,ledge])
    if detached.stage == .hang {break}
}
check(detached.caught?.id==ledge.id,"Contact is tied to a particular sheet")
detached.advance(1.0/60,ledges:[upper])
check(detached.stage == .fall && detached.caught==nil,"Removing the supporting paper releases the hanging cat")
print("FINAL \(count) REGRESSION CHECKS PASSED")

// Render assets from a real test bundle, checking both code paths of the same editor.
func isCutout(_ name:String)->Bool {
    guard let image=CompanionArt.image(name),let tiff=image.tiffRepresentation,let rep=NSBitmapImageRep(data:tiff),
          rep.hasAlpha,rep.pixelsWide>=180,rep.pixelsHigh>=180 else{return false}
    let center=rep.colorAt(x:rep.pixelsWide/2,y:rep.pixelsHigh/2)?.alphaComponent ?? 0
    let corner=rep.colorAt(x:0,y:0)?.alphaComponent ?? 1
    return center > 0.90 && corner < 0.08
}
for i in 0..<12 {check(isCutout("driver-\(i)"),"Transparent driver portrait for \(AnimalPaper.names[i])")}
for breed in CatBreed.allCases {
    let expressions=["awake","blink","startled"]
    check(expressions.allSatisfy{isCutout(breed.rawValue+"-"+$0)},"Awake, blinking and scared portraits for \(breed.title)")
}
check(CatCutout.expression(.rest,frame:12)=="blink" && CatCutout.expression(.fall,frame:12)=="startled" &&
      CatCutout.expression(.hang,frame:12)=="awake","Fear overrides blink and releases on contact")
let clawA=CatCutout.clawOffset(CGSize(width:80,height:54),left:false)
let clawB=CatCutout.clawOffset(CGSize(width:80,height:54),left:true)
check(clawA.x == -clawB.x && clawA.y==clawB.y && clawA.x>0,"Mirror keeps the correct paw on either edge")
AppPreferences.defaults.set(false,forKey:"companionCat")
AppPreferences.defaults.set("zodiac",forKey:"desktopStyle")
controller.hovered=true;controller.apply()
let refNote=controller.note
let refSelection=NSRange(location:1,length:2)
controller.editor.setSelectedRange(refSelection)
for size in [controller.editableMinimum,CGSize(width:345,height:164),CGSize(width:216,height:372)] {
    controller.window?.setContentSize(size);controller.layout()
    let body=AnimalPaper.Chassis(controller.paper.paperRect)
    check(body.tray.contains(controller.scroll.frame) && !controller.edge.frame.intersects(controller.scroll.frame),"Driver and bumper clear the editor at \(size)")
    check(controller.edge.frame.contains(CGPoint(x:size.width/2,y:13)) && !controller.edge.frame.intersects(controller.listButton.frame),"Draggable head and list button are separate at \(size)")
    check(!controller.deadlineButton.frame.intersects(controller.footer.frame) && controller.footer.frame.maxY<=size.height,
          "Deadline and bumper message do not overlap at \(size)")
}
controller.apply()
let beforeFinish=controller.window!.frame
AppPreferences.defaults.set("paper",forKey:"desktopStyle");controller.apply()
let uncut=Stationery.shape(controller.paper.paperRect,material:"fiber",seed:12,curl:23,realistic:true)
let paperBounds=controller.paper.paperRect
check(!uncut.contains(CGPoint(x:paperBounds.minX+3,y:paperBounds.maxY-3)) &&
      uncut.contains(CGPoint(x:paperBounds.minX+25,y:paperBounds.maxY-25)),"Cut corner exposes the desk without cutting into the writing area")
controller.tearPreview(0.8,ready:false)
check(controller.deadlineButton.isHidden && controller.footer.frame.minX>50,"During peel, move instructions to the right and hide deadline")
controller.tearPreview(0,ready:false)
check(!controller.deadlineButton.isHidden && controller.footer.frame.minX==39,"Cancel restores deadline and normal footer")
AppPreferences.defaults.set("zodiac",forKey:"desktopStyle");controller.apply()
check(controller.editor === lockedEditor && controller.editor.selectedRange()==refSelection && controller.editor.string==refNote.text,
      "Round-trip style change retains the same native editor, text and selection")
check(controller.window!.frame==beforeFinish && controller.note.color==refNote.color && controller.note.textureSeed==refNote.textureSeed,
      "Changing finish leaves window geometry, paper color and grain seed alone")
print("FINAL \(count) EDITOR AND MATERIAL CHECKS PASSED")

// Each portrait and utterance is a deliberate part of the character, even at minimum width.
let shiftNow=Date(timeIntervalSinceReferenceDate:820_000_000)
var shiftNote=Note();shiftNote.color="sage";shiftNote.textureSeed=517
var allPoses=Set<Data>(),lines=Set<String>()
for i in 0..<12 {
    let art=DriverFace.allCases.map{$0.resource(i)}
    let data=art.compactMap{Bundle.main.url(forResource:$0,withExtension:"png",subdirectory:"Companions")}
        .compactMap{try? Data(contentsOf:$0)}
    allPoses.formUnion(data)
    check(data.count==5 && art.allSatisfy(isCutout),"Five transparent portraits for \(AnimalPaper.names[i])")
    shiftNote.animal=i;shiftNote.dueAt=nil
    let typical=DeskMood(shiftNote,at:shiftNow)
    let serene=DeskMood(shiftNote,at:shiftNow,attentive:true)
    check(typical.face == .idle && serene.face == .relaxed && serene.quip == DeskMood.greetings[i],
          "Off-duty side-eye becomes a smile on approach for \(i)")
    shiftNote.dueAt=shiftNow.addingTimeInterval(7400)
    let concern=DeskMood(shiftNote,at:shiftNow)
    shiftNote.dueAt=shiftNow.addingTimeInterval(82)
    let immediate=DeskMood(shiftNote,at:shiftNow,attentive:true)
    let visit=DeskMood(shiftNote,at:shiftNow,catEncounter:true)
    let faces=[serene,typical,concern,immediate,visit]
    check(faces.map(\.face)==[.relaxed,.idle,.worried,.angry,.heckled] && visit.phase == .urgent &&
          visit.minutes==immediate.minutes && visit.readout==immediate.readout,
          "Visit overlays the clock without pausing deadline for \(i)")
    lines.formUnion(faces.map(\.quip))
}
check(allPoses.count==60 && lines.count==60,"No repeated expression image or quip across the twelve")
for (delta,expected) in [(10801,DeskMood.Phase.regular),(10800,.soon),(1801,.soon),(1800,.urgent),(1,.urgent),(0,.late),(-1,.late)] {
    shiftNote.dueAt=shiftNow.addingTimeInterval(Double(delta))
    let before=shiftNote
    let mood=DeskMood(shiftNote,at:shiftNow)
    check(mood.phase==expected && shiftNote==before && (delta != 1 || mood.readout=="不足 1 分"),
          "Clock boundary \(delta)s has the correct state and leaves the source note unchanged")
}
shiftNote.setCompleted(true,at:shiftNow)
let quiet=DeskMood(shiftNote,at:shiftNow,catEncounter:true)
check(quiet.phase == .finished && quiet.face == .relaxed && quiet.readout==nil && quiet.minutes==nil,"Completion clears even a pending cat reply")
shiftNote.setCompleted(false,at:shiftNow)
check(DeskMood(shiftNote,at:shiftNow).phase == .late,"Reopening reevaluates original deadline")
shiftNote.dueAt=shiftNow.addingTimeInterval(7*3600)
check(DeskMood(shiftNote,at:shiftNow).readout==nil && DeskMood(shiftNote,at:shiftNow).face == .idle,"Moving the deadline away restores the side-eye")
for size in [controller.editableMinimum,CGSize(width:345,height:164),CGSize(width:216,height:372)] {
    controller.window?.setContentSize(size);controller.layout()
    let seat=controller.paper.catZone
    check([controller.scroll.frame,controller.listButton.frame,controller.done.frame,controller.deadlineButton.frame,controller.more.frame].allSatisfy{!$0.intersects(seat)} &&
          controller.paper.bounds.contains(seat),"Cat stays clear of the writing area and controls at \(size)")
    check(lines.allSatisfy{($0 as NSString).size(withAttributes:[.font:controller.footer.font!]).width+5<controller.footer.frame.width},
          "All 60 lines fit the bumper at \(size)")
}
print("FINAL \(count) EDITOR, MATERIAL AND EXPRESSION CHECKS PASSED")

let lampSamples=[23400,16200,10800,5400,1800,900,0].map{DeskMood.signal(seconds:Double($0))}
check(lampSamples.first==0 && lampSamples.last==3 && zip(lampSamples,lampSamples.dropFirst()).allSatisfy{$0<$1},
      "The deadline lens changes monotonically from green to yellow to red")
shiftNote.dueAt=shiftNow.addingTimeInterval(9200)
let soft=DeskMood(shiftNote,at:shiftNow)
let touched=DeskMood(shiftNote,at:shiftNow,catEncounter:true)
check(soft.signal==touched.signal && soft.minutes==touched.minutes && soft.face != touched.face,"Paw reaction cannot reset clock or lamp")
shiftNote.setCompleted(true,at:shiftNow)
check(DeskMood(shiftNote,at:shiftNow).signal==0,"Completion switches off deadline signal")
let undated=DeskMood(Note(),at:shiftNow)
check(!AnimalPaper.light(undated,lit:false).isEqual(AnimalPaper.light(undated,lit:true)),
      "Collision lights up an undated driver's lamp")
let taskClock=delegate.focus
_=taskClock.change{$0.monitor=false;$0.systemReminders=false}
taskClock.startTask(controller.id,minutes:120)
check(!controller.ribbon.isHidden && taskClock.clockText=="120:00","The longest duration uses a three-digit minute display")
let oldSession=taskClock.state.sessionID
let beforeTimerText=controller.editor.string
for style in ["paper","zodiac"] {
    AppPreferences.defaults.set(style,forKey:"desktopStyle");controller.apply()
    paperWindow.setContentSize(controller.editableMinimum);controller.layout()
    controller.paper.catHere=true;controller.refreshFocus()
    let strip=controller.ribbon
    check(!strip.isHidden && !strip.frame.intersects(controller.paper.catZone) &&
          !strip.frame.intersects(controller.scroll.frame) && !strip.frame.intersects(controller.corner.frame) &&
          !strip.frame.intersects(controller.grip.frame),"Narrowest \(style) ribbon clears cat, text, corner and resize handle")
    check(strip.bounds.contains(strip.play.frame) && strip.bounds.contains(strip.options.frame) &&
          !strip.play.frame.intersects(strip.options.frame),"Distinct control targets on \(style)")
    controller.paper.catHere=false
}
check(oldSession==taskClock.state.sessionID && controller.editor===lockedEditor && controller.editor.string==beforeTimerText,"Changing style in focus keeps owner, editor and text")
taskClock.warning=true
check(controller.paper.focusTone == .warning && controller.taskMenu().submenu!.items.contains{$0.action == #selector(NoteWindowController.allowSession)},"A list warning exposes the per-round exception action")
taskClock.warning=false
taskClock.pause()
let restoredClock=FocusStore(directory:delegate.store.directory)
check(restoredClock.state.owner==controller.id && !restoredClock.state.running && restoredClock.state.sessionID==oldSession,"A real focus.json reload keeps a paused timer on its note")
taskClock.endTask()
check(controller.ribbon.isHidden && !controller.deadlineButton.isHidden && controller.paper.focusTone==nil,"Stopping restores the date and removes the accent")

// Validate the actual native fields and controls without opening a blocking modal panel.
let custom=FocusPlanPicker(minutes:25,rounds:1)
let customAlert=custom.makeAlert()
customAlert.layout()
let fields=custom.subviews.compactMap{$0 as? NSTextField}.filter{$0.isEditable}.sorted{$0.frame.minY>$1.frame.minY}
let steppers=custom.subviews.compactMap{$0 as? NSStepper}.sorted{$0.frame.minY>$1.frame.minY}
check(fields.count==2 && steppers.count==2 && custom.choice?.minutes==25 && custom.choice?.rounds==1,
      "Custom focus has separate fields for minutes and rounds")
for (minutes,rounds,allowed) in [("1","1",true),("120","99",true),("15","6",true),("","2",false),("30","0",false),("3","-5",false),("2.5","4",false),("121","1",false),("30","100",false)] {
    fields[0].stringValue=minutes;fields[1].stringValue=rounds
    custom.controlTextDidChange(Notification(name:NSControl.textDidChangeNotification))
    check((custom.choice != nil)==allowed && customAlert.buttons.first?.isEnabled==allowed,"Native custom plan validates \(minutes) × \(rounds)")
}
for (i,value) in [17,6].enumerated() {
    let step=steppers[i]
    step.integerValue=value
    _=step.sendAction(step.action,to:step.target)
}
check(custom.choice?.minutes==17 && custom.choice?.rounds==6,"Either stepper updates its corresponding field")
check(customAlert.buttons.map(\.title)==["开始","取消"] && customAlert.window.initialFirstResponder===fields.first && fields.first?.nextKeyView===fields.last &&
      customAlert.buttons.first?.isEnabled==true && customAlert.accessoryView===custom,
      "Custom dialog starts with the minute field, then tab selects rounds")
if let view=RuntimeEvidence.image(custom) {RuntimeEvidence.save(view,name:"custom-fields")}
let oldFrames=[paperWindow.frame,secondController.window!.frame]
let oldNotes=[controller.note,secondController.note]
let oldEditors=[controller.editor,secondController.editor]
delegate.controllers[second.id]=secondController
_=taskClock.change{$0.focusMinutes=15}
let options=controller.taskMenu().submenu!.items.filter{!$0.isSeparatorItem}
check(options.map(\.title)==["25 分钟 × 1 轮","25 分钟 × 2 轮","25 分钟 × 3 轮","25 分钟 × 4 轮","自定义…"],
      "A 15-minute custom default cannot replace or add to the four 25-minute presets")
for (index,option) in options.prefix(4).enumerated() {
    _=NSApp.sendAction(option.action!,to:option.target,from:option)
    check(taskClock.state.running && taskClock.state.seconds==1500 && (taskClock.state.rounds?.total ?? 1)==index+1,
          "Quick menu starts \(index+1) rounds with one command")
    taskClock.endTask()
}
if let plan=custom.choice {controller.startPlan(minutes:plan.minutes,rounds:plan.rounds)}
check(taskClock.state.seconds==1020 && taskClock.state.rounds?.progress=="1/6" && !controller.paper.focusDimmed && secondController.paper.focusDimmed,
      "Custom duration and count reach the correct task")
let runningSession=taskClock.state.sessionID
controller.restartSession()
check(taskClock.state.rounds?.progress=="1/6" && taskClock.state.sessionID != runningSession && taskClock.state.seconds==1020,
      "Recount retains custom plan length and current index")
taskClock.suspend()
let diskClock=FocusStore(directory:delegate.store.directory)
check(!diskClock.state.running && diskClock.state.rounds?.progress=="1/6" && diskClock.state.taskID==controller.id
    && diskClock.state.sessionMinutes==17 && !secondController.paper.focusDimmed,"Sleep suspends and reload preserves the work plan")
controller.toggleSession()
check(secondController.paper.focusDimmed && taskClock.state.running && taskClock.state.rounds?.current==1,"Resuming a plan reinstates contrast")
let trigger=Date()
_=taskClock.change {state in state.endAt=trigger;_=state.finishIfDue(at:trigger)}
check(taskClock.state.betweenRounds && !secondController.paper.focusDimmed && controller.paper.focusTone == .rest,
      "Automatic rest restores normal paper and retains an attached blue clock")
let actionMenu=NSMenu()
delegate.addFocusMenu(to:actionMenu)
check(actionMenu.items.first?.title.contains("1/6")==true &&
      actionMenu.items.last?.submenu?.items.contains{$0.action == #selector(AppDelegate.skipCurrentBreak)}==true,
      "Menu bar shows round number and offers to skip the current break")
taskClock.pause()
let restClock=FocusStore(directory:delegate.store.directory)
check(restClock.state.betweenRounds && !restClock.state.running && restClock.state.restNoteID==controller.id,
      "A suspended rest survives a disk reload with its plan")
controller.nextSession()
check(taskClock.state.rounds?.progress=="2/6" && taskClock.state.taskID==controller.id && taskClock.state.seconds==1020
    && secondController.paper.focusDimmed,"Skip rest begins the next custom round")
let cleaned=taskClock.sanitizedForHistoryCleanup()
check(cleaned?.rounds==taskClock.state.rounds && cleaned?.records?.isEmpty==true,"History cleanup retains an active plan independently of work records")
controller.endSession()
check(delegate.spotlightID==nil && !controller.paper.focusDimmed && !secondController.paper.focusDimmed &&
      oldFrames==[paperWindow.frame,secondController.window!.frame] && oldNotes==[controller.note,secondController.note] &&
      oldEditors[0] === controller.editor && oldEditors[1] === secondController.editor,
      "Restoring brightness leaves the notes, positions and editor identities unchanged")
let frozenDisplay=NSScreen.screens.last!
delegate.menuDisplayKey=frozenDisplay.gatherKey
delegate.rebuildStatusMenu(statusMenu)
let directGather=statusMenu.items.first{$0.action == #selector(AppDelegate.gatherFromMenu(_:))}
check(directGather?.representedObject as? String==frozenDisplay.gatherKey && directGather?.title.contains(frozenDisplay.localizedName)==true,"Gather binds the screen identifier and name at menu open")
if NSScreen.screens.count>1 {
    let choices=statusMenu.item(withTitle:"集中到指定屏幕")?.submenu?.items ?? []
    check(Set(choices.compactMap{$0.representedObject as? String})==Set(NSScreen.screens.map(\.gatherKey)),"List each connected display as an explicit destination")
}
let beforeCategory=controller.note
controller.editor.setSelectedRange(NSRange(location:1,length:2))
let categories=controller.categoryMenu().submenu!
categories.performActionForItem(at:categories.indexOfItem(withTitle:"学习"))
check(controller.note.category == .study && controller.paper.note.category == .study &&
      controller.editor===originalEditor && controller.editor.selectedRange()==NSRange(location:1,length:2) &&
      controller.note.color==beforeCategory.color && controller.note.text==beforeCategory.text,
      "Category action updates the paper while preserving text, editor, selection and stock")
check(controller.categoryMenu().submenu?.item(withTitle:"学习")?.state == .on,"Category submenu marks the current choice")
let beforeManager=controller.editor.undoManager
let beforeSelection=controller.editor.selectedRange(),beforeHostFrame=paperWindow.frame
controller.rehostForGather()
check(paperWindow !== controller.window && controller.paper.window === controller.window && controller.window?.windowController === controller &&
      controller.editor === originalEditor && controller.editor.window === controller.window &&
      controller.editor.selectedRange()==beforeSelection && controller.window?.frame==beforeHostFrame,
      "Space recovery moves the existing paper and selection into a fresh host")
check(beforeManager != nil && beforeManager === controller.editor.undoManager && controller.window?.level == .floating,
      "Space recovery retains the editor undo manager and pin")
let deskArea=CGRect(x:-1920,y:1080,width:1920,height:1050)
let group=[CGRect(x:-1910,y:1110,width:270,height:210),CGRect(x:-210,y:1620,width:200,height:140)]
check(GatherLayout.frames(group,in:deskArea)==group,"Gather keeps a group that already fits at its exact original location")
let translated=GatherLayout.frames(group.map{$0.offsetBy(dx:3700,dy:-1290)},in:deskArea)
check(translated.allSatisfy{deskArea.contains($0)} && translated[1].minX-translated[0].minX==group[1].minX-group[0].minX &&
      translated[1].minY-translated[0].minY==group[1].minY-group[0].minY,"Translate group without shuffling offsets across an above-left display")
let wide=(0..<36).map{CGRect(x:CGFloat($0)*330,y:0,width:310,height:255)}
let stack=GatherLayout.frames(wide,in:deskArea)
check(stack.count==wide.count && stack.allSatisfy{deskArea.contains($0) && $0.size==wide[0].size} &&
      Set(stack.map{$0.maxY}).count>1,"Oversized groups wrap and stagger without shrinking usable papers")

let protectedNote=controller.note, requestedFrame=controller.window!.frame
controller.pendingGatherFrame=requestedFrame
controller.window?.setFrameOrigin(CGPoint(x:requestedFrame.minX+70,y:requestedFrame.minY+15))
controller.windowDidEndLiveResize(Notification(name:NSWindow.didEndLiveResizeNotification,object:controller.window))
check(controller.note==protectedNote,"System resize completion during a gather cannot overwrite the intended home")
controller.rehostForGather()
check(controller.window?.frame==requestedFrame && controller.note==protectedNote,"Recovery uses the selected destination instead of the system fallback frame")
controller.pendingGatherFrame=nil
delegate.store.beforeWrite={throw CocoaError(.fileWriteOutOfSpace)}
let preWriteFrames=delegate.controllers.mapValues{$0.window!.frame}
let beforeFailure=delegate.store.notes
delegate.gather(on:frozenDisplay)
check(delegate.store.notes==beforeFailure && preWriteFrames==delegate.controllers.mapValues{$0.window!.frame} &&
      delegate.gatherToken==nil && delegate.gatherProblem?.contains("保存")==true,"A failed layout write leaves previous windows and saved note fields in place")
delegate.store.beforeWrite=nil;delegate.toast?.close()
print("FINAL \(count) NATIVE WINDOW AND EXPRESSION CHECKS PASSED")

AppPreferences.defaults.removePersistentDomain(forName:testDomain)
