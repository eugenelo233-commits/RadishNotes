import AppKit
import Combine
import UserNotifications

final class FocusStore:NSObject,ObservableObject {
    @Published var state=FocusState()
    @Published var remaining:Double=1500
    @Published var message="我是小萝卜，陪你把一件事做好。"
    @Published var warning=false {didSet {if warning != oldValue {onTick?()}}}
    @Published var status="开始专注后，才会检查学习名单。" {didSet {if status != oldValue {onTick?()}}}
    @Published var error:String? {didSet {if error != oldValue {onTick?()}}}
    @Published var edgeStatus="仅识别当前域名，不读取网页正文"
    private let directory:URL
    private var uptimeEnd:TimeInterval?
    private var elapsedRemaining:Double { uptimeEnd.map {max(0,$0-ProcessInfo.processInfo.systemUptime)} ?? state.remaining }
    private var timer:Timer?
    private var tracker=DistractionTracker()
    private var temporary=Set<String>()
    private var outsideKey:String?
    private var outsideName:String?
    private let edge=EdgeSiteReader()
    private var lastEdgeRead=Date.distantPast
    private var lastCheckpoint=Date.distantPast
    private var blocked=false
    private var notificationGeneration=0
    private var syncing=false
    var isReconciling:Bool { syncing }
    var onIdle:(()->Void)?
    private var warningToken:UUID?
    private var submittedWarning:UUID?
    var onTick:(()->Void)?
    var onChange:(()->Void)?
    init(directory:URL) {
        self.directory=directory;super.init()
        let file=directory.appendingPathComponent("focus.json")
        if FileManager.default.fileExists(atPath:file.path) {
            do {
                let loaded=try JSONDecoder().decode(FocusState.self,from:Data(contentsOf:file))
                guard loaded.valid else { throw NSError(domain:"Focus",code:1,userInfo:[NSLocalizedDescriptionKey:"番茄钟数据版本或字段无效，原文件已保留。"] ) }
                state=loaded
                if state.phase != .focus && state.owner==nil {
                    state.restNoteID=state.records?.last(where:{$0.full})?.note
                }
                if state.running { state.running=false;state.endAt=nil;message="上次计时已暂停，准备好后继续。" }
            } catch { blocked=true;self.error=error.localizedDescription }
        }
        remaining=state.remaining
        let center=NSWorkspace.shared.notificationCenter
        center.addObserver(self,selector:#selector(applicationActivated(_:)),name:NSWorkspace.didActivateApplicationNotification,object:nil)
        center.addObserver(self,selector:#selector(suspend),name:NSWorkspace.willSleepNotification,object:nil)
        center.addObserver(self,selector:#selector(suspend),name:NSWorkspace.sessionDidResignActiveNotification,object:nil)
        syncNotifications()
    }
    func save(_ value:FocusState)->Bool {
        guard !blocked else { return false }
        do {
            let encoder=JSONEncoder();encoder.outputFormatting=[.prettyPrinted,.sortedKeys]
            try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
            let path=directory.appendingPathComponent("focus.json")
            if let old=try? Data(contentsOf:path),(try? JSONDecoder().decode(FocusState.self,from:old))?.valid==true { try old.write(to:directory.appendingPathComponent("focus.backup.json"),options:.atomic) }
            try encoder.encode(value).write(to:path,options:.atomic);error=nil;return true
        } catch { self.error="番茄钟尚未保存：\(error.localizedDescription)";return false }
    }
    @discardableResult func change(_ body:(inout FocusState)->Void)->Bool {
        var next=state
        if next.running { next.endAt=Date().addingTimeInterval(elapsedRemaining) }
        body(&next)
        if next.running { next.remaining=next.remaining(at:Date()) }
        guard next.valid,save(next) else {return false}
        state=next;uptimeEnd=next.running ? ProcessInfo.processInfo.systemUptime+next.remaining:nil
        remaining=next.remaining(at:Date());onChange?();return true
    }
    func sanitizedForHistoryCleanup()->FocusState? {
        guard !blocked else{return nil}
        var current=state;current.records=[]
        if current.running {current.remaining=elapsedRemaining;current.endAt=Date().addingTimeInterval(current.remaining)}
        return current
    }
    func startTask(_ id:UUID,minutes:Int,rounds:Int=1) {
        guard (1...120).contains(minutes),FocusRounds.range.contains(rounds),
              change({$0.beginTask(id,minutes:minutes,rounds:rounds,at:Date())}) else{return}
        temporary.removeAll()
        startClock()
    }
    func restartRound() {
        guard state.phase == .focus,state.taskID != nil,change({$0.restartRound(at:Date())}) else{return}
        transitionClock()
    }
    func nextRound() {
        guard state.betweenRounds,change({$0.advanceRound(at:Date())}) else{return}
        transitionClock()
    }
    func endTask() {
        guard state.owner != nil || state.phase != .focus,
              change({$0.closeSession(at:Date())}) else{return}
        timer?.invalidate();timer=nil;temporary.removeAll();clearWarning()
        status="本段已结束。";syncNotifications()
    }
    func toggle() {
        if state.running { pause();return }
        if state.readyForNext,let id=state.restNoteID {startTask(id,minutes:25);return}
        guard state.phase != .focus || state.taskID != nil else{return}
        guard change({$0.start(at:Date())}) else {return}
        startClock()
    }
    private func startClock(requestPermission:Bool=true) {
        clearWarning();lastCheckpoint=Date()
        status=state.phase == .focus ? (state.monitor ? "专注中，正在检查学习名单。":"名单提醒已关闭。") :
            (state.betweenRounds ? "休息后自动开始下一轮。":"休息时间，不检查应用。")
        timer?.invalidate()
        let beat=Timer(timeInterval:1,repeats:true){[weak self] _ in self?.tick()}
        beat.tolerance=0.08;timer=beat;RunLoop.main.add(beat,forMode:.common)
        if requestPermission && state.systemReminders {
            UNUserNotificationCenter.current().requestAuthorization(options:[.alert,.sound]) { _,_ in DispatchQueue.main.async { self.syncNotifications() } }
        }
        syncNotifications();observeFront(force:true);RuntimeEvidence.focusEvent(self,"started")
    }
    func pause() {
        guard state.running else { return }
        // Sleep and quit can race the timer's final beat. Settle that beat
        // first so a restored zero-second interval cannot run twice.
        let session=state.sessionID
        guard change({value in
            let now=Date()
            _=value.finishIfDue(at:now)
            if value.running {value.pause(at:now)}
        }) else { return }
        if session != state.sessionID {temporary.removeAll()}
        timer?.invalidate();timer=nil;clearWarning();status="计时暂停，不检查学习名单。";message="小萝卜替你守着，准备好再继续。";syncNotifications();RuntimeEvidence.focusEvent(self,"paused")
    }
    @objc func suspend() { pause() }
    private func transitionClock() {
        temporary.removeAll()
        if state.running {
            startClock(requestPermission:false)
        } else {
            timer?.invalidate();timer=nil;clearWarning()
            status=state.readyForNext ? "休息结束，可以开始新的专注。" : "专注已完成，可以休息或收起计时条。"
            message=status
            syncNotifications()
        }
    }
    func tick() {
        guard state.running else{return}
        let now=Date();remaining=elapsedRemaining
        if remaining<=0 {
            guard change({$0.endAt=now;$0.finishIfDue(at:now)}) else {return}
            transitionClock()
            RuntimeEvidence.focusEvent(self,"finished");return
        }
        onTick?()
        if now.timeIntervalSince(lastCheckpoint)>=15 {
            var checkpoint=state;checkpoint.remaining=remaining
            if save(checkpoint) { lastCheckpoint=now }
        }
        guard state.phase == .focus,state.monitor else {return}
        observeFront(force:false)
        if tracker.shouldWarn(at:now,grace:state.graceSeconds) {
            warning=true;message="咦，离开学习名单一会儿了。我们回来继续吧？";warningToken=UUID();syncNotifications();RuntimeEvidence.focusEvent(self,"warning")
        }
    }
    @objc func applicationActivated(_ n:Notification) { guard state.running,state.phase == .focus,state.monitor else { return };observeFront(force:true) }
    func observeFront(force:Bool) {
        guard state.running,state.phase == .focus,state.monitor,let app=NSWorkspace.shared.frontmostApplication,let id=app.bundleIdentifier else { return }
        if id=="local.radishnotes.mac" {
            if !warning { tracker.update(.unknown("正在使用便签"),at:Date());status="正在使用便签，暂不判断分心。" }
            return
        }
        let name=app.localizedName ?? id
        if id=="com.microsoft.edgemac",state.edgeSites {
            if force { accept(.unknown("正在识别 Edge 网站…"),key:id) }
            if force || Date().timeIntervalSince(lastEdgeRead)>=4 {
                let session=state.sessionID
                lastEdgeRead=Date()
                edge.read { [weak self] host,error in
                    guard let self,self.state.sessionID==session,self.state.running,self.state.phase == .focus,self.state.monitor,self.state.edgeSites,NSWorkspace.shared.frontmostApplication?.bundleIdentifier==id else { return }
                    self.edgeStatus=error ?? "已识别网站：\(host ?? "未知")"
                    self.accept(StudyRules.evaluate(appID:id,name:name,edgeHost:host,edgeError:error,state:self.state,temporary:self.temporary),key:host ?? id)
                }
            }
        } else { accept(StudyRules.evaluate(appID:id,name:name,edgeHost:nil,edgeError:nil,state:state,temporary:temporary),key:id) }
    }
    private func accept(_ verdict:StudyVerdict,key:String) {
        tracker.update(verdict,at:Date())
        switch verdict {
        case .allowed:
            if warning { message="欢迎回来，继续一点点推进。" };clearWarning(keepTracker:true);status="在学习名单内，小萝卜安心陪着你。"
        case .outside(let name):
            outsideKey=key;outsideName=name;status="当前：\(name) · 名单外超过 \(state.graceSeconds) 秒提醒"
        case .unknown(let reason): clearWarning(keepTracker:true);status=reason
        }
    }
    private func clearWarning(keepTracker:Bool=false) {
        let changed=warning || warningToken != nil
        warning=false;warningToken=nil
        if !keepTracker { tracker.clear() }
        if changed { syncNotifications() }
    }
    func allowThisSession() {
        guard let key=outsideKey else { return };temporary.insert(key);clearWarning();message="本轮放行 \(outsideName ?? "这个应用")。课程视频也可以安心看。";status="本轮临时放行，不修改永久名单。";RuntimeEvidence.focusEvent(self,"temporary-allowed")
    }
    func checkEdge() { edgeStatus="等待 Edge 自动化授权…";edge.read { [weak self] host,error in self?.edgeStatus=error ?? "识别成功：\(host ?? "无网页")" } }
    func updateMonitor() {
        clearWarning();lastEdgeRead = .distantPast
        if state.running && state.phase == .focus && !state.monitor {status="名单提醒已关闭。"}
        observeFront(force:true);syncNotifications()
    }
    func addApp(url:URL) {
        guard let bundle=Bundle(url:url),let id=bundle.bundleIdentifier else { return }
        let name=bundle.object(forInfoDictionaryKey:"CFBundleDisplayName") as? String ?? bundle.object(forInfoDictionaryKey:"CFBundleName") as? String ?? url.deletingPathExtension().lastPathComponent
        _ = change { if !$0.allowedApps.contains(where:{$0.id==id}) { $0.allowedApps.append(StudyApp(id:id,name:name)) } };updateMonitor()
    }
    func syncNotifications() {
        notificationGeneration += 1;guard !syncing else { return };syncing=true
        Task { @MainActor in
            let center=UNUserNotificationCenter.current()
            while true {
                let generation=notificationGeneration
                let snapshot=state;let token=warningToken
                let settings=await center.notificationSettings();let pending=await center.pendingNotificationRequests()
                if generation != notificationGeneration { continue }
                let permitted=snapshot.systemReminders && (settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional)
                let end=snapshot.running ? snapshot.endAt : nil
                if !permitted || end==nil { center.removePendingNotificationRequests(withIdentifiers:["radishFocus.timer"]) }
                if !permitted || token==nil { center.removePendingNotificationRequests(withIdentifiers:["radishFocus.distraction"]);center.removeDeliveredNotifications(withIdentifiers:["radishFocus.distraction"]) }
                if permitted,let end,end>Date() {
                    let fingerprint="\(snapshot.sessionID)|\(Int64(end.timeIntervalSince1970))"
                    if !pending.contains(where:{$0.identifier=="radishFocus.timer" && $0.content.userInfo["fingerprint"] as? String==fingerprint}) {
                        let content=UNMutableNotificationContent()
                        content.title=snapshot.phase == .focus ? "这一轮专注完成了" : "休息结束了"
                        content.body="回到当前便签，选择下一步。"
                        if let plan=snapshot.rounds {
                            if snapshot.betweenRounds {
                                content.body="正在进行第 \(plan.current+1)/\(plan.total) 轮专注。"
                            } else if snapshot.phase == .focus {
                                content.body=plan.current<plan.total ? "第 \(plan.progress) 轮完成，休息后自动继续。" : "\(plan.total) 轮全部完成。任务由你决定是否勾选。"
                            }
                        }
                        content.userInfo=["kind":"focus","fingerprint":fingerprint]
                        let trigger=UNTimeIntervalNotificationTrigger(timeInterval:max(1,end.timeIntervalSinceNow),repeats:false)
                        try? await center.add(UNNotificationRequest(identifier:"radishFocus.timer",content:content,trigger:trigger))
                    }
                }
                if permitted,let token,token != submittedWarning,generation==notificationGeneration {
                    let content=UNMutableNotificationContent();content.title="小萝卜等你回来";content.body="离开学习名单一会儿了。如果正在看课程，可以在便签计时条中选择本轮放行。";content.userInfo=["kind":"focus"]
                    try? await center.add(UNNotificationRequest(identifier:"radishFocus.distraction",content:content,trigger:UNTimeIntervalNotificationTrigger(timeInterval:1,repeats:false)));submittedWarning=token
                }
                if generation==notificationGeneration { break }
            }
            syncing=false;let callback=onIdle;onIdle=nil;callback?()
        }
    }
    func shutdown()->Bool {
        if blocked { return true }
        if state.running { pause() }
        return error==nil
    }
}
