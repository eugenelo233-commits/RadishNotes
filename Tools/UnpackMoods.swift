// Lossless atlas extraction for the 0.5.5 and 0.5.6 desk sets. Read-only source PNGs.
// swift Tools/UnpackMoods.swift <atlas-directory> <new-resource-directory>
import AppKit
let args=CommandLine.arguments
precondition(args.count==3)
let input=URL(fileURLWithPath:args[1]),destination=URL(fileURLWithPath:args[2])
try FileManager.default.createDirectory(at:destination,withIntermediateDirectories:true)
func extract(_ name:String,rows:[Int],cols:[Int],key:(Int,Int)->String)throws {
    let data=try Data(contentsOf:input.appendingPathComponent(name+".png"))
    guard let rep=NSBitmapImageRep(data:data),let image=rep.cgImage,rep.hasAlpha else{fatalError("Missing RGBA atlas \(name)")}
    precondition(rep.pixelsWide==cols.last && rep.pixelsHigh==rows.last)
    for y in 0..<rows.count-1 { for x in 0..<cols.count-1 {
        let cell=CGRect(x:cols[x],y:rows[y],width:cols[x+1]-cols[x],height:rows[y+1]-rows[y])
        var l=cols[x+1],r=cols[x],t=rows[y+1],b=rows[y],edge=0
        for row in rows[y]..<rows[y+1] {for col in cols[x]..<cols[x+1] {
            if rep.colorAt(x:col,y:row)!.alphaComponent<0.29 {continue}
            l=min(l,col);r=max(r,col);t=min(t,row);b=max(b,row)
            if col==cols[x] || col==cols[x+1]-1 || row==rows[y] || row==rows[y+1]-1 {edge+=1}
        }}
        let rect=CGRect(x:l,y:t,width:r-l+1,height:b-t+1).insetBy(dx:-2,dy:-2).intersection(cell)
        precondition(rect.width>200 && rect.height>200)
        let filename=key(y,x)
        let sliced=NSBitmapImageRep(cgImage:image.cropping(to:rect)!)
        print(filename,rect,"edge",edge)
        try sliced.representation(using:.png,properties:[:])!.write(to:destination.appendingPathComponent(filename+".png"),options:.atomic)
    }}
}
if FileManager.default.fileExists(atPath:input.appendingPathComponent("relaxed.png").path) {
    try extract("relaxed",rows:[0,362,724,1086],cols:[0,362,724,1086,1448]){row,col in
        "driver-\(row*4+col)-relaxed"
    }
    try extract("gentle",rows:[0,418,830,1247],cols:[0,423,834,1261]){row,col in
        ["ragdoll","ginger","silver"][col]+"-"+["awake","blink","startled"][row]
    }
    exit(0)
}
let suffixes=["","-worried","-angry","-heckled"]
let lines=[[0,343,681,1024],[0,342,707,1024],[0,352,686,1024],[0,348,684,1024]]
for i in 0...3 {
    try extract("moods\(i)",rows:lines[i],cols:[0,384,768,i==0 ? 1141:1152,1536]){row,col in "driver-\(i*3+row)"+suffixes[col]}
}
try extract("moodsCat",rows:[0,414,826,1247],cols:[0,429,839,1261]){row,col in
    ["ragdoll","ginger","silver"][col]+"-"+["awake","blink","startled"][row]
}
