import AppKit
import SwiftUI
import UniformTypeIdentifiers

// Only custom plans use a dialog. The four 25-minute choices start directly.
final class FocusPlanPicker:NSView,NSTextFieldDelegate {
    private let minutesField=NSTextField(),roundsField=NSTextField()
    private let minutesStep=NSStepper(),roundsStep=NSStepper()
    private let summary=NSTextField(labelWithString:"")
    private weak var confirm:NSButton?
    var choice:(minutes:Int,rounds:Int)? {
        guard let m=Int(minutesField.stringValue.trimmingCharacters(in:.whitespacesAndNewlines)),
              let r=Int(roundsField.stringValue.trimmingCharacters(in:.whitespacesAndNewlines)),
              (1...120).contains(m),FocusRounds.range.contains(r) else{return nil}
        return (m,r)
    }
    init(minutes:Int,rounds:Int) {
        super.init(frame:CGRect(x:0,y:0,width:272,height:100))
        func row(_ label:String,_ field:NSTextField,_ step:NSStepper,_ unit:String,_ value:Int,_ limit:Int,y:CGFloat) {
            let title=NSTextField(labelWithString:label)
            title.frame=CGRect(x:0,y:y+3,width:78,height:20)
            field.stringValue=String(value)
            field.frame=CGRect(x:84,y:y,width:85,height:25)
            field.alignment = .center
            field.font = .monospacedDigitSystemFont(ofSize:14,weight:.medium)
            field.delegate=self
            field.setAccessibilityLabel(label)
            step.frame=CGRect(x:170,y:y-2,width:20,height:29)
            step.minValue=1;step.maxValue=Double(limit);step.valueWraps=false;step.integerValue=value
            step.target=self;step.action = #selector(adjust(_:))
            step.setAccessibilityLabel("调整"+label)
            let suffix=NSTextField(labelWithString:unit)
            suffix.frame=CGRect(x:196,y:y+3,width:69,height:20)
            [title,field,step,suffix].forEach{addSubview($0)}
        }
        row("每轮专注",minutesField,minutesStep,"分钟",minutes,120,y:70)
        row("专注轮数",roundsField,roundsStep,"轮",rounds,FocusRounds.range.upperBound,y:35)
        summary.frame=CGRect(x:0,y:2,width:272,height:20)
        summary.font = .systemFont(ofSize:12)
        addSubview(summary)
        updateSummary()
    }
    required init?(coder:NSCoder){fatalError()}
    func controlTextDidChange(_ obj:Notification) {updateSummary()}
    @objc private func adjust(_ step:NSStepper) {
        let field=step === minutesStep ? minutesField:roundsField
        field.stringValue=String(step.integerValue)
        updateSummary()
    }
    private func updateSummary() {
        confirm?.isEnabled=choice != nil
        if let plan=choice {
            minutesStep.integerValue=plan.minutes;roundsStep.integerValue=plan.rounds
            summary.stringValue="专注共 \(plan.minutes*plan.rounds) 分钟"+(plan.rounds>1 ? " · 不含轮间休息":"")
            summary.textColor = .secondaryLabelColor
        } else {
            summary.stringValue="请输入 1–120 分钟、1–99 轮的整数"
            summary.textColor = .systemRed
        }
    }
    func makeAlert()->NSAlert {
        let alert=NSAlert()
        alert.messageText="自定义专注"
        alert.informativeText="轮间自动休息，最后一轮结束即停止。"
        alert.accessoryView=self
        confirm=alert.addButton(withTitle:"开始")
        alert.addButton(withTitle:"取消")
        alert.window.initialFirstResponder=minutesField
        minutesField.nextKeyView=roundsField
        updateSummary()
        return alert
    }
    func ask()->(minutes:Int,rounds:Int)? {
        let alert=makeAlert()
        guard alert.runModal() == .alertFirstButtonReturn else{return nil}
        return choice
    }
}

struct FocusSettingsView:View {
    @ObservedObject var focus:FocusStore
    @State var domainsText=""
    func binding<T>(_ key:WritableKeyPath<FocusState,T>)->Binding<T> { Binding(get:{focus.state[keyPath:key]},set:{value in _=focus.change{$0[keyPath:key]=value};focus.updateMonitor()}) }
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:14) {
                Text("便签上的番茄钟").font(.title2)
                Text("右键便签，选择「专注这件事」。每轮 25 分钟，可直接选 1–4 轮。在「自定义」里可同时调整时长和轮数。").font(.caption).foregroundStyle(.secondary)
                Text("已完成 \(focus.state.tomatoes) 轮").font(.headline)
                if focus.state.owner != nil {Text(focus.status).font(.caption)}
                if let error=focus.error {Text(error).font(.caption).foregroundStyle(.red)}
                HStack {
                    Stepper("自定义初值 \(focus.state.focusMinutes) 分",value:binding(\.focusMinutes),in:1...120)
                    Stepper("短休息 \(focus.state.breakMinutes) 分",value:binding(\.breakMinutes),in:1...60)
                }.disabled(focus.state.owner != nil || focus.state.running)
                Text("多轮之间自动休息，累计每四轮长休息 \(focus.state.longBreakMinutes) 分钟。最后一轮结束后停止。暂停或休息时所有便签恢复亮度。睡眠、锁屏和正常退出会暂停。").font(.caption).foregroundStyle(.secondary)
                Toggle("离开学习名单后提醒",isOn:binding(\.monitor))
                Picker("宽限时间",selection:binding(\.graceSeconds)) { ForEach([15,30,60,120],id:\.self){Text("\($0) 秒").tag($0)} }
                Toggle("使用系统本地提醒（无声）",isOn:binding(\.systemReminders))
                Divider()
                Text("学习应用").font(.headline)
                ForEach(focus.state.allowedApps){ app in HStack { Text(app.name);Spacer();Button("移除") {_=focus.change{$0.allowedApps.removeAll{$0.id==app.id}};focus.updateMonitor()}.buttonStyle(.borderless) } }
                Button("添加应用…") {
                    let panel=NSOpenPanel();panel.directoryURL=URL(fileURLWithPath:"/Applications");panel.allowedContentTypes=[.applicationBundle];panel.canChooseDirectories=false;panel.allowsMultipleSelection=true
                    if panel.runModal() == .OK { panel.urls.forEach{focus.addApp(url:$0)} }
                }
                Divider()
                Toggle("在 Edge 中按学习网站判断",isOn:binding(\.edgeSites))
                Text("每行一个域名，自动包含其子域名。课程视频网站可永久添加，也可在提醒时只放行本轮。").font(.caption).foregroundStyle(.secondary)
                TextEditor(text:$domainsText).font(.system(size:12,design:.monospaced)).frame(height:100).border(Color.secondary.opacity(0.25))
                HStack { Button("保存网站名单") {let domains=domainsText.components(separatedBy:.newlines).compactMap(StudyRules.cleanHost);_=focus.change{$0.domains=Array(Set(domains)).sorted()};focus.updateMonitor()};Button("检查 Edge 授权") {focus.checkEdge()} }
                Text(focus.edgeStatus).font(.caption).foregroundStyle(.secondary)
                Text("仅专注时读取前台应用名称和 Edge 当前域名，全部在本机判断；不录屏、不读取聊天或网页正文、不保存浏览历史。看视频不等于分心，提醒只表示离开了你设置的名单。").font(.caption).foregroundStyle(.secondary)
            }.padding(20)
        }.frame(width:470,height:540).onAppear{domainsText=focus.state.domains.joined(separator:"\n")}
    }
}
