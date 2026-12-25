import Foundation
// writes what Lyra would show for each video: ly_<id>.json with every word and its time; and the raw facts
setvbuf(stdout,nil,_IOLBF,0)
for id in CommandLine.arguments.dropFirst() {
  guard let (d,_)=try? await URLSession.shared.data(from:URL(string:"https://www.youtube.com/watch?v="+id)!), let v=Video(page:String(decoding:d,as:UTF8.self)) else { print(id,"PAGE FAILED"); continue }
  var r=[String:Double]()
  let tr=YouTube.track(Sound(app:"",title:v.title,artist:v.channel,album:"",length:v.length,elapsed:0,stamp:0,rate:1),Clip("https://www.youtube.com/watch?v="+id)!,v,now:1,resume:&r)
  guard case .lyrics(let l,let note)=await tr.lyrics() else { print(id,v.title,"no lyrics"); continue }
  let s=Score(l)
  let w=s.words.filter{!$0.text.isEmpty}.map{[$0.time,$0.text] as [Any]}
  try! JSONSerialization.data(withJSONObject:["title":tr.artist+" - "+tr.name,"note":note,"length":v.length,"words":w]).write(to:URL(fileURLWithPath:"ly_\(id).json"))
  print(id,"|",tr.artist,"-",tr.name,"|",v.length,"|",note,"| first",l.first{!$0.words.isEmpty}!.t,"| marks",await SponsorBlock.gaps("y:"+id,v.length).map{"\($0.from)-\($0.to)"})
}
