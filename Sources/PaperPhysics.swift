import AppKit
import QuartzCore

final class PaperPhysics {
    unowned let app:AppDelegate
    var world:PaperPhysicsWorld?
    private var timer:Timer?
    private var lastTick=0.0
    private var pointerMotion=PaperPointerMotion()
    private var startingFrames:[UUID:CGRect]=[:]
    private var screens:[CGRect]=[]
    private let captureFrames=ProcessInfo.processInfo.environment["RADISH_CAPTURE_PHYSICS_FRAMES"]=="1"
    private var frameCount=0
    var driver:UUID?
    var protectedEditor:UUID?
    var isApplying=false
    var isRunning:Bool { world != nil }
    var enabled:Bool { AppPreferences.zodiac && !PaperDesign.reduceMotion }
    var tuning:PaperMotionTuning { PaperMotionTuning(damping:AppPreferences.defaults.object(forKey:"paperDragDamping") as? Double ?? PaperMotionTuning.defaultDamping) }
    init(app:AppDelegate) { self.app=app }
    func begin(_ c:NoteWindowController,time:Double) {
        stop()
        driver=c.id
        screens=ScreenLayout.frames
        let bodies=app.store.notes.compactMap { n -> PaperBody? in
            guard !n.archived,let controller=app.controllers[n.id],let w=controller.window,w.isVisible,!controller.editor.hasMarkedText(), (controller === c || (!n.pinned && n.id != protectedEditor && !w.isKeyWindow && !controller.gestureBusy)),w.isOnActiveSpace,w.screen==c.window?.screen else { return nil }
            return PaperBody(id:n.id,frame:w.frame)
        }
        startingFrames=Dictionary(uniqueKeysWithValues:bodies.map{($0.id,$0.frame)})
        world=PaperPhysicsWorld(bodies:bodies,tuning:tuning);world?.zodiac=true;world?.begin(c.id,target:c.window!.frame.origin)
        pointerMotion.begin(at:c.window!.frame.origin,time:time);lastTick=CACurrentMediaTime();frameCount=0
        let t=Timer(timeInterval:1.0/60,repeats:true) { [weak self] _ in self?.tick() };timer=t;RunLoop.main.add(t,forMode:.common)
    }
    func target(_ point:CGPoint,time:Double) {
        guard world != nil else { return }
        pointerMotion.update(point,time:time)
        world?.target=point
    }
    func release(time:Double) {tick();world?.release(velocity:pointerMotion.released(at:time))}
    private func tick() {
        guard world != nil else {return}
        let now=CACurrentMediaTime();let dt=now-lastTick;lastTick=now
        world?.advance(dt,screens:screens)
        isApplying=true
        for body in world?.bodies ?? [] {
            guard let c=app.controllers[body.id],let w=c.window else {continue}
            let origin=CGPoint(x:body.frame.minX.rounded(),y:body.frame.minY.rounded())
            guard w.frame.origin != origin || body.active != c.paper.lifted else {continue}
            if c.editor.hasMarkedText() || (body.id != driver && (w.isKeyWindow || c.note.pinned || c.gestureBusy)) {
                stop();return
            }
            if w.frame.origin != origin { w.setFrameOrigin(origin) }
            if body.id != driver { c.paper.playPose=body.active ? 1:0 }
            c.paper.lifted=body.active
        }
        isApplying=false;frameCount += 1
        if captureFrames,frameCount==6 || frameCount==18 {
            for body in world?.bodies ?? [] where body.active { if let c=app.controllers[body.id],let image=RuntimeEvidence.image(c.paper) { RuntimeEvidence.save(image,name:"physics-frame-\(frameCount)-\(body.id)") } }
        }
        if world?.moving != true { stop() }
    }
    func stop() {
        timer?.invalidate();timer=nil
        guard let completed=world else { return }
        world=nil;isApplying=false
        for body in completed.bodies {
            if let c=app.controllers[body.id] {
                c.paper.playPose=0;c.paper.lifted=false
                if let w=c.window, startingFrames[body.id] != w.frame {
                    let fit=ScreenLayout.fit(w.frame,in:ScreenLayout.frames)
                    if fit != w.frame {c.applying=true;w.setFrame(fit,display:true);c.applying=false}
                    c.captureFrame();c.rememberHome()
                }
            }
        }
        app.store.flush()
        if let folder=RuntimeEvidence.folder {
            let data:[String:Any]=["frames":frameCount,"damping":completed.tuning.damping,"collisions":completed.collisionCount,"bodies":completed.bodies.map{["id":$0.id.uuidString,"before":NSStringFromRect(startingFrames[$0.id] ?? .zero),"after":NSStringFromRect(app.controllers[$0.id]?.window?.frame ?? $0.frame)]}]
            if let json=try? JSONSerialization.data(withJSONObject:data,options:[.prettyPrinted,.sortedKeys]) { try? json.write(to:folder.appendingPathComponent("physics-result.json")) }
        }
    }
}
