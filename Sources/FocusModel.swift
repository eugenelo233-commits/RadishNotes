import Foundation

struct StudyApp:Codable,Identifiable,Equatable {
    var id:String
    var name:String
}
enum FocusPhase:String,Codable { case focus,shortBreak,longBreak
    var title:String { self == .focus ? "专注" : self == .shortBreak ? "短休息" : "长休息" }
}
// A round advances only when the next work interval starts. During a
// break the counter still names the work interval that just finished.
struct FocusRounds:Codable,Equatable {
    static let range=1...99
    let total:Int
    var current=1
    var valid:Bool { Self.range.contains(total) && current>=1 && current<=total }
    var progress:String { "\(current)/\(total)" }
}
struct FocusState:Codable,Equatable {
    struct Record:Codable,Equatable { var session:UUID;var note:UUID;var seconds:Double;var ended:Date;var full:Bool }
    var records:[Record]?
    var taskID:UUID?
    // Optional additions preserve existing v1 saves. Rest is attached to a
    // note for presentation only. It can never be recorded as work.
    var restNoteID:UUID?
    var sessionMinutes:Int?
    var rounds:FocusRounds?
    var owner:UUID? {taskID ?? restNoteID}
    var readyForNext:Bool {restNoteID != nil && phase == .focus && taskID == nil}
    var betweenRounds:Bool {
        guard phase != .focus,restNoteID != nil,let rounds else{return false}
        return rounds.current < rounds.total
    }
    var waitingForBreak:Bool {phase != .focus && !running && !betweenRounds && remaining>=seconds}
    var endLabel:String {
        if waitingForBreak || readyForNext {return "收起计时条"}
        return (rounds?.total ?? 1)>1 ? "结束本组计时":"结束本段"
    }

    var schemaVersion=1
    var phase=FocusPhase.focus
    var running=false
    var remaining:Double=25*60
    var endAt:Date?
    var focusMinutes=25
    var breakMinutes=5
    var longBreakMinutes=15
    var tomatoes=0
    var sessionID=UUID()
    var allowedApps=[StudyApp(id:"notion.id",name:"Notion"),StudyApp(id:"com.openai.codex",name:"ChatGPT"),StudyApp(id:"com.openai.chat",name:"ChatGPT（兼容标识）"),StudyApp(id:"com.electron.lark",name:"飞书 / Lark")]
    var domains=["notion.so","notion.site","chatgpt.com","chat.openai.com","feishu.cn","larksuite.com"]
    var monitor=true
    var edgeSites=true
    var graceSeconds=30
    var systemReminders=true
    var pinned=true
    var color="sage"
    var material="cotton"
    var textureSeed:UInt64=31618
    var frame:String?
    var seconds:Double { Double((phase == .focus ? (sessionMinutes ?? focusMinutes) : phase == .shortBreak ? breakMinutes : longBreakMinutes)*60) }
    func remaining(at now:Date)->Double { running ? max(0,(endAt ?? now).timeIntervalSince(now)) : remaining }
    mutating func start(at now:Date) { guard !running else { return };if remaining<=0 { remaining=seconds };running=true;endAt=now.addingTimeInterval(remaining) }
    mutating func pause(at now:Date) { remaining=remaining(at:now);running=false;endAt=nil }
    mutating func reset() { running=false;endAt=nil;remaining=seconds;sessionID=UUID() }
    @discardableResult mutating func finishIfDue(at now:Date)->Bool {
        guard running,remaining(at:now)<=0 else { return false }
        if phase == .focus {
            let completedTask=taskID
            record(at:now,full:true);restNoteID=completedTask
            tomatoes += 1;phase=tomatoes%4==0 ? .longBreak : .shortBreak
            reset()
            // Only a deliberately selected series continues unattended.
            // The last break is optional, as it was in the single-round clock.
            if betweenRounds {start(at:now)}
        } else if betweenRounds {
            advanceRound(at:now)
        } else {
            phase = .focus;sessionMinutes=nil;rounds=nil;reset()
        }
        return true
    }
    mutating func advanceRound(at now:Date) {
        guard betweenRounds,let id=restNoteID else{return}
        rounds?.current += 1
        taskID=id;restNoteID=nil;phase = .focus
        reset();start(at:now)
    }
    mutating func restartRound(at now:Date) {
        guard phase == .focus,let id=taskID else{return}
        if finishIfDue(at:now) {return}
        record(at:now,full:false)
        taskID=id;reset();start(at:now)
    }
    mutating func record(at now:Date,full:Bool) {
        guard let taskID else{return}
        let elapsed=max(0,seconds-remaining(at:now))
        if elapsed>0 && !(records ?? []).contains(where:{$0.session==sessionID}) {
            if records == nil {records=[]};records?.append(Record(session:sessionID,note:taskID,seconds:elapsed,ended:now,full:full))
        }
        self.taskID=nil
    }
    mutating func closeSession(at date:Date) {
        if !finishIfDue(at:date) {record(at:date,full:false)}
        taskID=nil;restNoteID=nil;sessionMinutes=nil;rounds=nil;phase = .focus;reset()
    }
    mutating func beginTask(_ id:UUID,minutes:Int,rounds count:Int=1,at date:Date) {
        guard (1...120).contains(minutes),FocusRounds.range.contains(count) else{return}
        closeSession(at:date)
        taskID=id;sessionMinutes=minutes
        rounds=count>1 ? FocusRounds(total:count):nil
        remaining=seconds;start(at:date)
    }
    var valid:Bool {
        if let rounds {
            guard rounds.valid,sessionMinutes != nil,
                  phase == .focus ? (taskID != nil && restNoteID == nil) : (restNoteID != nil && taskID == nil) else{return false}
        }
        return schemaVersion==1 && (1...120).contains(sessionMinutes ?? focusMinutes) && (1...120).contains(focusMinutes) && (1...60).contains(breakMinutes) && (1...60).contains(longBreakMinutes) && remaining.isFinite && remaining>=0 && remaining<=7200 && tomatoes>=0 && (5...300).contains(graceSeconds)
    }
}
enum StudyVerdict:Equatable { case allowed,outside(String),unknown(String) }
enum StudyRules {
    static func cleanHost(_ value:String)->String? {
        let trimmed=value.trimmingCharacters(in:.whitespacesAndNewlines).lowercased()
        let url=URL(string:trimmed.contains("://") ? trimmed : "https://"+trimmed)
        guard let host=url?.host?.lowercased(),!host.isEmpty,!host.contains(" ") else { return nil }
        return host.hasSuffix(".") ? String(host.dropLast()) : host
    }
    static func allowed(host:String,domains:[String])->Bool {
        guard let h=cleanHost(host) else { return false }
        return domains.compactMap(cleanHost).contains { h==$0 || h.hasSuffix("."+$0) }
    }
    static func evaluate(appID:String,name:String,edgeHost:String?,edgeError:String?,state:FocusState,temporary:Set<String>=[])->StudyVerdict {
        if appID=="local.radishnotes.mac" { return .allowed }
        if appID=="com.microsoft.edgemac" && state.edgeSites {
            if let error=edgeError { return .unknown(error) }
            guard let host=edgeHost else { return .unknown("正在识别 Edge 网站…") }
            if allowed(host:host,domains:state.domains) || temporary.contains(host) { return .allowed }
            return .outside(host)
        }
        if state.allowedApps.contains(where:{$0.id==appID}) || temporary.contains(appID) { return .allowed }
        return .outside(name)
    }
}
struct DistractionTracker {
    var since:Date?
    var warned=false
    var current:StudyVerdict = .allowed
    mutating func update(_ verdict:StudyVerdict,at now:Date) {
        current=verdict
        if case .outside=verdict { if since==nil { since=now } }
        else { since=nil;warned=false }
    }
    mutating func shouldWarn(at now:Date,grace:Int)->Bool {
        guard case .outside=current,let since,!warned,now.timeIntervalSince(since)>=Double(grace) else { return false }
        warned=true;return true
    }
    mutating func clear() { since=nil;warned=false;current = .allowed }
}
