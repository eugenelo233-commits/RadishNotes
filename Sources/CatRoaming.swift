import AppKit
import QuartzCore

// Only the travelling animal owns this borderless window. It cannot take focus or intercept input.
final class CatTrip {
    let zodiac=AppPreferences.zodiac
    let screen:NSScreen
    let carrier:NSWindow
    let pet=CompanionCatView()
    let source:NoteWindowController,target:NoteWindowController
    let from:CGRect,to:CGRect,sourceFrame:CGRect,targetFrame:CGRect
    let walk:Bool,arc:CGFloat,duration:Double
    let takeoff:CGPoint,landing:CGPoint
    let approachEnd:CGFloat,landingStart:CGFloat
    let started=CACurrentMediaTime()
    var fall:CatFall?
    var timer:Timer?
    private var lastFallTick=CACurrentMediaTime()
    private let canvas=NSView()
    private var supportNumber:Int?
    init(_ source:NoteWindowController,_ target:NoteWindowController,from:CGRect,to:CGRect) {
        self.screen=source.window!.screen!
        self.source=source;self.target=target;self.from=from;self.to=to
        sourceFrame=source.window!.frame;targetFrame=target.window!.frame
        walk=abs(from.midY-to.midY)<30 && sourceFrame.insetBy(dx:-12,dy:-6).intersects(targetFrame)
        let a=CGPoint(x:from.midX,y:from.midY),b=CGPoint(x:to.midX,y:to.midY)
        let screen=source.window!.screen!.visibleFrame
        var leaveX=a.x,arriveX=b.x
        if sourceFrame.maxX<=targetFrame.minX {
            leaveX=sourceFrame.maxX-6;arriveX=targetFrame.minX+6
        } else if targetFrame.maxX<=sourceFrame.minX {
            leaveX=sourceFrame.minX+6;arriveX=targetFrame.maxX-6
        } else {
            // Stacked rows: go around an outside edge instead of cutting across the text.
            let right=max(sourceFrame.maxX,targetFrame.maxX)+from.width/2
            let left=min(sourceFrame.minX,targetFrame.minX)-from.width/2
            let useRight=right<screen.maxX-from.width/2 || left<screen.minX+from.width/2
            leaveX=useRight ? min(screen.maxX-from.width/2,right):max(screen.minX+from.width/2,left)
            arriveX=leaveX
        }
        takeoff=CGPoint(x:leaveX,y:a.y);landing=CGPoint(x:arriveX,y:b.y)
        let approach=max(0.12,abs(a.x-leaveX)/220),finish=max(0.12,abs(b.x-arriveX)/220)
        let gap=hypot(arriveX-leaveX,b.y-a.y)
        let flight=max(0.52,gap/520),total=approach+flight+finish
        approachEnd=approach/total;landingStart=(approach+flight)/total
        let sky=screen.maxY-max(from.maxY,to.maxY)-3
        arc=walk ? 0:max(0,min(sky,min(92,max(16,gap*0.36))))
        duration=walk ? min(3,max(1.05,hypot(b.x-a.x,b.y-a.y)/165)):min(5.0,total)
        carrier=NSWindow(contentRect:from,styleMask:[.borderless],backing:.buffered,defer:false)
        carrier.isOpaque=false;carrier.backgroundColor = .clear;carrier.hasShadow=false
        carrier.ignoresMouseEvents=true;carrier.hidesOnDeactivate=false;carrier.isReleasedWhenClosed=false
        carrier.animationBehavior = .none;carrier.collectionBehavior=[.stationary,.ignoresCycle,.fullScreenNone]
        carrier.contentView=canvas;canvas.wantsLayer=true;canvas.layer?.masksToBounds=true
        canvas.addSubview(pet);pet.breed = .selected
        if b.y<a.y-45 {
            fall=CatFall(source:source.id,target:target.catLedge,from:from,sourcePaper:source.catLedge.paper,screen:source.window!.screen!.frame)
        }
    }
    func draw(_ t:CGFloat) {
        let a=CGPoint(x:from.midX,y:from.midY),b=CGPoint(x:to.midX,y:to.midY)
        let p0:CGPoint,p1:CGPoint,phase:CGFloat,jumping:Bool
        if walk {p0=a;p1=b;phase=t;jumping=false}
        else if t<approachEnd {p0=a;p1=takeoff;phase=t/approachEnd;jumping=false}
        else if t<landingStart {p0=takeoff;p1=landing;phase=(t-approachEnd)/(landingStart-approachEnd);jumping=true}
        else {p0=landing;p1=b;phase=(t-landingStart)/(1-landingStart);jumping=false}
        let s=phase*phase*(3-2*phase)
        let size=CGSize(width:from.width+(to.width-from.width)*t,height:from.height+(to.height-from.height)*t)
        let x=p0.x+(p1.x-p0.x)*s,y=p0.y+(p1.y-p0.y)*s+(jumping ? arc*sin(s * .pi):0)
        let box=CGRect(x:x-size.width/2,y:y-size.height/2,width:size.width,height:size.height)
        // Order relative to the sheet at either end. The mid-air portion belongs to the desktop.
        let support:NSWindow? = targetFrame.contains(CGPoint(x:x,y:y)) ? target.window :
            sourceFrame.contains(CGPoint(x:x,y:y)) ? source.window:nil
        place(box,support:support)
        pet.setPose(jumping ? .jump:.walk,frame:jumping ? Int(phase*15):Int(t*duration*24)%16,left:p1.x==p0.x ? pet.facingLeft:p1.x<p0.x)
    }
    private func place(_ box:CGRect,support:NSWindow?) {
        let clip=box.intersection(screen.frame)
        guard !clip.isNull,clip.width>=1,clip.height>=1 else {carrier.orderOut(nil);return}
        let level=support?.level ?? NSWindow.Level(rawValue:NoteWindowController.desktopLevel.rawValue+2)
        carrier.setFrame(clip,display:false)
        pet.frame=CGRect(x:box.minX-clip.minX,y:box.minY-clip.minY,width:box.width,height:box.height)
        if carrier.level != level || supportNumber != support?.windowNumber || !carrier.isVisible {
            supportNumber=support?.windowNumber;carrier.level=level
            if let support {carrier.order(.above,relativeTo:support.windowNumber)} else {carrier.orderFront(nil)}
        }
    }
    func drawFall(_ ledges:[CatLedge],controllers:[UUID:NoteWindowController]){
        guard let fall else{return}
        let now=CACurrentMediaTime(),dt=min(0.08,now-lastFallTick)
        lastFallTick=now;fall.advance(dt,ledges:ledges)
        let box=CGRect(x:fall.center.x-from.width/2,y:fall.center.y-from.height/2,width:from.width,height:from.height)
        let support=fall.caught.flatMap{controllers[$0.id]?.window} ?? (fall.stage == .approach ? source.window:nil)
        place(box,support:support)
        pet.setPose(fall.pose,frame:Int((now-started)*20)%16,left:fall.left)
    }
    func close() {timer?.invalidate();timer=nil;carrier.orderOut(nil);pet.stop()}
}

extension NoteWindowController {
    var catLedge:CatLedge {
        let anchor=window!.convertToScreen(paper.convert(paper.catZone,to:nil))
        // In vehicle mode only the straight side of the actual bumper supports a paw.
        let edge=AppPreferences.zodiac ? AnimalPaper.Chassis(paper.paperRect).outer.insetBy(dx:0,dy:12):paper.paperRect
        let surface=window!.convertToScreen(paper.convert(edge,to:nil))
        return CatLedge(id:id,paper:surface,home:CGPoint(x:anchor.midX,y:anchor.midY))
    }
}
extension AppDelegate {
    var catsEnabled:Bool { AppPreferences.defaults.bool(forKey:"companionCat") && !hidden }
    // Never teleport a resident between displays or steal a busy editor.
    var quietDesk:UUID? {
        guard focus.state.running,focus.state.phase == .focus,
              let id=focus.state.taskID,let c=controllers[id],eligibleCatPaper(c) else{return nil}
        return id
    }
    func eligibleCatPaper(_ c:NoteWindowController)->Bool {
        guard controllers[c.id]===c,c.note.activeTask,!c.note.archived,let w=c.window else{return false}
        return w.screen != nil && w.isVisible && w.isOnActiveSpace && !c.tearing
    }
    func catAnchor(_ c:NoteWindowController)->CGRect {
        c.window!.convertToScreen(c.paper.convert(c.paper.catZone,to:nil))
    }
    @objc func catSpaceChanged(){updateCat()}
    func updateCat() {
        if let trip=catTrip {
            if catsEnabled && !PaperDesign.reduceMotion && valid(trip) {return}
            finishCatTrip(land:false)
        }
        let current=catHost.flatMap{controllers[$0]}
        let host=catsEnabled ? (current.flatMap{eligibleCatPaper($0) ? $0:nil} ??
            store.notes.lazy.compactMap{self.controllers[$0.id]}.first(where:eligibleCatPaper)):nil
        catHost=host?.id
        for c in controllers.values {c.paper.catHere=(c===host)}
        if let host {
            let cat=host.paper.cat;cat.breed = .selected
            // A fall can wrap to the original sheet. Its ownership did not
            // change, but the resident view was hidden while the carrier flew.
            if cat.isHidden {cat.isHidden=false;host.paper.needsDisplay=true}
            if !AppPreferences.zodiac || PaperDesign.reduceMotion {host.paper.cancelEncounter()}
            if AppPreferences.zodiac && cat.pose == .rest && cat.facingLeft {cat.setPose(.rest,frame:0,left:false)}
            let state=DeadlineState.evaluate(host.note,now:now())
            if host.id != quietDesk && state != host.lastCatState && (state == .urgent || state == .soon) {
                if AppPreferences.zodiac {host.paper.exchangeWithDriver()}
                else {cat.hop(toward:cat.facingLeft ? -1:1)}
            }
            host.lastCatState=state
            cat.resumeIfNeeded()
            if PaperDesign.reduceMotion {cat.stop();cat.setPose(.rest,frame:0,left:cat.facingLeft)}
        }
        scheduleCatWalk()
    }
    func scheduleCatWalk() {
        guard catsEnabled,catHost != nil,catHost != quietDesk,!PaperDesign.reduceMotion else {catWalkTimer?.invalidate();catWalkTimer=nil;return}
        guard catTrip==nil,catWalkTimer==nil else{return}
        let delay=quietDesk == nil ? Double.random(in:9...17):2.5
        let timer=Timer(timeInterval:delay,repeats:false){[weak self] _ in
            self?.catWalkTimer=nil;self?.startCatTrip()
        }
        timer.tolerance=0.5;catWalkTimer=timer;RunLoop.main.add(timer,forMode:.common)
    }
    func valid(_ trip:CatTrip)->Bool {
        guard trip.zodiac == AppPreferences.zodiac,!physics.isRunning else {return false}
        if let target=quietDesk,target != trip.target.id {return false}
        if let fall=trip.fall,fall.stage != .approach {
            guard NSScreen.screens.contains(trip.screen) else{return false}
            return controllers.values.contains{eligibleCatPaper($0) && $0.window?.screen==trip.screen && !$0.gestureBusy && !$0.editor.hasMarkedText()}
        }
        return [trip.source,trip.target].allSatisfy {eligibleCatPaper($0) && !$0.gestureBusy && !$0.editor.hasMarkedText() && CACurrentMediaTime()-$0.lastTyped>2}
            && trip.source.window?.frame==trip.sourceFrame && trip.target.window?.frame==trip.targetFrame
            && trip.source.window?.screen==trip.target.window?.screen
    }
    func startCatTrip() {
        guard catTrip==nil,catsEnabled,!PaperDesign.reduceMotion,let id=catHost,let source=controllers[id],eligibleCatPaper(source) else {updateCat();return}
        guard quietDesk != source.id else {scheduleCatWalk();return}
        guard !physics.isRunning,!source.gestureBusy,!source.editor.hasMarkedText(),CACurrentMediaTime()-source.lastTyped>2,
              CACurrentMediaTime()-source.paper.cat.lastInteraction>2 else {scheduleCatWalk();return}
        let from=catAnchor(source)
        let companionTarget=quietDesk
        if let target=companionTarget,controllers[target]?.window?.screen != source.window?.screen {
            catWalkTimer?.invalidate();catWalkTimer=nil;return
        }
        let choices=controllers.values.filter { c in
            (companionTarget == nil || c.id==companionTarget) && c !== source && eligibleCatPaper(c) && !c.gestureBusy && !c.editor.hasMarkedText() &&
                CACurrentMediaTime()-c.lastTyped>2 && c.window?.screen==source.window?.screen
        }
        // Rotate between eligible sheets. On the first circuit prefer a nearby or newly urgent sheet.
        func score(_ c:NoteWindowController)->(Int,Double,CGFloat) {
            let state=DeadlineState.evaluate(c.note,now:now())
            let urgent=(state == .urgent || state == .soon) && c.lastCatState != state
            let p=catAnchor(c);return (urgent ? 0:1,catVisits[c.id] ?? 0,hypot(p.midX-from.midX,p.midY-from.midY))
        }
        guard let target=choices.min(by:{score($0)<score($1)}) else {scheduleCatWalk();return}
        catWalkTimer?.invalidate();catWalkTimer=nil
        let trip=CatTrip(source,target,from:from,to:catAnchor(target))
        catTrip=trip;catVisits[id]=CACurrentMediaTime()
        source.paper.cancelEncounter();source.paper.cat.stop();source.paper.cat.isHidden=true;source.paper.needsDisplay=true
        trip.draw(0)
        let timer=Timer(timeInterval:1.0/30,repeats:true){[weak self,weak trip] clock in
            guard let self,let trip,self.catTrip===trip else {clock.invalidate();return}
            guard self.catsEnabled,!PaperDesign.reduceMotion,self.valid(trip) else {self.finishCatTrip(land:false);self.updateCat();return}
            if let fall=trip.fall {
                // The store keeps paper stacking order back-to-front. Resolve pinned/key levels first.
                let ordered=self.store.notes.reversed().compactMap{self.controllers[$0.id]}
                    .sorted{($0.window?.level.rawValue ?? 0)>($1.window?.level.rawValue ?? 0)}
                let candidates=ordered.filter { self.eligibleCatPaper($0) && $0.window?.screen==trip.screen &&
                    !$0.gestureBusy && !$0.editor.hasMarkedText() && CACurrentMediaTime()-$0.lastTyped>2 }
                trip.drawFall(candidates.map(\.catLedge),controllers:self.controllers)
                if fall.stage == .finished {self.finishCatTrip(land:true);self.updateCat()}
                return
            }
            let t=min(1,(CACurrentMediaTime()-trip.started)/trip.duration)
            trip.draw(t)
            if t>=1 {self.finishCatTrip(land:true);self.updateCat()}
        }
        trip.timer=timer;RunLoop.main.add(timer,forMode:.common)
    }
    private func finishCatTrip(land:Bool) {
        guard let trip=catTrip else{return}
        trip.close();catTrip=nil
        if land {
            let id=trip.fall?.caught?.id ?? trip.target.id
            catHost=id;catVisits[id]=CACurrentMediaTime()
            controllers[id]?.paper.cat.setPose(.rest,frame:0,left:trip.zodiac ? false:trip.pet.facingLeft)
            if trip.zodiac {
                // updateCat attaches the resident view after the travelling window retires.
                DispatchQueue.main.async { [weak self] in
                    guard let self,self.catHost==id,self.catTrip==nil,self.quietDesk != id else{return}
                    self.controllers[id]?.paper.exchangeWithDriver()
                }
            }
        } else if eligibleCatPaper(trip.source) {
            trip.source.paper.cat.isHidden=false;trip.source.paper.cat.settle();trip.source.paper.needsDisplay=true
        }
    }
}
