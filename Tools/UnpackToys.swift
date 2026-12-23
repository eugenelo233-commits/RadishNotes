// Slice the two source atlases into independent, lossless PNG resources.
// Usage: swift Tools/UnpackToys.swift zodiac.png cats.png Resources/Companions
import AppKit

let args=CommandLine.arguments
precondition(args.count==4)
let folder=URL(fileURLWithPath:args[3],isDirectory:true)
try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)

func unpack(_ input:String, xs:[[Int]], ys:[Int], names:[String]) throws {
    let data=try Data(contentsOf:URL(fileURLWithPath:input))
    guard let bitmap=NSBitmapImageRep(data:data), let cg=bitmap.cgImage, bitmap.hasAlpha else {fatalError("Missing alpha")}
    precondition(bitmap.pixelsHigh==ys.last && bitmap.pixelsWide==xs[0].last)
    var index=0
    for row in 0..<xs.count {
        let stops=xs[row]
        for col in 0..<(stops.count-1) {
            let cell=CGRect(x:stops[col],y:ys[row],width:stops[col+1]-stops[col],height:ys[row+1]-ys[row])
            var x0=Int(cell.maxX),y0=Int(cell.maxY),x1=Int(cell.minX),y1=Int(cell.minY)
            for y in Int(cell.minY)..<Int(cell.maxY) {
                for x in Int(cell.minX)..<Int(cell.maxX) {
                    if bitmap.colorAt(x:x,y:y)!.alphaComponent > 0.22 {
                        x0=min(x,x0); x1=max(x,x1); y0=min(y,y0); y1=max(y,y1)
                    }
                }
            }
            let rect=CGRect(x:x0,y:y0,width:x1-x0+1,height:y1-y0+1).insetBy(dx:-3,dy:-3).intersection(cell)
            precondition(rect.width>160 && rect.height>150)
            let image=NSBitmapImageRep(cgImage:cg.cropping(to:rect)!)
            let name=names[index]
            print(name,rect)
            try image.representation(using:.png,properties:[:])!.write(to:folder.appendingPathComponent(name+".png"),options:.atomic)
            index+=1
        }
    }
}

try unpack(args[1],xs:[[0,390,782,1156,1536],[0,399,760,1135,1536],[0,399,745,1163,1536]],
           ys:[0,349,678,1024],names:(0..<12).map{"driver-\($0)"})
try unpack(args[2],xs:[[0,420,831,1254],[0,420,831,1254],[0,420,831,1254]],
           ys:[0,425,836,1254],names:["awake","blink","startled"].flatMap{state in ["ragdoll","ginger","silver"].map{"\($0)-\(state)"}})
