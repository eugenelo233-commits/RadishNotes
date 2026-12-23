// Contact sheets of native window captures. No mock notes, no added window shadows.
// swift Tools/CalmGallery.swift <inline> <candidate> <moods> <output>
import AppKit

let args=CommandLine.arguments
precondition(args.count==5)
let timer=URL(fileURLWithPath:args[1]),new=URL(fileURLWithPath:args[2]),moods=URL(fileURLWithPath:args[3]),output=URL(fileURLWithPath:args[4])
try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
let light=NSColor(srgbRed:0.965,green:0.944,blue:0.88,alpha:1)
let quiet=NSColor(srgbRed:0.72,green:0.79,blue:0.76,alpha:1)
let accent=NSColor(srgbRed:1,green:0.77,blue:0.51,alpha:1)
var height:CGFloat=0
func label(_ text:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ color:NSColor,_ weight:NSFont.Weight = .regular) {
    let attrs:[NSAttributedString.Key:Any]=[.font:NSFont.systemFont(ofSize:size,weight:weight),.foregroundColor:color]
    (text as NSString).draw(at:CGPoint(x:x,y:height-y-1.24*size),withAttributes:attrs)
}
func draw(_ base:URL,_ name:String,_ x:CGFloat,_ y:CGFloat,_ size:CGSize,part:CGRect?=nil) {
    let url=base.appendingPathComponent(name+".png")
    guard let image=NSImage(contentsOf:url) else{fatalError("Missing \(url.path)")}
    let target=CGRect(x:x,y:height-y-size.height,width:size.width,height:size.height)
    let source=part.map{CGRect(x:$0.minX*image.size.width,y:$0.minY*image.size.height,width:$0.width*image.size.width,height:$0.height*image.size.height)} ?? .zero
    image.draw(in:target,from:source,operation:.sourceOver,fraction:1)
}
func sheet(_ name:String,_ w:CGFloat,_ h:CGFloat,body:()->Void) throws {
    height=h
    let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(w*2),pixelsHigh:Int(h*2),bitsPerSample:8,
                             samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    rep.size=CGSize(width:w,height:h)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:rep)
    NSGraphicsContext.current?.imageInterpolation = .high
    let top=NSColor(srgbRed:0.193,green:0.250,blue:0.245,alpha:1)
    let bottom=NSColor(srgbRed:0.094,green:0.124,blue:0.131,alpha:1)
    NSGradient(starting:top,ending:bottom)!.draw(in:CGRect(x:0,y:0,width:w,height:h),angle:-65)
    body()
    NSGraphicsContext.restoreGraphicsState()
    try rep.representation(using:.png,properties:[:])!.write(to:output.appendingPathComponent(name+".png"))
}
try sheet("zodiac",1100,772) {
    label("十二生肖碰碰车",30,22,23,light,.semibold)
    label("萝卜便签   /   0.5.6",946,30,13,accent,.medium)
    for i in 0..<12 {
        let x=CGFloat(i%4)*265+30,y=CGFloat(i/4)*223+70
        draw(new,String(format:"zodiac-%02d",i),x,y,CGSize(width:248,height:207))
    }
    label("隔离便签的运行画面   ·   按生肖顺序排列",30,737,11,quiet)
}
try sheet("paper",881,565) {
    label("纸张与陪伴猫咪",28,20,22,light,.semibold)
    label("萝卜便签   /   0.5.6",726,29,13,accent,.medium)
    for (i,material) in ["fiber","recycled","cotton"].enumerated() {
        let x=28+CGFloat(i)*280
        draw(new,"paper-"+material,x,66,CGSize(width:266,height:215))
        label(["纤维纸   ·   布偶猫","再生纸   ·   大橘","棉麻纸   ·   银渐层"][i],x+2,294,14,light,.medium)
        let source=CGRect(x:165.0/266,y:6.0/215,width:83.0/266,height:54.0/215)
        draw(new,"pose-\(i)-\(i+1)",x+2,333,CGSize(width:258,height:168),part:source)
        label(["挥爪","下落","挂在纸边"][i]+"   /   窗口局部放大",x+2,516,12,quiet)
    }
}
let mint=NSColor(srgbRed:0.59,green:0.91,blue:0.82,alpha:1)
try sheet("focus",634,572) {
    label("把注意力留在这张便签上",28,19,22,light,.semibold)
    label("萝卜便签    /    0.5.6",480,28,12,mint,.medium)
    let names=["other","work","full-paper","rest-offer"]
    let labels=["旁边的待办","当前专注   ·   布偶来陪你","切换到纸质拟真","到点了   ·   自己决定何时休息"]
    for i in 0..<4 {
        let x=CGFloat(i%2)*299+28,y=CGFloat(i/2)*237+63
        label(labels[i],x+4,y,13,i==0 ? quiet:mint,.medium)
        draw(timer,names[i],x,y+24,CGSize(width:278,height:194))
    }
    label("隔离便签实窗采样    /    上方为 25 分钟专注，下方右侧取自 1 分钟实测结束时。",30,536,11,quiet)
}
try sheet("light",918,286) {
    label("离截止还有多久？",28,17,21,light,.semibold)
    label("萝卜便签    /    0.5.6",756,25,13,mint,.medium)
    let times=["6 小时","4 小时 25 分","3 小时","1 小时 30 分","30 分钟","3 分钟"]
    let part=CGRect(x:0,y:133.0/194.0,width:1,height:61.0/194.0)
    for (i,n) in ["green","lime","yellow","amber","orange","red"].enumerated() {
        let x=CGFloat(i%3)*292+28,y=CGFloat(i/3)*105+60
        label(times[i],x+4,y,13,accent,.medium)
        draw(timer,"lamp-"+n,x,y+20,CGSize(width:278,height:61),part:part)
    }
}
try sheet("faces",1112,964) {
    label("惬意，直到猫咪又碰了它一下",26,18,21,light,.semibold)
    label("萝卜便签    /    0.5.6",949,26,13,mint,.medium)
    for (j,key) in ["relaxed","idle","first","heckled"].enumerated() {
        let x=CGFloat(j)*267+23
        label(["独自休息","鼠标经过","第一爪   ·   淡定","第二爪   ·   被逗烦了"][j],x+5,58,14,mint,.medium)
        for i in 0..<12 {
            let y=CGFloat(i)*71+88
            draw(moods,String(format:"mood-%02d-",i)+key,x,y,CGSize(width:262,height:60),
                 part:CGRect(x:0,y:118.0/178,width:1,height:60.0/178))
        }
    }
}
try sheet("clock",926,326) {
    label("同一张任务便签",30,20,20,light,.semibold)
    for (i,n) in ["halfway","rest-offer","break"].enumerated(){
        let x=CGFloat(i)*296+28
        label(["专注中","本轮结束，等待确认","手动开始休息"][i],x+5,63,14,mint,.medium)
        draw(timer,n,x,89,CGSize(width:278,height:194))
    }
    label("隔离测试中将专注与短休息分别设为 1 分钟。计时结束保留待办。",30,294,12,quiet)
}
