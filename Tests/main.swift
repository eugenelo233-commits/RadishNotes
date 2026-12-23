import AppKit
var count = 0
func check(_ value: Bool, _ name: String) {
    if !value { fputs("FAIL: \(name)\n", stderr); exit(1) }
    count += 1; print("PASS \(count): \(name)")
}
let temp = FileManager.default.temporaryDirectory.appendingPathComponent("RadishNotesTests-\(UUID())")
defer { try? FileManager.default.removeItem(at: temp) }
let store = NoteStore(directory: temp)
check(try store.load() == false, "Missing data reports first launch")
var a = Note(); a.text = "今天安排：中文、English、标点。\n第二行 🥕"; a.color = "sage"; a.fontSize = 19; a.pinned = true; a.completed = true; a.frame = NSRect(x: -600, y: 240, width: 330, height: 110); a.screenID = 88
var b = Note(); b.text = "归档记录"; b.archived = true
store.notes = [a, b]; store.changed(immediate: true)
check(store.saveError == nil, "Atomic JSON write")
let reload = NoteStore(directory: temp)
check(try reload.load(), "Existing data loads")
check(reload.notes == store.notes, "Exact round trip: UUID, text, dates, color, size, frame, flags, screen")
store.update(a.id, immediate: true) { $0.text += "\n修改" }
let backup = try store.decode(Data(contentsOf: store.backup))
check(backup.notes[0].text == a.text, "Backup retains previous valid generation")
store.update(b.id, immediate: true) { $0.archived = false }
check(store.notes[1].id == b.id && !store.notes[1].archived && store.notes.count == 2, "Restore preserves UUID and count")
let corrupt = Data("not json".utf8); try corrupt.write(to: store.file)
let broken = NoteStore(directory: temp)
do { _ = try broken.load(); check(false, "Corrupt read throws") } catch { check(broken.blocked, "Corrupt read blocks all writes") }
broken.changed(immediate: true)
check(try Data(contentsOf: broken.file) == corrupt, "Failed read never silently overwrites source")
try broken.recoverBackup()
check(!broken.blocked && broken.notes.count == 2, "Backup recovery succeeds")
check(try FileManager.default.contentsOfDirectory(atPath: temp.path).contains(where: { $0.hasPrefix("notes.damaged-") }), "Recovery keeps damaged original")
let future = NoteDocument(schemaVersion: 999, notes: [a]); try JSONEncoder().encode(future).write(to: store.file)
let futureStore = NoteStore(directory: temp)
do { _ = try futureStore.load(); check(false, "Future schema rejected") } catch { check(futureStore.blocked, "Unknown schema is write-protected") }
let invalidPath = temp.appendingPathComponent("not-a-directory"); try Data("x".utf8).write(to: invalidPath)
let failStore = NoteStore(directory: invalidPath); failStore.notes = [a]; failStore.changed(immediate: true)
check(failStore.saveError != nil && failStore.dirty, "Disk write failure retains dirty in-memory data and error")
let screen = NSRect(x: 0, y: 30, width: 1440, height: 850)
let visible = NSRect(x: 120, y: 150, width: 330, height: 110)
check(ScreenLayout.fit(visible, in: [screen]) == visible, "Visible frame unchanged")
let outside = NSRect(x: -3000, y: -2000, width: 240, height: 230)
check(screen.contains(ScreenLayout.fit(outside, in: [screen])), "Removed-screen note rescued")
check(screen.contains(ScreenLayout.fit(NSRect(x: 0, y: 0, width: 5000, height: 5000), in: [screen])), "Oversize note bounded to visible screen")
let secondary = NSRect(x: -1920, y: -100, width: 1920, height: 1080)
let onSecond = NSRect(x: -1300, y: 40, width: 300, height: 300)
check(ScreenLayout.fit(onSecond, in: [screen, secondary]) == onSecond, "Negative screen coordinates preserved")
let tiny = ScreenLayout.fit(NSRect(x: 20, y: 40, width: 1, height: 1), in: [screen])
check(tiny.width == 190 && tiny.height == 100, "Minimum editor and drag dimensions enforced")
check(ScreenLayout.fit(visible, in: []) == visible, "No-screen transient preserves frame")


let instant=Date(timeIntervalSince1970:1800000000)
let legacyDirectory=temp.appendingPathComponent("legacy")
try FileManager.default.createDirectory(at:legacyDirectory,withIntermediateDirectories:true)
var legacy=a;legacy.createdAt=instant.addingTimeInterval(-7*86400);legacy.updatedAt=instant.addingTimeInterval(-123);legacy.completed=true
let legacyKeys:Set<String>=["id","text","color","fontSize","x","y","width","height","screenID","pinned","completed","archived","createdAt","updatedAt"]
let json=try JSONSerialization.jsonObject(with:JSONEncoder().encode(legacy)) as! [String:Any]
let oldJSON=json.filter{legacyKeys.contains($0.key)}
let oldData=try JSONSerialization.data(withJSONObject:["schemaVersion":1,"notes":[oldJSON]],options:.sortedKeys)
try oldData.write(to:legacyDirectory.appendingPathComponent("notes.json"))
let migrating=NoteStore(directory:legacyDirectory);migrating.now={instant};_ = try migrating.load()
let converted=try JSONSerialization.jsonObject(with:JSONEncoder().encode(migrating.notes[0])) as! [String:Any]
check(NSDictionary(dictionary:oldJSON).isEqual(to:converted.filter{legacyKeys.contains($0.key)}),"Schema 1 migration preserves every legacy field exactly")
check(try Data(contentsOf:migrating.migrationSnapshot!) == oldData,"Migration snapshot preserves original bytes independently")
check(migrating.notes[0].completedAt == nil && migrating.notes[0].frozenPaperAge == 7*86400,"Legacy completion freezes visual age without invented completion date")
let second=NoteStore(directory:legacyDirectory);_ = try second.load()
check(second.notes==migrating.notes && second.migrationSnapshot == nil,"Schema 2 reload is idempotent")
let tx=NoteStore(directory:temp.appendingPathComponent("transaction"));tx.now={instant}
var task=Note();task.text="写完今天的段落";task.dueAt=instant.addingTimeInterval(7200);task.reminderEnabled=true;task.advanceMinutes=30;task.createdAt=instant.addingTimeInterval(-3*86400);task.chineseFont="chenyu";task.latinFont="kalam";task.paperStyle="recycled";task.color="kraft"
tx.notes=[task];tx.changed(immediate:true)
var commits=0;tx.onCommit={ _ in commits += 1 }
let saved=try Data(contentsOf:tx.file)
tx.beforeWrite={throw NSError(domain:"InjectedWriteFailure",code:1)}
check(!tx.tear(task.id) && tx.notes[0]==task && commits==0,"Failed tear retains state and does not notify scheduler")
check(try Data(contentsOf:tx.file)==saved,"Failed tear leaves durable document intact")
tx.beforeWrite=nil
check(tx.tear(task.id) && tx.notes[0].archived && tx.notes[0].completed && commits==1,"Tear commits completion and archive together")
check(ReminderPlan.requests(for:tx.notes[0],now:instant).isEmpty,"Committed completion cancels future reminders")
let tornRevision=tx.notes[0].revision
check(tx.undoTear() && tx.notes[0].revision==tornRevision+1,"Undo is a new revision")
var undone=tx.notes[0];undone.revision=task.revision;undone.updatedAt=task.updatedAt
check(undone==task,"Undo restores complete pre-tear snapshot, same UUID and layout")
check(ReminderPlan.requests(for:tx.notes[0],now:instant).count==2,"Undo restores only future reminder nodes")
_ = tx.tear(task.id);tx.update(task.id,immediate:true){$0.text="之后的新内容"}
check(!tx.canUndoTear && !tx.undoTear() && tx.notes[0].text=="之后的新内容","Old undo cannot overwrite a subsequent edit")
var archive=task;archive.archived=true
check(ReminderPlan.requests(for:archive,now:instant).count==2,"Archiving unfinished note keeps both reminders")
let plans=ReminderPlan.requests(for:task,now:instant)
var later=task;later.dueAt=task.dueAt!.addingTimeInterval(3600)
let laterPlans=ReminderPlan.requests(for:later,now:instant)
check(plans.map(\.id)==laterPlans.map(\.id) && plans.map(\.fingerprint) != laterPlans.map(\.fingerprint),"Reschedule replaces stable IDs with new fingerprints")
check(ReminderPlan.requests(for:task,now:instant.addingTimeInterval(5500)).count==1,"Past advance node is never replayed")
check(ReminderPlan.requests(for:task,now:instant.addingTimeInterval(7201)).isEmpty,"Past due node is never replayed after restart")
var timed=task
for (delta,state) in [(10801.0,DeadlineState.distant),(10800,.soon),(1800,.urgent),(0,.overdue)] { timed.dueAt=instant.addingTimeInterval(delta);check(DeadlineState.evaluate(timed,now:instant)==state,"Deadline boundary \(delta) seconds") }
let age=timed.paperAge(at:instant);timed.dueAt=instant.addingTimeInterval(99999)
check(timed.color==task.color && timed.paperAge(at:instant)==age,"Deadline postponement preserves base paper and age")
timed.setCompleted(true,at:instant)
check(timed.paperAge(at:instant.addingTimeInterval(86400))==age && DeadlineState.evaluate(timed,now:instant) == .none,"Completion freezes age and ends deadline alert")
let completion=timed.completedAt;let created=timed.createdAt;let due=timed.dueAt
timed.renewPaper(at:instant.addingTimeInterval(500))
check(timed.paperAge(at:instant.addingTimeInterval(900))==0 && timed.completedAt==completion && timed.createdAt==created && timed.dueAt==due,"Renew completed paper resets visual age only")
timed.setCompleted(false,at:instant.addingTimeInterval(1000))
check(timed.paperAge(at:instant.addingTimeInterval(1500))==1000,"Uncomplete renewed paper uses new paper origin")
var gesture=TearGesture();gesture.begin();gesture.update(dx:3,dy:3)
check(!gesture.release(),"Short click does not tear")
gesture.begin();gesture.update(dx:60,dy:60)
check(gesture.ready && gesture.active,"Threshold crossing remains preview until release")
gesture.update(dx:10,dy:10);check(!gesture.release(),"Dragging back cancels at release")
gesture.begin();gesture.update(dx:80,dy:80);gesture.cancel();check(!gesture.release(),"Esc/cancellation never commits")
gesture.begin();gesture.update(dx:-20,dy:180);check(!gesture.release(),"Wrong direction cannot accumulate tear progress")
gesture.begin();gesture.update(dx:60,dy:60);check(gesture.release(),"Valid direction and release commits")
var fractional=task;fractional.dueAt=Date().addingTimeInterval(3600)
let roundTrip=try JSONDecoder().decode(Note.self,from:JSONEncoder().encode(fractional))
check(ReminderPlan.requests(for:fractional,now:instant).map(\.fingerprint)==ReminderPlan.requests(for:roundTrip,now:instant).map(\.fingerprint),"Notification fingerprints survive JSON date precision round trip")


var random=SystemRandomNumberGenerator();var previous:PaperChoice?=nil;var materialSet=Set<String>()
for _ in 0..<100 {
 let next=PaperChoice.random(after:previous,using:&random)
 if let previous { if next.color==previous.color || next.material==previous.material { check(false,"Random paper must vary both color and material") } }
 materialSet.insert(next.material);previous=next
}
check(materialSet.count==3,"Random paper visits three materials and avoids repeating both choices")
let physicsScreen=CGRect(x:0,y:0,width:1400,height:900)
let id1=UUID(),id2=UUID();let left=PaperBody(id:id1,frame:CGRect(x:100,y:200,width:220,height:200));let right=PaperBody(id:id2,frame:CGRect(x:360,y:200,width:220,height:200))
var world=PaperPhysicsWorld(bodies:[left,right]);world.begin(id1,target:CGPoint(x:230,y:200));world.advance(1.0/60,screens:[physicsScreen])
check(world.bodies[0].frame.minX>100 && world.bodies[0].frame.minX<230,"Physical dragging follows with spring lag")
for _ in 0..<30 { world.advance(1.0/60,screens:[physicsScreen]) }
check(world.collisionCount>0 && world.bodies[1].frame.minX>right.frame.minX,"A new collision transfers momentum to the other note")
let beforeRelease=world.bodies[0].frame;world.release(velocity:CGPoint(x:400,y:0));world.advance(1.0/60,screens:[physicsScreen])
check(world.bodies[0].frame != beforeRelease,"Release preserves short inertial movement")
for _ in 0..<360 { world.advance(1.0/60,screens:[physicsScreen]) }
check(!world.moving && world.bodies.allSatisfy{physicsScreen.contains($0.frame)},"Friction settles all notes inside visible bounds")
let stack2=PaperBody(id:id2,frame:left.frame.offsetBy(dx:40,dy:20));var stack=PaperPhysicsWorld(bodies:[left,stack2]);let originalStack=stack.bodies.map(\.frame)
for _ in 0..<120 { stack.advance(1.0/60,screens:[physicsScreen]) }
check(stack.bodies.map(\.frame)==originalStack,"Enabling physics does not unpack existing overlaps")
var bounce=PaperPhysicsWorld(bodies:[PaperBody(id:id1,frame:CGRect(x:1150,y:200,width:220,height:200),velocity:CGPoint(x:700,y:0),active:true)])
for _ in 0..<90 { bounce.advance(1.0/60,screens:[physicsScreen]) }
check(physicsScreen.contains(bounce.bodies[0].frame),"Throwing against screen edge stays recoverable")
// Measured trajectories on a roomy surface; verify the user-visible tuning effect.
let roomy=CGRect(x:0,y:0,width:10000,height:3000)
func followDistance(_ damping:Double)->CGFloat {
    var w=PaperPhysicsWorld(bodies:[left],tuning:PaperMotionTuning(damping:damping))
    w.begin(id1,target:CGPoint(x:200,y:200))
    for _ in 0..<12 { w.advance(1.0/120,screens:[roomy]) }
    return w.bodies[0].frame.minX-100
}
let defaultFollow=followDistance(PaperMotionTuning.defaultDamping)
check(defaultFollow>93 && defaultFollow<100,"Default follows a 100pt hand movement within 7pt after 100ms without overshoot")
check(followDistance(0)>followDistance(1)+10,"Lower damping responds faster while held")
func glideDistance(_ damping:Double)->CGFloat {
    var w=PaperPhysicsWorld(bodies:[left],tuning:PaperMotionTuning(damping:damping))
    w.begin(id1,target:left.frame.origin);w.release(velocity:CGPoint(x:800,y:0))
    for _ in 0..<600 {w.advance(1.0/120,screens:[roomy])}
    return w.bodies[0].frame.minX-left.frame.minX
}
let lightGlide=glideDistance(0),defaultGlide=glideDistance(0.2),heavyGlide=glideDistance(1)
check(lightGlide>defaultGlide && defaultGlide>heavyGlide*2.5,"Damping produces a clearly ordered glide range")
check(defaultGlide>280 && defaultGlide<400,"A moderate default flick travels a useful controlled distance")
var placement=PaperPhysicsWorld(bodies:[left]);placement.begin(id1,target:CGPoint(x:200,y:200));placement.advance(0.03,screens:[roomy]);placement.release(velocity:.zero)
let placed=placement.bodies[0].frame;placement.advance(0.05,screens:[roomy])
check(placement.bodies[0].frame==placed && !placement.moving,"Stopping the hand before release prevents residual spring drift")
var hand=PaperPointerMotion();hand.begin(at:.zero,time:0);hand.update(CGPoint(x:30,y:0),time:2)
check(hand.released(at:2.02).x>800,"Holding before a short flick does not dilute release velocity")
check(hand.released(at:2.3) == .zero,"A deliberate pause cancels fling velocity")
hand.update(CGPoint(x:10,y:0),time:2.04)
check(hand.released(at:2.05).x<0,"Release follows the latest hand direction after reversing")
check(PaperMotionTuning(damping:.nan).damping==0.2 && PaperMotionTuning(damping:5).damping==1 && PaperMotionTuning(damping:-1).damping==0,"Corrupt or out-of-range damping safely clamps")
print("MOTION METRICS: default 100ms follow=\(defaultFollow)pt / 100pt; 800pt/s flick distances low=\(lightGlide), default=\(defaultGlide), high=\(heavyGlide)pt")
var focus=FocusState();focus.start(at:instant)
check(focus.running && focus.remaining(at:instant.addingTimeInterval(20))==1480,"Pomodoro derives remaining time from absolute end")
focus.pause(at:instant.addingTimeInterval(20));check(!focus.running && focus.remaining==1480 && focus.remaining(at:instant.addingTimeInterval(500))==1480,"Pause freezes progress")
focus.start(at:instant.addingTimeInterval(500));check(!focus.finishIfDue(at:instant.addingTimeInterval(1979)),"Focus cannot finish before deadline")
check(focus.finishIfDue(at:instant.addingTimeInterval(1980)) && focus.tomatoes==1 && focus.phase == .shortBreak && !focus.running,"Finish awards one tomato and waits for explicit break start")
check(!focus.finishIfDue(at:instant.addingTimeInterval(9999)) && focus.tomatoes==1,"Repeated tick never duplicates completion reward")
for _ in 0..<3 { focus.phase = .focus;focus.reset();focus.start(at:instant);_ = focus.finishIfDue(at:instant.addingTimeInterval(1500)) }
check(focus.tomatoes==4 && focus.phase == .longBreak && focus.remaining==900,"Every fourth tomato offers a long break")
check(StudyRules.allowed(host:"www.notion.so",domains:["notion.so"]),"Study domain includes real subdomains")
check(!StudyRules.allowed(host:"notion.so.attacker.example",domains:["notion.so"]) && !StudyRules.allowed(host:"fakenotion.so",domains:["notion.so"]),"Domain match rejects lookalike suffixes")
check(StudyRules.evaluate(appID:"notion.id",name:"Notion",edgeHost:nil,edgeError:nil,state:focus) == .allowed,"Native Notion is allowed without reading content")
check(StudyRules.evaluate(appID:"com.microsoft.edgemac",name:"Edge",edgeHost:"chatgpt.com",edgeError:nil,state:focus) == .allowed,"Edge ChatGPT domain is allowed")
if case .unknown=StudyRules.evaluate(appID:"com.microsoft.edgemac",name:"Edge",edgeHost:nil,edgeError:"permission denied",state:focus) { check(true,"Denied Edge permission is unknown, not distraction") } else { check(false,"Denied Edge permission is unknown") }
check(StudyRules.evaluate(appID:"com.microsoft.edgemac",name:"Edge",edgeHost:"www.bilibili.com",edgeError:nil,state:focus,temporary:["www.bilibili.com"]) == .allowed,"Course video can be temporarily allowed")
var tracker=DistractionTracker();tracker.update(.outside("Video"),at:instant)
check(!tracker.shouldWarn(at:instant.addingTimeInterval(29),grace:30),"Brief detour stays within grace period")
check(tracker.shouldWarn(at:instant.addingTimeInterval(30),grace:30) && !tracker.shouldWarn(at:instant.addingTimeInterval(60),grace:30),"Warn once per excursion after grace")
tracker.update(.allowed,at:instant.addingTimeInterval(70));check(tracker.since==nil && !tracker.warned,"Returning to study clears the excursion")
tracker.update(.unknown("permission"),at:instant);check(!tracker.shouldWarn(at:instant.addingTimeInterval(120),grace:30),"Unknown browser state never causes a warning")
check(try JSONDecoder().decode(FocusState.self,from:JSONEncoder().encode(focus))==focus,"Focus preferences and session state round trip")
// Lightweight lists are plain Unicode text and preserve the existing schema.
func caret(_ text:String) -> NSRange { NSRange(location:(text as NSString).length,length:0) }
check(ListLine.parse("1. 牛奶")?.kind == .ordered && ListLine.parse("12. 面包")?.number == 12,"Recognize ordered markers")
check(ListLine.parse("• 面包")?.kind == .bullet && ListLine.parse("☑ 鸡蛋")?.checked == true,"Recognize bullets and checked tasks")
check(ListLine.parse("1.5 升牛奶") == nil && ListLine.parse("2026年清单") == nil && ListLine.parse("0. 内容") == nil,"Keep decimals and ordinary prose unchanged")
let emptyTask=Lists.convert("",selection:caret(""),to:.task)!
check(emptyTask.text == "☐ " && emptyTask.selection.location == 2,"Create task in an empty note")
let shop="购物清单\n牛奶\n面包"
let shoppingTask=Lists.convert(shop,selection:NSRange(location:5,length:5),to:.task)!
check(shoppingTask.text == "购物清单\n☐ 牛奶\n☐ 面包","Convert selected lines without changing title")
let atBoundary=Lists.convert(shop,selection:NSRange(location:5,length:3),to:.bullet)!
check(atBoundary.text == "购物清单\n• 牛奶\n面包","Selection ending at next line start leaves next line alone")
check(Lists.convert("☐ 牛奶",selection:caret("☐ 牛奶"),to:.bullet)?.text == "• 牛奶","Changing list mode replaces rather than duplicates markers")
check(Lists.convert("☑ 牛奶",selection:caret("☑ 牛奶"),to:.task)?.text == "☑ 牛奶","Applying task mode preserves checked state")
check(Lists.convert("☑ 牛奶",selection:caret("☑ 牛奶"),to:.plain)?.text == "牛奶","Return to ordinary text without losing content")
let em="买🥕和牛奶"
let emojiTask=Lists.convert(em,selection:caret(em),to:.task)!
check(emojiTask.text == "☐ "+em && emojiTask.selection.location == (em as NSString).length+2,"UTF16 cursor survives emoji and mixed Chinese")
let nextTask=Lists.newline("☑ 牛奶",selection:caret("☑ 牛奶"))!
check(nextTask.text == "☑ 牛奶\n☐ " && nextTask.selection.location == 7,"Return after completed item creates unchecked task")
check(Lists.newline("• 牛奶",selection:caret("• 牛奶"))?.text == "• 牛奶\n• ","Return continues bullet list")
check(Lists.newline("9. 牛奶",selection:caret("9. 牛奶"))?.text == "9. 牛奶\n10. ","Return handles two-digit numbering")
let split=Lists.newline("1. 牛奶\n2. 面包",selection:NSRange(location:5,length:0))!
check(split.text == "1. 牛奶\n2. \n3. 面包" && split.selection.location == 9,"Insert ordered item and renumber following items")
check(Lists.newline("☐ 牛奶和面包",selection:NSRange(location:4,length:1))?.text == "☐ 牛奶\n☐ 面包","Return replaces selection and preserves trailing content")
check(Lists.newline("购物\n☐ ",selection:caret("购物\n☐ "))?.text == "购物\n","Empty task Return exits list without extra blank line")
check(Lists.newline("1.   ",selection:caret("1.   "))?.text == "","Whitespace-only ordered item exits")
check(Lists.newline("☐ 买牛奶",selection:NSRange(location:0,length:0)) == nil,"Return before marker follows native text behavior")
check(Lists.newline("☐ 牛奶\n☐ 面包",selection:NSRange(location:2,length:6)) == nil,"Cross-paragraph replacement stays native")
check(Lists.backspace("☐ 牛奶",selection:NSRange(location:2,length:0))?.text == "牛奶","Backspace at item start removes whole marker")
check(Lists.backspace("☐ 牛奶",selection:NSRange(location:4,length:0)) == nil,"Normal character deletion stays native")
check(Lists.toggle("☐ 牛奶",at:0,selection:caret("☐ 牛奶"))?.text == "☑ 牛奶","Toggle task checkmark")
check(Lists.toggle("☑ 牛奶",at:0,selection:caret("☑ 牛奶"))?.text == "☐ 牛奶","Toggle completed task back")
check(Lists.toggle("• 牛奶",at:0,selection:caret("• 牛奶")) == nil,"Bullets are not checkboxes")
let crlf="购物\r\n牛奶\r\n面包"
check(Lists.convert(crlf,selection:NSRange(location:4,length:6),to:.bullet)?.text == "购物\r\n• 牛奶\r\n• 面包","Preserve pasted CRLF line endings")
check(Lists.convert("牛奶\n\n面包",selection:NSRange(location:0,length:6),to:.ordered)?.text == "1. 牛奶\n\n1. 面包","Blank lines separate numbered sections")
check(Lists.itemSize(19) == 16 && Lists.itemSize(14) == 11 && Lists.itemSize(10) < 10,"Lists are three points smaller with readable minimum")
check(Lists.convert("牛奶",selection:NSRange(location:99,length:0),to:.task) == nil,"Reject invalid selection without mutation")
var listNote=Note();listNote.text="购物清单\n☑ 牛奶\n☐ 面包\n• 水果\n1. 明天再买"
check(try JSONDecoder().decode(Note.self,from:JSONEncoder().encode(listNote)) == listNote,"Lists and checkmarks persist in existing plain-text note schema")
check(Lists.shortcutKind(nil) == .bullet && Lists.shortcutKind("invalid") == .bullet && Lists.shortcutKind("plain") == .bullet,"Shift Return defaults and invalid preferences resolve to bullets")
check(Lists.shortcutKind("ordered") == .ordered && Lists.shortcutKind("task") == .task,"Shift Return reads both alternative preferences")
check(Lists.preferredNewline("购物清单",selection:caret("购物清单"),kind:.bullet)?.text == "购物清单\n• ","Shift Return starts bullet below ordinary title")
check(Lists.preferredNewline("购物清单",selection:caret("购物清单"),kind:.ordered)?.text == "购物清单\n1. ","Shift Return starts ordered list")
check(Lists.preferredNewline("购物清单",selection:caret("购物清单"),kind:.task)?.text == "购物清单\n☐ ","Shift Return starts unchecked task")
check(Lists.preferredNewline("",selection:caret(""),kind:.bullet)?.text == "• ","Shift Return uses an empty note without extra blank line")
check(Lists.preferredNewline("购物\n",selection:caret("购物\n"),kind:.task)?.text == "购物\n☐ ","Shift Return uses existing empty paragraph")
check(Lists.preferredNewline("☑ ",selection:caret("☑ "),kind:.task)?.text == "☐ ","Shift Return resets an empty checked task instead of exiting")
check(Lists.preferredNewline("• 牛奶",selection:caret("• 牛奶"),kind:.task)?.text == "• 牛奶\n☐ ","Shift Return changes kind only on the new line")
check(Lists.preferredNewline("9. 牛奶\n10. 面包",selection:NSRange(location:5,length:0),kind:.ordered)?.text == "9. 牛奶\n10. \n11. 面包","Preferred ordered newline renumbers following items")
let preferredEmoji=Lists.preferredNewline("买🥕今天",selection:NSRange(location:3,length:2),kind:.bullet)!
check(preferredEmoji.text == "买🥕\n• " && preferredEmoji.selection.location == 6,"Preferred newline preserves emoji and replaces selection")
check(Lists.preferredNewline("标题\n内容",selection:NSRange(location:2,length:2),kind:.task)?.text == "标题\n☐ 容","Preferred newline handles cross-line selection")
check(Lists.preferredNewline("内容",selection:NSRange(location:999,length:0),kind:.bullet)==nil,"Preferred newline rejects invalid selection")
print("ALL \(count) CHECKS PASSED")

let daily = NoteStore(directory:temp.appendingPathComponent("daily-v3"))
var today=instant
daily.now={today}
var pendingTask=Note();pendingTask.text="清单";pendingTask.draft=false
var otherTask=Note();otherTask.text="明天继续";otherTask.archived=true
var draft=Note();draft.draft=true
check(daily.replaceNotes([pendingTask,otherTask,draft]) && daily.used==2,"Daily allowance includes tucked-away work, excludes blank reserve")
check(daily.transaction(pendingTask.id,{$0.archived=true;$0.abandonedAt=today}) && daily.used==2 && daily.events.count==1,"Abandon commits history and keeps daily charge")
daily.beforeWrite={throw daily.failure("injected")}
check(!daily.transaction(otherTask.id,{$0.setCompleted(true,at:today)}) && daily.events.count==1 && daily.notes[1].activeTask,"Failed result write preserves open task and history")
daily.beforeWrite=nil
check(daily.clearHistory() && daily.used==2 && daily.events.isEmpty && daily.notes.count==2,"Clear history preserves active and tucked tasks plus anonymous daily usage")
let clean=try daily.decode(Data(contentsOf:daily.backup))
check(!clean.notes.contains(where:{$0.id==pendingTask.id}) && clean.events?.isEmpty==true,"Clean backup cannot resurrect removed terminal task")
today=today.addingTimeInterval(86400)
check(daily.used==1,"Next day carries only accepted unfinished tasks")
var focusA=FocusState();focusA.taskID=otherTask.id;focusA.start(at:today)
focusA.pause(at:today.addingTimeInterval(600));focusA.record(at:today.addingTimeInterval(1200),full:false)
check(focusA.records?.first?.seconds==600 && focusA.taskID==nil,"Partial focus excludes paused time")
focusA.record(at:today,full:false)
check(focusA.records?.count==1,"Settling a session twice does not duplicate history")
print("V3 DAILY CHECKS PASSED")
var animals=PaperPhysicsWorld(bodies:[left,right,PaperBody(id:UUID(),frame:right.frame.offsetBy(dx:222,dy:0))])
animals.zodiac=true;animals.begin(id1,target:CGPoint(x:305,y:200))
for _ in 0..<60 {animals.advance(1.0/60,screens:[physicsScreen])}
check(animals.bodies[0].frame.minX==305,"Dragged animal tracks pointer directly")
check(animals.bodies[1].frame.minX>right.frame.minX+24 && animals.bodies[2].frame.minX==right.frame.minX+222,"Animal impulse slides one neighbor beyond the old 24 point stop")
animals.release(velocity:CGPoint(x:550,y:0))
let releaseX=animals.bodies[0].frame.minX
for _ in 0..<12 {animals.advance(1.0/60,screens:[physicsScreen])}
check(animals.bodies[0].frame.minX>releaseX+55,"Zodiac flick carries hand velocity after release")
for _ in 0..<360 {animals.advance(1.0/60,screens:[physicsScreen])}
check(!animals.moving && animals.bodies.allSatisfy{physicsScreen.contains($0.frame)},"Zodiac flick settles on screen")
let cleaning=NoteStore(directory:temp.appendingPathComponent("retry-clean"))
check(cleaning.replaceNotes([pendingTask]),"Seed cleanup crash fixture")
_ = cleaning.transaction(pendingTask.id){$0.archived=true;$0.setCompleted(true,at:instant)}
let obstruction=cleaning.directory.appendingPathComponent("notes.backup.json")
try FileManager.default.removeItem(at:obstruction);try FileManager.default.createDirectory(at:obstruction,withIntermediateDirectories:true)
check(!cleaning.clearHistory() && cleaning.blocked && FileManager.default.fileExists(atPath:cleaning.cleanupMarker.path),"A backup cleanup error blocks recovery and retains clean recovery marker")
try FileManager.default.removeItem(at:obstruction)
let retry=NoteStore(directory:cleaning.directory)
check(try retry.load() && retry.notes.isEmpty && retry.events.isEmpty && !FileManager.default.fileExists(atPath:retry.cleanupMarker.path),"Restart resumes interrupted cleanup before loading any old backup")
var finish=FocusState();finish.taskID=otherTask.id;finish.start(at:instant);let sessionEnd=instant.addingTimeInterval(1500)
check(finish.finishIfDue(at:sessionEnd) && finish.phase == .shortBreak && finish.taskID==nil && finish.records?.first?.seconds==1500 && finish.records?.first?.full==true,"Natural task timer completion records a full session then offers a break")
check(!finish.finishIfDue(at:sessionEnd) && finish.records?.count==1,"Duplicate expiry cannot count the same session again")
print("ALL \(count) MODEL CHECKS PASSED")
let cleanBoth=NoteStore(directory:temp.appendingPathComponent("both"))
check(cleanBoth.replaceNotes([otherTask]),"Start with a tucked active task during history clearing")
var preserved=FocusState();preserved.taskID=otherTask.id;preserved.remaining=720;preserved.records=[]
check(cleanBoth.clearHistory(focus:preserved),"Coordinated cleanup writes focus and note baselines")
for name in ["focus.json","focus.backup.json"] {
    let saved=try JSONDecoder().decode(FocusState.self,from:Data(contentsOf:cleanBoth.directory.appendingPathComponent(name)))
    check(saved==preserved,"Clean focus baseline preserves paused session and contains no finished records: "+name)
}

print("FINAL \(count) MODEL CHECKS PASSED")

// The small clock belongs to one note. A break keeps its origin without
// creating a second work session. Old JSON lacks both optional fields.
var integrated=FocusState()
let anchor=UUID(),nextSheet=UUID()
integrated.beginTask(anchor,minutes:15,at:instant)
check(integrated.owner==anchor && integrated.focusMinutes==25 && integrated.seconds==900 && integrated.running,"Ad hoc length preserves default")
integrated.pause(at:instant.addingTimeInterval(102))
let pausedSession=integrated.sessionID
let resumed=try JSONDecoder().decode(FocusState.self,from:JSONEncoder().encode(integrated))
check(resumed==integrated && resumed.owner==anchor && resumed.remaining==798,"Restart preserves the paused owner and duration")
integrated.beginTask(nextSheet,minutes:1,at:instant.addingTimeInterval(200))
check(integrated.records?.count==1 && integrated.records?.last?.seconds==102 && integrated.records?.last?.session==pausedSession && integrated.taskID==nextSheet,"Switching notes closes only the actual elapsed time")
check(integrated.finishIfDue(at:instant.addingTimeInterval(260)) && integrated.owner==nextSheet && integrated.taskID==nil && integrated.waitingForBreak && !integrated.running,"Offer rest on the exact same note")
let breakData=try JSONEncoder().encode(integrated)
var resting=try JSONDecoder().decode(FocusState.self,from:breakData)
resting.start(at:instant.addingTimeInterval(500))
resting.pause(at:instant.addingTimeInterval(565))
check(resting.phase == .shortBreak && resting.owner==nextSheet && !resting.waitingForBreak && resting.remaining==235,"Rest can pause on its associated note")
resting.start(at:instant.addingTimeInterval(600))
check(resting.finishIfDue(at:instant.addingTimeInterval(836)) && resting.readyForNext && resting.owner==nextSheet && resting.records?.count==2 && resting.tomatoes==1 && resting.remaining==1500,"A break never adds work time or auto-starts a round")
resting.closeSession(at:instant.addingTimeInterval(840))
check(resting.owner==nil && !resting.running && resting.records?.count==2,"Dismissing ready state leaves no active owner")
integrated.start(at:instant.addingTimeInterval(300))
integrated.beginTask(anchor,minutes:120,at:instant.addingTimeInterval(307))
check(integrated.records?.count==2 && integrated.valid && integrated.taskID==anchor && integrated.remaining==7200,"Switch from running break to maximum work duration")
integrated.closeSession(at:instant.addingTimeInterval(7507))
check(integrated.records?.last?.full==true && integrated.tomatoes==2 && integrated.owner==nil,"End exactly on boundary settles the completed round only once")
var legacyObject=try JSONSerialization.jsonObject(with:JSONEncoder().encode(resumed)) as! [String:Any]
legacyObject.removeValue(forKey:"restNoteID");legacyObject.removeValue(forKey:"sessionMinutes");legacyObject["focusMinutes"]=15
let legacyFocus=try JSONDecoder().decode(FocusState.self,from:JSONSerialization.data(withJSONObject:legacyObject))
check(legacyFocus.valid && legacyFocus.owner==anchor && legacyFocus.seconds==900 && legacyFocus.remaining==798,"v1 legacy timer including paused task imports without migration")
check(legacyFocus.rounds==nil && !legacyFocus.betweenRounds,"Legacy session never opts itself into a repeating timer")

var series=FocusState()
series.breakMinutes=2;series.focusMinutes=15
series.beginTask(anchor,minutes:25,rounds:3,at:instant)
let initialPlan=series
check(series.valid && series.rounds?.progress=="1/3" && series.remaining==1500 && series.focusMinutes==15,"Preset duration is independent of the custom default")
for (m,r) in [(0,2),(121,1),(10,0),(25,100)] {
    series.beginTask(nextSheet,minutes:m,rounds:r,at:instant.addingTimeInterval(12))
    check(series==initialPlan,"Invalid plan \(m) x \(r) cannot displace ongoing work")
}
var malformed=series
malformed.rounds?.current=4
check(!malformed.valid,"Reject current round past the end")
malformed.rounds=FocusRounds(total:100)
check(!malformed.valid,"Reject an out-of-range plan on disk")
malformed.rounds=FocusRounds(total:3);malformed.taskID=nil
check(!malformed.valid,"Reject an orphaned repeating timer")
func atOffset(_ t:Double)->Date {instant.addingTimeInterval(t)}
check(series.finishIfDue(at:atOffset(1500)) && series.phase == .shortBreak && series.betweenRounds && series.running &&
      series.rounds?.progress=="1/3" && series.remaining==120 && series.owner==anchor && series.taskID==nil,"Round one starts its attached break")
check(!series.finishIfDue(at:atOffset(1500)) && series.tomatoes==1 && series.records?.count==1,"Extra tick during break has no side effect")
series.pause(at:atOffset(1510))
series=try JSONDecoder().decode(FocusState.self,from:JSONEncoder().encode(series))
check(!series.waitingForBreak && series.betweenRounds && series.remaining==110 && series.valid,"Paused intermission retains custom duration and next work round")
series.start(at:atOffset(1600))
check(series.finishIfDue(at:atOffset(1710)) && series.phase == .focus && series.taskID==anchor && series.restNoteID==nil &&
      series.running && series.remaining==1500 && series.rounds?.progress=="2/3" && series.records?.count==1,"Resuming an intermission starts round two exactly once")
let beforeRestart=series.sessionID
series.restartRound(at:atOffset(1722))
check(series.running && series.sessionID != beforeRestart && series.remaining==1500 && series.rounds?.current==2
    && series.records?.last?.seconds==12 && series.records?.last?.full==false && series.tomatoes==1,"Restart only resets this round and settles partial effort")
series.pause(at:atOffset(1822))
series=try JSONDecoder().decode(FocusState.self,from:JSONEncoder().encode(series))
check(series.rounds?.current==2 && series.remaining==1400 && !series.running,"Save and reopen the middle round")
series.start(at:atOffset(2000));_=series.finishIfDue(at:atOffset(3400))
series.advanceRound(at:atOffset(3401))
let lastRound=series
series.advanceRound(at:atOffset(3402))
check(series==lastRound && series.rounds?.progress=="3/3" && series.remaining==1500 && series.records?.count==3,"Skipping a break cannot skip work, add work or skip twice")
check(series.finishIfDue(at:atOffset(4901)) && series.waitingForBreak && !series.running && !series.betweenRounds &&
      series.rounds?.progress=="3/3" && series.records?.filter{$0.full}.count==3 && series.tomatoes==3,"Stop at exactly three completed rounds")
check(!series.finishIfDue(at:atOffset(10000)) && series.records?.map(\.seconds)==[1500,12,1500,1500],"Late beats do not award extra rounds or count any rest")
series.start(at:atOffset(5000))
check(series.finishIfDue(at:atOffset(5120)) && series.readyForNext && !series.running && series.rounds==nil,"Optional rest at end never starts a fourth round")
series.beginTask(anchor,minutes:7,rounds:99,at:atOffset(6000))
check(series.finishIfDue(at:atOffset(6420)) && series.phase == .longBreak && series.running && series.remaining==900,"Fourth cumulative tomato uses the longer rest in a series")
check(series.finishIfDue(at:atOffset(7320)) && series.remaining==420 && series.rounds?.current==2 && series.valid,"Custom work length survives automatic long break")
series.beginTask(nextSheet,minutes:25,rounds:2,at:atOffset(7326))
check(series.owner==nextSheet && series.records?.last?.seconds==6 && series.rounds?.progress=="1/2","Changing notes resets plan, accounting for old work only")
series.closeSession(at:atOffset(8826))
check(series.rounds==nil && series.owner==nil && !series.running && series.records?.last?.full==true && series.tomatoes==5,"Stopping at boundary clears pending auto-start and counts work once")
var stopDuringRest=initialPlan
_=stopDuringRest.finishIfDue(at:atOffset(1500))
stopDuringRest.closeSession(at:atOffset(1520))
check(stopDuringRest.records?.count==1 && stopDuringRest.tomatoes==1 && stopDuringRest.owner==nil && stopDuringRest.rounds==nil,"Ending a series during rest records no phantom focus")
let tagsDir=temp.appendingPathComponent("tags")
let tags=NoteStore(directory:tagsDir)
var studyNote=Note();studyNote.text="练习 Swift 混排";studyNote.color="sage"
var folded=Note();folded.archived=true;folded.text="买菜"
check(tags.replaceNotes([studyNote,folded]),"Write pre-category document")
let tagBytes=try Data(contentsOf:tags.file)
let legacyTags=try tags.decode(tagBytes)
check(!String(decoding:tagBytes,as:UTF8.self).contains("\"category\"") && legacyTags.notes.allSatisfy{$0.category == .unfiled},"Old documents load unfiled and omit the new key")
let usedBeforeTags=tags.used
check(tags.categorize(studyNote.id,as:.study) && tags.categorize(folded.id,as:.life),"File desktop and archived tasks independently")
let taggedRevision=tags.notes[0].revision
check(tags.categorize(studyNote.id,as:.study) && tags.notes[0].revision==taggedRevision,"Selecting the same category avoids a redundant write")
let reopenedTags=NoteStore(directory:tagsDir)
check(try reopenedTags.load() && reopenedTags.notes.map(\.category)==[.study,.life] && reopenedTags.notes[1].archived,"Single category survives native disk round trip and archive state")
check(tags.used==usedBeforeTags && tags.events.isEmpty && tags.notes[0].text==studyNote.text && tags.notes[0].color==studyNote.color && tags.notes[0].frame==studyNote.frame,"Filing preserves usage, history, text, color and layout")
check(NoteCategory.matches(tags.notes[0],category:.study,search:"swift") && !NoteCategory.matches(tags.notes[0],category:.life,search:"swift") && !NoteCategory.matches(tags.notes[0],category:.study,search:"笔记"),"Search intersects with selected category")
check(tags.categorize(studyNote.id,as:.unfiled) && NoteCategory.matches(tags.notes[0],category:.unfiled,search:"") && NoteCategory.matches(tags.notes[0],category:nil,search:""),"Clear category and include unfiled in All")
tags.blocked=true
check(!tags.categorize(folded.id,as:.work) && tags.notes[1].category == .life,"A blocked store cannot present an uncommitted category")
print("FINAL \(count) MODEL AND NOTE FOCUS CHECKS PASSED")
