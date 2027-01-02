import Foundation
import CryptoKit

struct Problem: LocalizedError {
    let line:LocalLine
    var message:String {line.current}
    init(_ s:String,_ en:String? = nil) {line=LocalLine(s,en)}
    var errorDescription:String? {message}
}
extension LocalLine {
    init(error:Error) {
        self = (error as? Problem)?.line ?? LocalLine(error.localizedDescription)
    }
}
func require(_ ok:Bool,_ s:@autoclosure () -> String,_ en:@autoclosure () -> String? = nil) throws {
    if !ok {throw Problem(s(),en())}
}
struct Reader {
    let d:Data
    var i=0
    mutating func take(_ n:Int) throws -> Int {
        try require(i>=0 && i+n<=d.count,"CDI truncado o índice inválido.")
        defer { i+=n }
        return (0..<n).reduce(0){$0 | (Int(d[i+$1]) << (8*$1))}
    }
    mutating func skip(_ n:Int) throws { i+=n; _=try take(0) }
}
struct Track {
    var url:URL, start:Int, count:Int, size:Int, audio:Bool, gap:Int, lba:Int
    var padding=0,session=1,stored=0,mode1=false,highDensity=false
    var mode:Int {audio ? 0 : mode1 ? 1 : 2}
    var offset:Int { audio || size==2048 ? 0 : mode1 ? 16 : size==2336 ? 8 : 24 }
    var length:Int { audio ? 2352 : 2048 }
    func sector(_ i:Int) throws -> Data {
        try require(i>=0 && i<count,"Sector fuera de la pista.")
        let f=try FileHandle(forReadingFrom:url); defer{try? f.close()}
        try f.seek(toOffset:UInt64(start+size*i+offset))
        let d=try f.read(upToCount:length) ?? Data()
        try require(d.count==length,"Pista incompleta.")
        return d
    }
}
func bytes(_ u:URL) throws -> Int {
    let a=try FileManager.default.attributesOfItem(atPath:u.path)
    try require(a[.type] as? FileAttributeType == .typeRegular,"Elegí un archivo local.")
    return (a[.size] as? NSNumber)?.intValue ?? 0
}
func cdi(_ u:URL) throws -> [Track] {
    let n=try bytes(u)
    try require(n>=12 && n<2_000_000_000,"Tamaño CDI inválido para un CD-R.")
    let f=try FileHandle(forReadingFrom:u);defer{try? f.close()}
    try f.seek(toOffset:UInt64(n-8))
    var end=Reader(d:try f.readToEnd() ?? Data())
    let ver=try end.take(4),off=try end.take(4)
    try require([0x80000004,0x80000005,0x80000006].contains(ver),"Versión CDI desconocida.")
    let head=ver==0x80000006 ? n-off : off
    try require(head>0 && head<n-8 && n-head<8_000_000,"Índice CDI inválido.")
    try f.seek(toOffset:UInt64(head))
    var r=Reader(d:try f.readToEnd() ?? Data()), pos=0, tracks=[Track]()
    let sessions=try r.take(2);try require((1...2).contains(sessions),"Se admiten una o dos sesiones de CD.")
    for s in 0..<sessions {
        let k=try r.take(2)
        try require(k>0 && tracks.count+k<=99,"Distribución de sesiones incompatible.")
        for _ in 0..<k {
            if try r.take(4) != 0 {try r.skip(8)}
            for _ in 0..<2 {
                try require(try r.take(6)==1<<16 && r.take(4)==0xffffffff,"Marcador CDI inválido.")
            }
            try r.skip(4)
            let name=try r.take(1);try r.skip(name+19)
            if try r.take(4)==0x80000000 {try r.skip(8)}
            try r.skip(2)
            let gap=try r.take(4), len=try r.take(4)
            try r.skip(6);let mode=try r.take(4)
            try r.skip(12);let lba=try r.take(4), total=try r.take(4)
            try r.skip(16);let id=try r.take(4)
            try require(id<3 && (mode==2 || (mode==1 && id != 1) || (mode==0 && id==2)) && gap+len==total,"Modo o longitud de pista CDI incompatible.")
            let size=[2048,2336,2352][id]
            tracks.append(Track(url:u,start:pos+gap*size,count:len,size:size,audio:mode==0,gap:gap,lba:lba,session:s+1,stored:gap,mode1:mode==1))
            pos+=total*size
            try require(pos<=head,"Faltan datos de una pista CDI.")
            try r.skip(29)
            if ver != 0x80000004 {
                try r.skip(5)
                if try r.take(4)==0xffffffff {try r.skip(78)}
            }
        }
        try r.skip(ver==0x80000004 ? 12 : 13)
    }
    try require(pos==head,"El tamaño del CDI no coincide con las pistas.")
    // A GD archive has a normal DiscJuggler track index. Its volume label
    // preserves the distinction between densities and CD recording sessions.
    if ver==0x80000006,r.d.count-r.i>=195,
       r.d.suffix(195).dropFirst(4).prefix(9).elementsEqual([8]+Array("SPIRALGD".utf8)) {
        try require(tracks.count>=3 && tracks[2].session==2 && tracks[2].lba==45000,"Índice de alta densidad incompleto.")
        for i in tracks.indices where tracks[i].session==2 {tracks[i].highDensity=true}
    }
    return tracks
}
private struct Entry {
    var file:URL, size:Int, audio:Bool, group:Int, session:Int
    var zero:Int?, one:Int?, gap=0,mode1=false,lba = -1
}
func cue(_ u:URL) throws -> [Track] {
    try require(try bytes(u)<1_000_000,"CUE demasiado grande.")
    let raw=try Data(contentsOf:u)
    guard let body=String(data:raw,encoding:.utf8) ?? String(data:raw,encoding:.isoLatin1) else {throw Problem("Codificación de CUE desconocida.")}
    var density=false
    var file:URL?, group=0, rows=[Entry](),session=0
    let base=u.deletingLastPathComponent().resolvingSymlinksInPath()
    for l in body.replacingOccurrences(of:"\u{feff}",with:"").split(whereSeparator:\.isNewline) {
        let line=String(l).trimmingCharacters(in:.whitespaces)
        let p=line.uppercased().split(whereSeparator:\.isWhitespace).map(String.init)
        guard let cmd=p.first else {continue}
        let j=rows.count-1
        switch cmd {
        case "REM":
            if p.count>=2 && p[1]=="HIGH-DENSITY" {
                try require(!density && rows.count==2 && rows.allSatisfy{$0.session<=1},"Se esperaba la zona de alta densidad antes de la pista 3.")
                density=true;session=2
            }
            if p.count>=2 && p[1]=="SPIRAL_LBA" {
                guard p.count==3,j>=0,let v=Int(p[2]),(0..<600000).contains(v) else {throw Problem("Posición de pista inválida.")}
                rows[j].lba=v
            }
            if p.count==3 && p[1]=="PREGAP" && j>=0 && p[2]=="00:02:00" && rows[j].zero==nil {rows[j].gap=150}
            if p.count>=2 && p[1]=="SESSION" {
                guard p.count==3,let v=Int(p[2]),[1,2].contains(v) else {throw Problem("Sesión inválida.")}
                session=v
            }
        case "FILE":
            try require(p.count>=3 && p.last=="BINARY","Solo se admiten pistas BIN.")
            let name=line.dropFirst(4).dropLast(6).trimmingCharacters(in:.whitespaces).trimmingCharacters(in:CharacterSet(charactersIn:"\""))
            var path=base.appendingPathComponent(name.replacingOccurrences(of:"\\",with:"/")).standardizedFileURL.resolvingSymlinksInPath()
            if !FileManager.default.fileExists(atPath:path.path), !name.contains("..") {
                let adjacent=base.appendingPathComponent(path.lastPathComponent).resolvingSymlinksInPath()
                if FileManager.default.fileExists(atPath:adjacent.path) {path=adjacent}
            }
            try require(path.path.hasPrefix(base.path+"/") && path.pathExtension.lowercased()=="bin","El BIN debe estar dentro de la carpeta del CUE.")
            try require(FileManager.default.fileExists(atPath:path.path),"Falta \(name). Ponelo junto al CUE y volvé a abrirlo.","Missing \(name). Place it next to the CUE and reopen it.")
            group+=1;file=path
        case "TRACK":
            guard let f=file,p.count==3,Int(p[1])==rows.count+1,rows.count<99,let size=["MODE1/2048":2048,"MODE1/2352":2352,"AUDIO":2352,"MODE2/2352":2352,"MODE2/2336":2336,"MODE2/2048":2048][p[2]] else {throw Problem("Se esperan pistas de audio o datos Mode 2 de Dreamcast.")}
            rows.append(Entry(file:f,size:size,audio:p[2]=="AUDIO",group:group,session:session,mode1:p[2].hasPrefix("MODE1")))
        case "INDEX","PREGAP":
            guard j>=0,p.count==(cmd=="INDEX" ? 3 : 2),let t=p.last else {throw Problem("Índice CUE inválido.")}
            let nums=t.split(separator:":").compactMap{Int($0)}
            try require(nums.count==3 && (0...99).contains(nums[0]) && (0..<60).contains(nums[1]) && (0..<75).contains(nums[2]),"Tiempo de pista inválido.")
            let at=(nums[0]*60+nums[1])*75+nums[2]
            if cmd=="PREGAP" {rows[j].gap=at}
            else if p[1]=="00" {rows[j].zero=at}
            else if p[1]=="01" {rows[j].one=at}
            else {throw Problem("Índice adicional no compatible.")}
        case "TITLE","PERFORMER","CATALOG","ISRC","SONGWRITER","CDTEXTFILE":continue
        default:throw Problem("Directiva CUE no compatible: \(cmd)","Unsupported CUE directive: \(cmd)")
        }
    }
    var out=[Track](),cursor=0
    for (i,e) in rows.enumerated() {
        guard let one=e.one else {throw Problem("Falta INDEX 01.")}
        let separate=i==0 || rows[i-1].group != e.group
        let zero=e.zero ?? (separate && one==150 && e.gap==0 ? 0 : one)
        if separate {cursor=0;try require(zero==0,"Inicio de BIN ambiguo.")}
        let n=try bytes(e.file)
        try require(n<2_000_000_000 && zero<=one && (e.zero==nil || e.gap==0),"Sesión o pausa ambigua.")
        let start=cursor+(one-zero)*e.size
        if i+1<rows.count && rows[i+1].group==e.group {
            guard let next=rows[i+1].zero ?? rows[i+1].one else {throw Problem("Falta el índice siguiente.")}
            cursor=start+(next-one)*e.size
        } else {cursor=n}
        try require(cursor<=n && cursor>start && (cursor-start)%e.size==0,"BIN truncado o índices incorrectos.")
        out.append(Track(url:e.file,start:start,count:(cursor-start)/e.size,size:e.size,audio:e.audio,gap:one-zero+e.gap,lba:e.lba,session:max(1,e.session),stored:one-zero,mode1:e.mode1))
    }
    try require(!out.isEmpty && out.first?.session==1 && out.map(\.session)==out.map(\.session).sorted(),"CUE sin pistas o sesiones fuera de orden.")
    if density {
        try require(out.count>=3 && out[2].mode1 && out[2].session==2 && [-1,45000].contains(out[2].lba),"La pista 3 del GD-ROM debe empezar en 45.000 y ser de datos Mode 1.")
        out[2].lba=45000
        for i in 2..<out.count {out[i].highDensity=true}
    }
    return out
}
// Some images include the two closing sectors as empty XA Form 2 frames.
// The final TAO write supplies two run-out sectors itself. Only omit the
// canonical pair beyond a complete ISO volume, never a frame within it.
private func hasXAClosingPair(_ track:Track, pvd:Data, mirroredFirst:Track?=nil) throws -> Bool {
    guard track.count>=302, track.mode==2, [2336,2352].contains(track.size),
          pvd.starts(with:[1,67,68,48,48,49,1]),
          pvd[128..<132].elementsEqual([0,8,8,0]) else {return false}
    let n=track.count-2
    // A 300-block boot session may repeat session 1's volume descriptor.
    // Accept it only when the original volume, its root and BOTH tails agree.
    let volume=(0..<4).reduce(0){$0 | Int(pvd[80+$1])<<(8*$1)}
    for j in 0..<4 {
        let b=UInt8(truncatingIfNeeded:volume>>(8*j))
        guard pvd[80+j]==b,pvd[87-j]==b else {return false}
    }
    if volume != n {
        guard n==300, let first=mirroredFirst, first.mode==2, first.lba==0,
              volume==first.count-2, volume>n,
              try first.sector(16)==pvd, try hasXAClosingPair(first,pvd:pvd) else {return false}
        let root=(0..<4).reduce(0){$0 | Int(pvd[158+$1])<<(8*$1)}
        guard root>=17,root<volume else {return false}
        let dir=try first.sector(root)
        guard dir[0]>=34,dir[2...9].elementsEqual(pvd[158...165]),dir[25]&2 != 0,
              dir[32]==1,dir[33]==0 else {return false}
    }
    let f=try FileHandle(forReadingFrom:track.url)
    defer {try? f.close()}
    try f.seek(toOffset:UInt64(track.start+n*track.size))
    // Both copies of the subheader, the entire payload and its standard EDC.
    let subheader:[UInt8]=[0,0,0x20,0,0,0,0x20,0]
    let emptyFrame=Data(subheader)+Data(count:2324)+Data([0x3f,0x13,0xb0,0xbe])
    for _ in 0..<2 {
        guard let raw=try f.read(upToCount:track.size),raw.count==track.size,
              track.size==2336 || raw[15]==2,
              raw.suffix(2336).elementsEqual(emptyFrame) else {return false}
    }
    return true
}

struct Plan {
    let source:URL, tracks:[Track], title:String, second:Int, original:[Track]
    var audio:Bool {tracks[0].audio}
    let saoData:Bool
    var method:String {audio ? L("Audio + datos") : (saoData ? L("Datos SAO + datos") : L("Datos + datos"))}
    var blocks:Int {second+tracks.last!.count+2}
    init(_ u:URL) throws {
        source=u
        let isCue=u.pathExtension.lowercased()=="cue"
        try require(isCue || u.pathExtension.lowercased()=="cdi","Elegí un CDI o un CUE.")
        var ts=try isCue ? cue(u) : cdi(u)
        try require(!ts.contains(where:\.highDensity),"El CDI de archivo conserva la zona de alta densidad y no se graba en CD-R.")
        guard ts.count>=2,let last=ts.last,!ts.contains(where:{$0.mode1}),ts.dropLast().allSatisfy({$0.session==1}),!last.audio,ts.allSatisfy({$0.count>=300}),ts.dropLast().allSatisfy({$0.audio}) || (ts.count==2 && !ts[0].audio) else {throw Problem("Faltan dos sesiones compatibles con Dreamcast.")}
        try require([0,150].contains(ts[0].gap) && [0,150].contains(last.gap),"Pausa inicial incompatible.")
        let boot=try last.sector(0),pvd=try last.sector(16)
        try require(boot.starts(with:"SEGA SEGAKATANA".utf8) && pvd[1...5].elementsEqual("CD001".utf8),"Falta el arranque de Dreamcast o el volumen ISO 9660.")
        let name=String(decoding:boot[128..<256].prefix(while:{$0 != 0}),as:UTF8.self).trimmingCharacters(in:.whitespacesAndNewlines)
        // Homebrew compilation discs sometimes retain the mastering tool or
        // donor disc title in IP.BIN. Don't show that as the selected game.
        let genericTitle=["BOOTDREAMS","DREAMON 1"].contains(name.uppercased()) && !ts[0].audio
        title=name.isEmpty || genericTitle ? u.deletingPathExtension().lastPathComponent : name
        var prior=0
        for i in 0..<(ts.count-1) {
            if i>0 {prior+=ts[i].gap}
            try require(ts[i].lba == -1 || ts[i].lba==prior,"La dirección de la pista \(i+1) no coincide.","Track \(i+1) address mismatch.")
            ts[i].lba=prior;prior+=ts[i].count
        }
        let predicted=prior+11400
        let root=(0..<4).reduce(0){$0 | Int(pvd[158+$1])<<(8*$1)}
        var expected=last.lba
        if isCue {
            let options=[predicted,predicted+2].filter { addr in
                guard root>=addr,root-addr<last.count,let dir=try? last.sector(root-addr) else{return false}
                return dir[0]>=34 && dir[2...9].elementsEqual(pvd[158...165]) && dir[32]==1 && dir[33]==0
            }
            if options.count==1 {expected=options[0]}
            else if last.lba<0 && last.size==2352 {
                let h=try FileHandle(forReadingFrom:last.url);defer{try? h.close()}
                try h.seek(toOffset:UInt64(last.start))
                let raw=try h.read(upToCount:16) ?? Data()
                if raw.count==16 && raw[15]==2 {
                    let bcd=raw[12...14].map{Int($0>>4)*10+Int($0&15)}
                    expected=(bcd[0]*60+bcd[1])*75+bcd[2]-150
                }
            }
            try require([predicted,predicted+2].contains(expected) && (last.lba<0 || last.lba==expected),"Inicio de sesión ambiguo. Usá el CDI original para grabar.")
        }
        ts[ts.count-1].session=2
        ts[ts.count-1].lba=expected
        original=ts
        let mirroredFirst=ts.count==2 && expected==predicted ? ts[0] : nil
        if try hasXAClosingPair(last,pvd:pvd,mirroredFirst:mirroredFirst) {
            ts[ts.count-1].count-=2
        }
        var needsSAO=false
        if !ts[0].audio && expected==predicted {
            let t=ts[0]
            // TAO adds two run-out blocks. It can only replace empty padding,
            // never user data. SAO preserves the original length and all blocks.
            needsSAO=t.count<302
            for i in (t.count-2)..<t.count {
                if try t.sector(i).contains(where:{$0 != 0}) {needsSAO=true}
            }
            if !needsSAO {ts[0].count-=2}
        } else if ts[0].audio && expected==predicted+2 {
            // Two explicit silent frames for layouts created with TAO.
            ts[ts.count-2].padding=2
        } else {
            try require(expected==predicted+(ts[0].audio ? 0 : 2),"Inicio de sesión incompatible con este modo de escritura.")
        }
        ts[ts.count-1].lba=expected
        saoData=needsSAO
        second=expected;tracks=ts
        try require(blocks<=450000,"La imagen supera el tamaño de un CD-R.")
    }
}
