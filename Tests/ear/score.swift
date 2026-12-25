import Foundation
// scores the matching: right song (as is, and moved on purpose) and wrong songs, every 2 seconds of listening
// swiftc -O ../../Source/Align.swift score.swift (as main.swift), then run it in the folder with ly_<id>.json (export.swift) and h_<id>.txt (hear.swift)
let dir=FileManager.default.currentDirectoryPath+"/"
struct Song { var id:String,title:String,heard:[Sung],ly:[Sung] }
var songs=[Song]()
for f in try! FileManager.default.contentsOfDirectory(atPath:dir).sorted() where f.hasPrefix("ly_") {
  let id=String(f.dropFirst(3).dropLast(5))
  guard let h=try? String(contentsOfFile:dir+"h_\(id).txt",encoding:.utf8) else { continue }
  let j=try! JSONSerialization.jsonObject(with:Data(contentsOf:URL(fileURLWithPath:dir+f))) as! [String:Any]
  let heard=h.split(separator:"\n").compactMap{ l->[Sung]? in let p=l.split(separator:" "); guard p.count>3,p[0]=="W" else {return nil}; return p[3...].compactMap{Sung(Double(p[1])!,to:Double(p[2])!,String($0))} }.flatMap{$0}
  let ly=(j["words"] as! [[Any]]).compactMap{Sung(($0[0] as! NSNumber).doubleValue,$0[1] as! String)}
  songs.append(Song(id:id,title:j["title"] as! String,heard:heard,ly:ly))
}
func listen(_ h:[Sung],_ l:[Sung]) -> (Double,Fit)? {
  guard let a=h.first?.t,let z=h.last?.t else {return nil}
  var t=a+4; while t<z+2 { if let f=fit(h.filter{$0.t<t},l),sure(f) { return (t-a,f) }; t+=2 }
  return nil
}
var errs=[Double](),times=[Double](),none=0
for s in songs {
  let whole=fit(s.heard,s.ly); var row=s.title.padding(toLength:40,withPad:" ",startingAt:0)+String(format:" words %3d whole %@",s.heard.count,whole.map{String(format:"%+.2f (%d words, lead %.1f, share %.2f)",$0.move,$0.words,$0.lead,$0.share)} ?? "-")
  for shift in [0.0,6,-6,20] {
    let l=s.ly.map{ (x:Sung)->Sung in var y=x; y.t-=shift; return y }
    if let (t,f)=listen(s.heard,l) { row+=String(format:" | %+.2f at %.0fs",f.move-shift,t); if let w=whole { errs.append(abs(f.move-shift-w.move)); times.append(t) } } else { row+=" | -"; none+=1 }
  }
  print(row)
}
errs.sort();times.sort(); if !errs.isEmpty { print("p90",errs[errs.count*9/10],"over .25:",errs.filter{$0>0.25}.count) }; if !errs.isEmpty { print("tries",errs.count+none,"no answer",none,"difference from whole: median",errs[errs.count/2],"worst",errs.last!,"over .35:",errs.filter{$0>0.35}.count,"time median",times[times.count/2],"max",times.last!) }
var wrong=0,tried=0; for a in songs { for b in songs where a.id != b.id { tried+=1; if let (t,f)=listen(a.heard,b.ly) { wrong+=1; print("FALSE",a.title,"with",b.title,f,t) } } }
print("wrong songs tried",tried,"moved",wrong)

do {
  var at=[8.0:[Double](),15:[],25:[],40:[]], before=[Double]()
  for s in songs { guard let w=fit(s.heard,s.ly) else { continue }
    before.append(abs(w.move))
    let a=s.heard[0].t; var told:(Double,Double,Bool)?=nil, over=false
    for sec in 2...40 { let t=a+Double(sec)
      let h=s.heard.filter{$0.t<t-2}
      if !over, let f=fit(h,s.ly),sure(f,now:told?.0 ?? 0) {
        if let l=told { let end=t-l.1>25 || f.words>45; if end || l.2 && solid(f) { told=(abs(f.move-l.0)>0.08 ? f.move:l.0,l.1,false); over=end } }
        else { told=(f.move,t,!solid(f)) } }
      if at[Double(sec)] != nil { at[Double(sec)]!.append(abs((told?.0 ?? 0)-w.move)) } } }
  func say(_ n:String,_ v:[Double]) { let v=v.sorted(); print(String(format:"%@ songs %d typical %.2f, nine of ten within %.2f, worst %.2f",n,v.count,v[v.count/2],v[v.count*9/10],v.last!)) }
  say("without",before); for k in at.keys.sorted() { say("after \(Int(k)) s",at[k]!) }
}
