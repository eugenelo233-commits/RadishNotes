import Foundation

// Transient presentation only. The deadline, note color and paper age are independent.
enum DriverFace:String,CaseIterable {
    case relaxed, idle, worried, angry, heckled
    func resource(_ kind:Int)->String {
        self == .idle ? "driver-\(kind)" : "driver-\(kind)-\(rawValue)"
    }
}

struct DeskMood {
    enum Phase { case regular, soon, urgent, late, finished }
    let phase:Phase
    let face:DriverFace
    let quip:String
    let readout:String?
    let minutes:Int?
    // 0 = green, 1 = warm yellow, 2 = orange, 3 = red. Interpolate
    // from the actual time, not from the rounded text in the display.
    let signal:Double
    static func signal(seconds:TimeInterval)->Double {
        if seconds>10800 {return max(0,(21600-seconds)/10800)}
        if seconds>1800 {return 1+(10800-seconds)/9000}
        return 2+max(0,min(1,(1800-seconds)/1800))
    }
    static let greetings=["在的在的，您说","包在我身上","好呀，您先讲","嗯嗯，仔细听着呢","这就安排上","好嘞，配合您","已经在路上啦","没问题，听您的","细节还可以再磨磨","早呀，元气满满","随时听您安排","刚在想您的方案"]


    // The animal's job and habitual complaint should sound different even with
    // the portrait hidden. Each line must fit a narrow note at its native size.
    struct Voice {
        let badge:String
        let idle,soon,angry,cat:String
        init(_ badge:String,_ idle:String,_ soon:String,_ angry:String,_ cat:String) {
            self.badge=badge;self.idle=idle;self.soon=soon;self.angry=angry;self.cat=cat
        }
    }
    static let voices=[
        Voice("子鼠","我先潜个水","群里怎么又在找我","谁把我供出来的？","你没见过我"),
        Voice("丑牛","好的，收到。","草还没嚼完呢","这活也归我？！","你来拉两圈"),
        Voice("寅虎","谁赞成，谁反对？","先把会散了","别再加一页了！","谁准你摸头的？"),
        Voice("卯兔","我听着呢，嗯。","耳朵都听出茧了","又要今天交？！","耳朵不是逗猫棒"),
        Voice("辰龙","小事，改天施法","云都调过来了","这雨你来下！","别扒拉我胡子"),
        Voice("巳蛇","我绕开这场会","这饼越画越圆了","别再给我画饼！","尾巴各管各的"),
        Voice("午马","马上，马上。","缰绳都冒烟了","我只有四条腿！","不接顺风单"),
        Voice("未羊","我都行，你们定","又要薅哪一块？","毛都给薅秃了！","别踩，真羊毛"),
        Voice("申猴","这版叫最终版","最终版又多了个二","改回第一版？！","你也来提意见？"),
        Voice("酉鸡","早，快下班了吗","这钟走得有点快","我打鸣都没这么勤！","别碰我的发型"),
        Voice("戌狗","我闻到了加班","这锅怎么这么香","锅又是我的？！","你来替我值班？"),
        Voice("亥猪","我在闭眼构思","午觉先欠着","谁把闹钟调快了！","让半边，别打呼")
    ]
    init(_ note:Note,at now:Date,catEncounter:Bool=false,attentive:Bool=false) {
        let voice=Self.voices[note.species]
        guard note.activeTask else {
            phase = .finished;signal=0;face = .relaxed;quip="收工";readout=nil;minutes=nil;return
        }
        let remaining=note.dueAt.map{$0.timeIntervalSince(now)}
        signal=remaining.map(Self.signal(seconds:)) ?? 0
        minutes=remaining.map{Int(min(9999,max(0,ceil($0/60))))}
        let normal:DriverFace,message:String
        switch DeadlineState.evaluate(note,now:now) {
        case .none,.distant:
            phase = .regular;normal=attentive ? .relaxed:.idle
            message=attentive ? Self.greetings[note.species]:voice.idle;readout=nil
        case .soon:
            phase = .soon;normal = .worried;message=voice.soon;readout="还剩 \(minutes ?? 0) 分"
        case .urgent:
            phase = .urgent;normal = .angry;message=voice.angry
            readout=(remaining ?? 0)<60 ? "不足 1 分" : "还剩 \(minutes ?? 0) 分"
        case .overdue:
            phase = .late;normal = .angry;message=voice.angry;readout="已逾期"
        }
        face=catEncounter ? .heckled:normal
        quip=catEncounter ? voice.cat:message
    }
}
