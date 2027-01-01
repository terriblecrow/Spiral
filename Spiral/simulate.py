from pathlib import Path
import subprocess
s=Path('Engine.swift').read_text()
s=s[:s.index('    @discardableResult func run')] + '''
    var commands=[[String]]()
    var wrong=false,corrupt=false,absent=false,failEject=false,noSAO=false
    @discardableResult func run(_ args:[String],_ read:Bool=false,_ stage:String="") throws ->String {
        commands.append(args)
        if args==["-atip"] {return "Fake ATIP start of lead out BURNFREE\\nSupported modes: TAO PACKET "+(noSAO ? "SAO/R96R":"SAO SAO/R96R")}
        if args==["-msinfo"] {return "0,"+String(prepared.plan.second+(wrong ? 1 : 0))+"\\n"}
        if args==["-toc"] {return prepared.plan.tracks.enumerated().map{"track:  "+String($0.offset+1)+" lba:    "+String($0.element.lba)}.joined(separator:"\\n")}
        if read {
            let i = prepared.plan.tracks.firstIndex{args[0].hasPrefix("sectors="+String($0.lba)+"-")}!
            let out=URL(fileURLWithPath:String(args[1].dropFirst(2)))
            if args.contains("-clone") {
                let data=try Data(contentsOf:prepared.files[i])
                var raw=Data()
                for at in stride(from:0,to:data.count,by:2352) {
                    raw.append(data[at..<(at+2352)])
                    raw.append(Data(count:96))
                }
                try raw.write(to:out)
            } else if i==0 && prepared.plan.saoData {
                // The read command returns the 2048 user bytes from each 2352 byte frame.
                let input=try FileHandle(forReadingFrom:prepared.files[i]);defer{try? input.close()}
                try Data().write(to:out)
                let output=try FileHandle(forWritingTo:out);defer{try? output.close()}
                while let part=try input.read(upToCount:2352*512),!part.isEmpty {
                    precondition(part.count%2352==0)
                    var logical=Data()
                    for pos in stride(from:0,to:part.count,by:2352) {logical.append(part[pos+24..<pos+2072])}
                    try output.write(contentsOf:logical)
                }
            } else {try FileManager.default.copyItem(at:prepared.files[i],to:out)}
            if corrupt {try Data([3]).write(to:out)}
        }
        return ""
    }
''' + s[s.index('    func validate()'):]
s=s[:s.index('    func releaseOptical')] + '''
    var releases=0,failMount=false,ejectCount=0
    func releaseOptical(_ media:Drive,ejecting:Bool=false) throws {
        if ejecting {precondition(closed && (!verify || verified));if failEject {throw Problem("ocupado")};ejectCount+=1;return}
        releases+=1
        if failMount && releases==1 {throw Problem("ocupado")}
    }
    func waitDisc(_ final:Bool) throws -> Drive {
        if !final && !d.resume && !closed {precondition(commands.last!.contains("-multi"))}\n        var m=d
        m.isCD=true;m.blank=false;m.appendable=true;m.sessions=1;m.mode2=true
        if prepared.plan.audio {m.mode2=false;m.audioStarts=prepared.plan.tracks.dropLast().map{$0.lba}}\n        m.recorded=prepared.plan.tracks.count-1
        m.used=prepared.plan.tracks[0].count
        if prepared.plan.saoData {
            let frames=try bytes(prepared.files[0])/2352
            m.next=frames+11400+(wrong ? 2:0)
            m.used=frames
            m.free=359847-m.next
        } else {m.next=prepared.plan.second+(wrong ? 1 : 0)}
        return m
    }
''' + s[s.index('    func checkSecond'):]
s=s.replace('targets()[d.id]==d.target','true').replace('Drive.scan().first(where:{$0.id==d.id})','Optional(d)')
s=s[:s.index("    func ejectCandidate")] + "    func ejectCandidate() throws ->Drive? {absent ? nil : d}" + chr(10) + s[s.index("    func burn()"):]
assert 'Process()'  not in s
Path('Fake.swift').write_text(s)
subprocess.run(['swiftc','-O','-module-cache-path',str(Path('cache').resolve()),'-import-objc-header','Archive.h','-larchive','bin/libedc_ecc.a','Language.swift','Archive.swift','Convert.swift','Image.swift','Fake.swift','Simulation.swift','-o','sim'],check=True)
