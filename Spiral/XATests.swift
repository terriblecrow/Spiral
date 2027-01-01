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
                catch let e as Problem {precondition(e.message.contains("Sector XA incompatible"))}
            }
            var inside=data
            inside[100*size+x+2]=32;inside[100*size+x+6]=32
            do {_=try prepare(inside);fatalError("Internal Form 2 was accepted")}
            catch let e as Problem {precondition(e.message.contains("sector 100."))}
            print("OK · MODE2/\(size) · cierre XA, conservación del último dato y rechazo de sectores incompatibles")
        }
    }
}
