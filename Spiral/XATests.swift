import Foundation

// Exercise the image reader and temporary preparation only, with no hardware.
@main struct XATests {
    static func main() throws {
        let fm=FileManager.default
        let dir=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at:dir,withIntermediateDirectories:false)
        defer {try? fm.removeItem(at:dir)}
        let cueURL=dir.appendingPathComponent("test.cue")
        try Data(count:300*2352).write(to:dir.appendingPathComponent("a.bin"))
        for size in [2336,2352] {
            let cue="""
            FILE "a.bin" BINARY
              TRACK 01 AUDIO
                INDEX 01 00:00:00
            FILE "b.bin" BINARY
              TRACK 02 MODE2/\(size)
                INDEX 01 00:00:00
                REM SPIRAL_LBA 11700
            """
            try Data(cue.utf8).write(to:cueURL)
            let x=size-2336
            var data=Data(count:302*size)
            if x==16 {
                for i in 0..<302 {
                    let base=i*size
                    data.replaceSubrange(base+1..<base+11,with:Data(repeating:255,count:10))
                    data[base+15]=2
                }
            }
            data.replaceSubrange(x+8..<x+23,with:"SEGA SEGAKATANA".utf8)
            let p=16*size+x+8
            data.replaceSubrange(p..<p+7,with:[1,67,68,48,48,49,1])
            data.replaceSubrange(p+80..<p+88,with:[44,1,0,0,0,0,1,44])
            data.replaceSubrange(p+128..<p+132,with:[0,8,8,0])
            data[299*size+x+8]=99
            func prepare(_ raw:Data)throws->Prepared {
                try raw.write(to:dir.appendingPathComponent("b.bin"))
                return try Prepared(Plan(cueURL)){_,_ in}
            }
            let normal=try prepare(data)
            precondition(normal.plan.tracks[1].count==302)
            for i in 300...301 {
                data[i*size+x+2]=32;data[i*size+x+6]=32
                data.replaceSubrange((i+1)*size-4..<(i+1)*size,with:[63,19,176,190])
            }
            let result=try prepare(data)
            precondition(result.plan.original[1].count==302 && result.plan.tracks[1].count==300)
            precondition(result.plan.blocks==12002 && result.plan.second==11700)
            let bytes=try Data(contentsOf:result.files[1])
            precondition(bytes.count==300*2048 && bytes[299*2048]==99)
            for pos in [p+80,p+87,p+128,300*size+x+2,300*size+x+7,301*size-5,302*size-1,200*size+x+6] {
                var broken=data;broken[pos]^=1
                do {_=try prepare(broken);fatalError("Unexpected acceptance at \(pos)")}
                catch let e as Problem {precondition(e.line.es.contains("Sector XA incompatible"))}
            }
            var inside=data
            inside[100*size+x+2]=32;inside[100*size+x+6]=32
            do {_=try prepare(inside);fatalError("Internal Form 2 was accepted")}
            catch let e as Problem {precondition(e.line.es.contains("sector 100."))}
            // Mirrored ISO in a short boot session. Preserve all 304+302
            // frames for conversion while removing only the two proven tails.
            var mirror=data
            mirror.replaceSubrange(p+80..<p+88,with:[46,1,0,0,0,0,1,46])
            mirror.replaceSubrange(p+158..<p+166,with:[20,0,0,0,0,0,0,20])
            var first=mirror
            first.insert(contentsOf:Data(count:2*size),at:300*size)
            if x==16 {for i in 300...301 {first[i*size+15]=2}}
            let root=20*size+x+8
            first[root]=34;first[root+25]=2;first[root+32]=1
            first.replaceSubrange(root+2..<root+10,with:mirror[p+158..<p+166])
            let two=cue.replacingOccurrences(of:"01 AUDIO",with:"01 MODE2/\(size)").replacingOccurrences(of:"11700",with:"11704")
            try Data(two.utf8).write(to:cueURL)
            let a=dir.appendingPathComponent("a.bin")
            try first.write(to:a)
            let valid=try prepare(mirror)
            precondition(valid.plan.original.map{$0.count}==[304,302])
            precondition(valid.plan.tracks.map{$0.count}==[302,300] && valid.plan.second==11704)
            for pos in [p+40,p+87,root+2,root+25,root+32,304*size-1,302*size+x+8] {
                var damaged=first;damaged[pos]^=(pos==root+25 ? 2 : 1)
                try damaged.write(to:a)
                do {_=try prepare(mirror);fatalError("Invalid first volume at \(pos)")}
                catch let e as Problem {precondition(e.line.es.contains("Sector XA incompatible"))}
            }
            try first.write(to:a)
            for pos in [p+80,p+87,p+129,300*size+x+2,301*size+x+8,302*size-1] {
                var damaged=mirror;damaged[pos]^=1
                do {_=try prepare(damaged);fatalError("Invalid mirrored tail at \(pos)")}
                catch let e as Problem {precondition(e.line.es.contains("Sector XA incompatible"))}
            }
            try Data(count:300*2352).write(to:a)
            print("OK · MODE2/\(size) · cierre XA, conservación del último dato y rechazo de sectores incompatibles")
        }
    }
}
