import AppKit
import AVFoundation
let url=URL(fileURLWithPath:CommandLine.arguments[1])
let gen=AVAssetImageGenerator(asset:AVURLAsset(url:url))
gen.requestedTimeToleranceBefore = .zero
gen.requestedTimeToleranceAfter=CMTime(seconds:0.08,preferredTimescale:600)
let image=NSImage(size:NSSize(width:1050,height:650))
image.lockFocus()
for (i,arg) in CommandLine.arguments.dropFirst(2).enumerated(){
 if let f=try? gen.copyCGImage(at:CMTime(seconds:Double(arg)!,preferredTimescale:600),actualTime:nil){
 NSImage(cgImage:f,size:.zero).draw(in:NSRect(x:i%3*350,y:520-i/3*130,width:349,height:129),from:NSRect(x:26,y:255,width:827,height:300),operation:.copy,fraction:1)
 }
}
image.unlockFocus()
try NSBitmapImageRep(data:image.tiffRepresentation!)!.representation(using:.jpeg,properties:[:])!.write(to:URL(fileURLWithPath:"Build/sequence.jpg"))
