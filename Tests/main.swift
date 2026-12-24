import AVFoundation
import Foundation
let lines=parse("[offset:100]\n[00:01.00]<00:01.00>Hello <00:02.00>world\n[00:04.00]Next")
precondition(lines.count==2 && lines[0].text=="Hello world" && lines[0].times==[0.9,1.9])
let url=URL(fileURLWithPath:"Build/Pulse.wav")
let (frames,bpm)=analyze(url)
print(frames.count,bpm)
let p=try AVAudioPlayer(contentsOf:url)
p.volume=0
precondition(p.play())
Thread.sleep(forTimeInterval:0.3)
p.pause()
let t=p.currentTime
precondition(t>0 && !p.isPlaying)
p.currentTime=6
precondition(abs(p.currentTime-6)<0.01)
print("pause seek OK",t)
precondition(frames.count==600 && bpm==120)

// Word timing: real cues are untouched, estimated ones stay ordered and inside their line.
let real=Score(parse("[00:01.00]<00:01.00>Hello <00:02.00>world"))
precondition(!real.estimated && real.words.prefix(2).map(\.time)==[1,2])
let song=parse("[00:10.00]Every beautiful window, is a stage tonight\n[00:13.00]Go\n[00:13.40]again and again\n[00:30.00]Later")
let score=Score(song)
precondition(score.estimated)
precondition(zip(score.words,score.words.dropFirst()).allSatisfy{$0.time<$1.time && $0.start+$0.length<=$1.start+1e-9})
precondition(score.words.filter{$0.time<13 && !$0.text.isEmpty}.count==7 && !score.words.contains{$0.text.contains(",")})
precondition(score.words.contains{$0.text.isEmpty && $0.time>13.4 && $0.time<30})
// Seeking is exact: the same time always gives the same position, and position never runs backwards.
let track=stride(from:0.0,to:32,by:0.01).map{score.position($0)}
precondition(zip(track,track.dropFirst()).allSatisfy{$0<=$1+1e-9})
precondition(score.position(11.3)==track[1130] || abs(score.position(11.3)-track[1130])<1e-6)
print("word timing OK",score.words.count)

// Lyric matching: same song under different labels, never a different recording.
precondition(plainTitle("Halo (feat. Someone) - 2011 Remaster")==plainTitle("HALO"))
precondition(plainTitle("Song - Live")  != plainTitle("Song") && plainTitle("Café") == plainTitle("cafe"))
func sheet(_ t:String,_ a:String,_ d:Double,_ s:String?=nil,synced:Bool=true)->Sheet{Sheet(trackName:t,artistName:a,duration:d,instrumental:false,syncedLyrics:synced ? s ?? "[00:01.00]n\(Int(d*10))":nil)}
func got(_ p:Pick?)->String?{p?.lines.first?.text}
let pool=[sheet("Halo","Other",200),sheet("Halo","Ann & Bo",260),sheet("Halo","Ann",201),sheet("Halo","Ann",199.5,synced:false)]
precondition(got(pickSheet(pool,"Halo","Ann, Bo",200))=="n2010")
precondition(pickSheet(pool,"Halo","Ann",230)==nil && pickSheet(pool,"Hello","Ann",200)==nil)
precondition(got(pickSheet(pool,"Halo","Bo",nil))=="n2600")
precondition(plainTitle("Kesariya (From \"Brahmastra\")")==plainTitle("Kesariya") && plainTitle("Style (Taylor's Version)") != plainTitle("Style"))
precondition(shortTitle("FE!N (feat. Playboi Carti)")=="FE!N" && shortTitle("Song - Remastered 2011")=="Song" && shortTitle("(Intro)")=="(Intro)")
// Four uploads: one starts everything six seconds late, one is cut short. Then one has word times.
func verse(_ late:Double,_ n:Int=8)->String{(0..<n).map{String(format:"[00:%05.2f]line number %@",5+Double($0)*4+late,["one","two","three","four","five","six","seven","eight"][$0])}.joined(separator:"\n")}
let crowd=[sheet("A","B",100,verse(6)),sheet("A","B",101,verse(0.1)),sheet("A","B",101,verse(0.2)),sheet("A","B",100,verse(0,3))]
precondition(abs(pickSheet(crowd,"A","B",100)!.lines[0].t-5.1)<0.15 && pickSheet(crowd,"A","B",100)!.lines.count==8)
func file(_ step:Int)->String{"version: '1.0'\nmetadata:\n  title: A\nlines:\n"+(0..<8).map{k in
 let t=5000+k*4000,w=["line","number",["one","two","three","four","five","six","seven","eight"][k]]
 return "- text: \(w.joined(separator:" "))\n  start_ms: \(t)\n  end_ms: \(t+2000)\n  words:\n"+w.indices.map{"  - text: '\(w[$0]) '\n    start_ms: \(t+$0*step)"}.joined(separator:"\n")}.joined(separator:"\n")+"\nplain: |-\n  line"}
var timed=crowd;timed.append(Sheet(trackName:"A",artistName:"B",duration:101,instrumental:false,syncedLyrics:nil,lyricsfile:file(600)))
let words=pickSheet(timed,"A","B",100)!
precondition(words.worded && words.lines[1].times==[9,9.6,10.2] && words.lines[1].text=="line number two" && words.lines[1].end==11)
// Word times nobody could sing are thrown away, and the line times stay.
timed[4].lyricsfile=file(20)
let junk=parse(file(20));precondition(junk.count==8 && junk.allSatisfy{$0.times.isEmpty} && junk[1].t==9)
precondition(!pickSheet(timed,"A","B",100)!.worded)
// Another script for the artist counts only when the length agrees.
let far=[sheet("Lemon","米津玄師",255),sheet("Lemon","米津玄師",258)]
precondition(got(pickSheet(far,"Lemon","Kenshi Yonezu",255))=="n2550" && pickSheet([far[1]],"Lemon","Kenshi Yonezu",255)==nil)
let both=[sheet("夜","A",100,"[00:01.00]yoru no sora ni"),sheet("夜","A",100,"[00:01.10]夜の空に")]
precondition(got(pickSheet(both,"夜","A",100))?.contains("夜")==true)
precondition(plainTitle("Sənə Qədər")==plainTitle("Sene Qeder") && plainTitle("IŞIĞI")==plainTitle("isigi") && names("Şahin Əlizadə")==names("Sahin Elizade") && plainTitle("Straße")=="strasse")
print("lyric matching OK")

// Files: LRC in its many spellings, TTML, translations and credits.
precondition(parse("[00:12:50]a b\r\n[01:02]c\r\n[bad]x").map(\.t)==[12.5,62])
precondition(parse("[00:10.00][00:20.00]again").map(\.t)==[10,20])
let tags=parse("[00:01.00] <00:01.00> one <00:01.50> two <00:02.00>")
precondition(tags[0].words==["one","two"] && tags[0].times==[1,1.5] && tags[0].end==2)
precondition(parse("[00:01.00]<00:01.00>Every<00:01.40>one <00:01.80>sings")[0].words==["Everyone","sings"])
precondition(parse("[00:01.00]<00:01.00>We<00:01.40>all<00:01.80>sing\n[00:03.00]<00:03.00>so<00:03.30>loud<00:03.60>now")[0].words==["We","all","sing"])
precondition(parse("[00:00.00]作词 : 某人\n[00:01.00]Written by: X\n[00:05.00]♪\n[00:09.00]我们\n[00:09.00]the two of us").map(\.text)==["","我们"])
precondition(parse("[00:01.00]She said: hello")[0].words.count==3)
let tt=parse("""
<tt xmlns="http://www.w3.org/ns/ttml" xmlns:ttm="http://www.w3.org/ns/ttml#metadata"><body><div><p begin="00:01.000" end="00:03.000"><span begin="00:01.000" end="00:01.300">Hel</span><span begin="00:01.300" end="00:01.600">lo</span> <span begin="00:02.000" end="00:02.900">you</span><span ttm:role="x-translation">nope</span><span ttm:role="x-bg"><span begin="00:02.500">ooh</span></span></p><p begin="1:02.5" end="1:04">Plain line</p></div></body></tt>
""")
precondition(tt.count==2 && tt[0].words==["Hello","you"] && tt[0].times==[1,2] && tt[0].end==3 && tt[1].t==62.5 && tt[1].times.isEmpty)
print("lyric files OK")

// Languages: words where there are no spaces, particles kept with their word, beats and direction.
func cut(_ s:String)->[String]{pieces(s,tongue(s)).map(\.text)}
let ja=cut("静かな海が見える朝に"),zh=cut("窗外的小白猫从昨天晚上就睡着"),th=pieces("ฉันรักเธอมากกว่าใครในโลกนี้","th").map(\.text)
precondition(ja.joined()=="静かな海が見える朝に" && (3...5).contains(ja.count) && ja.contains("海が"),"\(ja)")
precondition(zh.joined()=="窗外的小白猫从昨天晚上就睡着" && (4...7).contains(zh.count) && zh[0]=="窗外的","\(zh)")
precondition(th.count>3 && th.joined()=="ฉันรักเธอมากกว่าใครในโลกนี้")
precondition(pieces("「君の love」 baby","ja").map(\.tight)==[false,false,false] && cut("one two")==["one","two"])
precondition(tongue("朝の道をゆっくり走る")=="ja" && tongue("사랑해 너를 기다려")=="ko" && tongue("我们今天晚上一起慢慢走")=="zh-Hans" && tongue("حبيبي انا مشتاق ليك")=="ar" && tongue("")=="")
precondition(rightToLeft("حبيبي") && rightToLeft("אהבה") && !rightToLeft("love") && !rightToLeft("123"))
precondition(beats("beautiful","en")==3 && beats("time","en")==1 && beats("noche","es")==2 && beats("사랑해","ko")==3 && beats("любовь","ru")==2)
let kanji=parse("[00:01.00]<00:01.00>静<00:01.20>か<00:01.40>な<00:01.60>朝<00:01.80>の<00:02.00>海<00:02.20>が")
precondition(kanji[0].times.count==kanji[0].words.count && kanji[0].times.last==2.0)
let mixed=Score(parse("[00:01.00]眠るように揺れてゆくように静かな海が見える朝に\n[00:07.00]さよならだけだった\n[00:09.00]المدينة نائمة والقلب صاحي"))
precondition(mixed.phrases.count>=4 && mixed.mirrored.last(where:{$0})==true && mixed.mirrored[0]==false && mixed.words.contains{$0.tight})
precondition(tongue("Gecə küçələrdə yavaş gəzirik, şəhər yatır")=="az" && tongue("Gece sokaklarda yavaşça yürürüz, şehir uyuyor")=="tr" && beats("gecə","az")==2 && connecting("az").contains("və"))
print("languages OK",ja,zh)

// The feel of a song: a ballad is calm, a rap is not, and a line that returns is a chorus.
func song(_ gap:Double,_ rows:[String])->Score{Score(parse(rows.enumerated().map{String(format:"[%02d:%05.2f]%@",Int(Double($0)*gap)/60,(Double($0)*gap).truncatingRemainder(dividingBy:60),$1)}.joined(separator:"\n")))}
let poem=["Hold me close tonight","Never let me go","Morning comes too soon","Stay with me forever","Hold me close tonight","Never let me go","Silver light is fading","Somewhere far below"]
let slow=song(5,poem),quick=song(1.1,poem)
precondition(slow.feel.drive<0.15 && quick.feel.drive>0.7 && slow.words[1].length>quick.words[1].length)
precondition(slow.feel.hook.prefix(2)==[true,true] && !slow.feel.hook[2] && slow.feel.heat(4)>slow.feel.heat(6))
precondition(Score(parse("[00:01.00]a b c"),follow:false).feel.heat(0)==0.5)
print("song feel OK",slow.feel.drive,quick.feel.drive)

// Colour: conversions round-trip, stay on screen, and every theme and cover keeps its promises.
for v in [RGB(1,0,0),RGB(0,0,1),RGB(0.2,0.7,0.4),RGB(1,1,1),RGB(0.5,0.5,0.5)]{
 let back=LCH(v).rgb
 precondition((0..<3).allSatisfy{abs(back[$0]-v[$0])<0.004})
}
for h in stride(from:0.0,to:360,by:15){
 let c=LCH(0.7,0.4,h).fitted
 precondition(c.h==h && c.l==0.7 && c.c>0.08 && LCH(c.rgb).c>c.c-0.004)
}
precondition(abs(contrast(RGB(1,1,1),RGB(0,0,0))-21)<0.01)
func keeps(_ i:Inks)->Bool{
 contrast(i.main,.zero)>=4.95 && contrast(i.second,.zero)>=4.5 && contrast(i.onCard,i.card)>=3.2 && apart(i.main,i.second)>=1.3
}
precondition(themes.allSatisfy{keeps($0.tone.inks) && $0.tone.glow.count==4} && Set(themes.map(\.name)).count==themes.count)
// Two flat colours in every combination, at several sizes, in every mood.
var tried=0
let swatches=stride(from:0.0,to:360,by:30).flatMap{h in [0.25,0.5,0.8].map{LCH($0,0.13,h).rgb}}+[RGB(0,0,0),RGB(1,1,1),RGB(0.5,0.5,0.5),RGB(0.85,0.8,0.72)]
for (n,a) in swatches.enumerated(){
 for b in [swatches[(n+7)%swatches.count],swatches[(n+17)%swatches.count],RGB(0,0,0),RGB(1,1,1)]{
  for edge in [2,8]{
   let art=(0..<576).map{i in abs(i%24-12)<edge && abs(i/24-12)<edge ? a:b}
   let c=study(art,24)
   precondition(c.tone()==study(art,24).tone())
   for m in moods.indices{precondition(keeps(c.tone(m).inks),"\(a) \(b) \(edge) \(m)");tried+=1}
  }
 }
}
let red=study((0..<576).map{_ in RGB(0.8,0.1,0.1)},24).tone().inks
precondition(abs(turnBetween(LCH(red.main).h,LCH(RGB(0.8,0.1,0.1)).h))<3)
let midway=blend(RGB(0.95,0.3,0.1),RGB(0.1,0.5,0.95),0.5)
precondition(LCH(midway).c>0.1 && blend(red.main,red.card,1)==red.card)
print("colours OK",tried)

// The clock. A real recording of Spotify going from one song to the next: it stands still for a
// second at the end. The words must keep moving forward and never step.
let tape:[(Double,Double,Bool)]=[(0.000,190.320,true),(0.375,190.695,true),(0.750,191.071,true),(1.099,191.420,true),(1.450,191.770,true),(1.808,192.128,true),(2.166,192.487,true),(2.516,192.837,true),(2.866,193.187,true),(3.216,193.536,true),(3.575,193.895,true),(3.933,194.253,true),(4.283,194.603,true),(4.641,194.962,true),(5.008,195.328,true),(5.375,195.695,true),(5.766,196.059,true),(6.125,196.443,true),(6.491,196.810,true),(6.841,197.160,true),(7.200,197.518,true),(7.550,197.710,true),(7.899,197.710,true),(8.250,197.710,true),(8.624,0.181,false),(8.983,0.564,false),(9.341,0.922,false),(9.691,1.272,false),(10.041,1.622,false),(10.391,1.972,false),(10.742,2.322,false),(11.091,2.672,false)]
func reply(_ n:String,_ t:Double,_ len:Double=198.692,playing:Bool=true)->Track{Track(name:n,artist:"A",album:"B",source:"Spotify",time:t,playing:playing,length:len)}
// Plays answers into a clock and samples it at 120 Hz, as the screen would.
func run(_ all:[(Double,Track?)])->[(Double,String?,Double)]{
 var head=Playhead(),k=0,out=[(Double,String?,Double)]()
 for w in stride(from:all[0].0,to:all.last!.0+0.3,by:1/120.0){
  while k<all.count,all[k].0<=w{head.hear(all[k].1,all[k].0);k+=1}
  out.append((w,head.song?.name,head.time(w)))
 }
 return out
}
func steady(_ r:[(Double,String?,Double)],_ most:Double=0.03)->Bool{
 zip(r,r.dropFirst()).allSatisfy{$0.1 != $1.1 || $1.2>=$0.2-1e-9 && $1.2-$0.2<most}
}
let ended=run(tape.map{($0.0,reply($0.2 ? "One":"Two",$0.1,$0.2 ? 198.692:267.7))})
precondition(steady(ended) && ended.last!.1=="Two" && abs(ended.last!.2-(tape.last!.1+0.3))<0.05)
// Two silent answers between songs, and a new name with the old position.
var gap:[(Double,Track?)]=(0..<20).map{(Double($0)*0.3,reply("One",192.5+Double($0)*0.3))}
gap += [(6.0,nil),(6.3,nil),(6.6,reply("Two",198.9,240)),(6.9,reply("Two",199.2,240)),(7.2,reply("Two",0.7,240)),(7.5,reply("Two",1.0,240))]
let swapped=run(gap)
precondition(steady(swapped) && !swapped.contains{$0.1==nil} && !swapped.contains{$0.1=="Two" && $0.2>2} && abs(swapped.last!.2-1.3)<0.05)
// Real changes still land: a seek, a pause, a stop, loading in mid-song and the same song again.
var head=Playhead()
head.hear(reply("One",50),0);head.hear(reply("One",120),0.3)
precondition(abs(head.time(0.4)-120.1)<1e-6)
head.hear(reply("One",120.25,playing:false),0.6)
precondition(head.song!.playing==false && head.time(9)==head.time(0.6))
head.hear(nil,1);precondition(head.song==nil)
head.hear(reply("One",60),2);head.hear(reply("One",60),2.3);head.hear(reply("One",60),4)
precondition(abs(head.time(4)-60.3)<0.01)
head.hear(reply("One",60.2),4.3);precondition(abs(head.time(5.3)-61.2)<0.01)
head.hear(reply("One",197),6);head.hear(reply("One",0.2),8);head.hear(reply("One",0.5),8.3)
precondition(abs(head.time(8.3)-0.5)<1e-6)
head.hear(reply("Two",0.1,240),9);head.hear(nil,9.3);precondition(head.song?.name=="Two")
head.hear(nil,11);precondition(head.song==nil)
// Answers that arrive up to 90 ms late, as they do on a busy Mac, must not make the words sway.
var noise:[(Double,Track?)]=[],seed=7
for k in 0..<60{seed=(seed*1103+377)%9973;let w=Double(k)*0.3;noise.append((w,reply("One",20+w-(seed%5==0 ? 0.09:Double(seed%10)/1000))))}
let sway=run(noise).dropFirst(360).map{$0.2-$0.0-20}
precondition(sway.max()!-sway.min()!<0.015,"\(sway.max()!-sway.min()!)")
print("song clock OK",ended.count,"sway",sway.max()!-sway.min()!)
