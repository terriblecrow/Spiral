import Foundation
@main struct Test {
 static func main() throws {
    let fm=FileManager.default
    for name in CommandLine.arguments.dropFirst() {
        let folder=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at:folder,withIntermediateDirectories:false)
        defer {try? fm.removeItem(at:folder)}
        func doc(_ u:URL)throws->Document {
            let sel=try Selection(u,progress:{_,_ in},choose:{$0.first!})
            return try Document(sel){_,_ in}
        }
        do {
            let input=URL(fileURLWithPath:name)
            let a=try doc(input)
            func convert(_ x:Document)throws->Document {
                let file=try x.export(to:folder){_,_ in}
                return try doc(file.pathExtension=="cdi" ? file : fm.contentsOfDirectory(at:file,includingPropertiesForKeys:nil).first{$0.pathExtension=="cue"}!)
            }
            let b=try convert(a)
            let c=try convert(b)
            precondition(a.tracks.count==c.tracks.count && a.prepared?.hashes==b.prepared?.hashes && b.prepared?.hashes==c.prepared?.hashes)
            precondition(a.isGD==b.isGD && b.isGD==c.isGD)
            if a.isGD {
                precondition(a.prepared==nil && b.prepared==nil && c.prepared==nil)
                for i in a.tracks.indices {
                    let first=a.tracks[i],last=c.tracks[i]
                    precondition(first.lba==last.lba && first.gap==last.gap && first.count==last.count && first.mode==last.mode)
                    if first.stored==first.gap && first.start==first.stored*first.size && last.start==last.stored*last.size {
                        let source=try digest(first.url),copy=try digest(last.url)
                        precondition(source==copy)
                    }
                }
                print("GD-ROM · archivo sin grabación ·",b.tracks.map(\.lba))
            }
            print("OK",input.lastPathComponent,a.tracks.count,a.prepared?.plan.second ?? 0,b.output)
        } catch {print("RECHAZADO",name,error.localizedDescription)}
    }
 }
}
