import Foundation
import CryptoKit

private extension Data {
    mutating func word(_ x:Int,_ pos:Int,_ width:Int=4) {
        for j in 0..<width {self[pos+j]=UInt8(truncatingIfNeeded:x>>(j*8))}
    }
}
func msf(_ n:Int)->String {String(format:"%02d:%02d:%02d",n/4500,n/75%60,n%75)}
func writeIndex(_ ts:[Track])->Data {
    // DiscJuggler 3.5: session records, track descriptors, final disc record.
    let sessions=ts.last!.session
    let gd=ts.contains(where:\.highDensity)
    let capacity=max(360000,ts.last!.lba+ts.last!.count+150)
    var data=Data([UInt8(sessions),0])
    func common()->Data {
        let mark:[UInt8]=[0,0,1,0,0,0,255,255,255,255]
        let name=Array("Spiral.cdi".utf8)
        var base=Data([0,0,0,0]+mark+mark+[0xad,0x12,10,UInt8(ts.count),UInt8(name.count)]+name)
        var fields=Data(count:31)
        fields[11]=2;fields.word(0x80000000,19);fields.word(capacity,23);fields.word(0x980000,27)
        base.append(fields)
        return base
    }
    for s in 1...sessions {
        let session=ts.filter{$0.session==s}
        data.append(contentsOf:[UInt8(session.count),0])
        for (i,t) in session.enumerated() {
            data.append(common())
            var info=Data(count:176)
            info.word(2,0,2);info.word(t.gap,2);info.word(t.count,6)
            info.word(t.mode,16);info.word(s-1,24);info.word(i,28)
            info.word(t.lba,32);info.word(t.count+t.gap,36)
            info.word(t.size==2352 ? 2 : t.size==2336 ? 1 : 0,56)
            info.word(t.audio ? 0 : 4,60);info.word(t.count+t.gap,65)
            info.word(0xffffffff,90);info.word(0xffffffff,94)
            info.word(1,98);info.word(128,102);info.word(2,106)
            info.word(16,110);info.word(44100,114);info.word(0xffffffff,160)
            data.append(info)
        }
        var tail=Data(count:13)
        tail[0]=UInt8(session.map(\.mode).max()!);tail.word(session.last!.lba,8)
        data.append(tail)
    }
    data.append(contentsOf:[0,0]);data.append(common())
    var disc=Data(count:187)
    disc.word(ts.last!.lba+ts.last!.count+150,0)
    disc[4]=8;disc.replaceSubrange(5..<13,with:(gd ? "SPIRALGD":"SPIRAL  ").utf8)
    disc[14]=1;disc[18]=1;disc[46]=128
    data.append(disc)
    var footer=Data(count:8);footer.word(0x80000006,0);footer.word(data.count+8,4)
    data.append(footer)
    return data
}
final class Document {
    let source:Selection
    let tracks:[Track]
    let prepared:Prepared?
    private let recommendation:LocalLine
    var advice:String {recommendation.current}
    var output:String {source.url.pathExtension.lowercased()=="cue" ? "CDI" : "CUE + BIN"}
    var isGD:Bool {tracks.contains(where:\.highDensity)}
    var outputSize:Int {tracks.reduce(0){$0+($1.count+$1.gap)*$1.size}+writeIndex(tracks).count}
    init(_ input:Selection,_ progress:Feedback) throws {
        source=input
        let url=input.url
        let isCue=url.pathExtension.lowercased()=="cue"
        var ts=try isCue ? cue(url) : cdi(url)
        let gd=ts.contains(where:\.highDensity)
        let limit=gd ? 550000:455000
        try require(!ts.isEmpty && ts.count<=99 && ts.allSatisfy{$0.count>0 && $0.gap<=45000} && ts.reduce(0){$0+$1.count+$1.gap}<=limit,"Las pistas exceden el tamaño admitido o tienen una longitud inválida.")
        var issue:LocalLine?
        var warning="CD sin autoarranque de Dreamcast. Podés convertirlo para conservar las pistas."
        var ready:Prepared?
        if gd {
            warning="GD-ROM · Se conservan las dos zonas y todas las pistas. El CDI de archivo no es grabable en CD-R."
        } else if ts.count>=2 && !ts.contains(where:{$0.mode1}) && !ts.last!.audio {
            do {
                let plan=try Plan(url)
                ts=plan.original
                ready=try Prepared(plan,progress)
                if plan.saoData {
                    warning="Sesión 1 completa en SAO. Spiral comprobará el inicio de la sesión 2 antes de continuar."
                } else {
                    warning=isCue ? "Grabá directamente. Para guardar todas las pistas en un archivo, elegí CDI." : "Grabá el CDI directamente. Exportá CUE + BIN para trabajar con las pistas."
                }
            } catch {
                issue=LocalLine(error:error)
                if isCue && ts.last!.session==1 && (try? ts.last!.sector(0).starts(with:"SEGA SEGAKATANA".utf8))==true {throw error}
            }
        }
        var end=0
        for i in ts.indices {
            let newSession=i==0 || ts[i].session != ts[i-1].session
            if !gd && newSession && ts[i].gap==0 {ts[i].gap=150}
            if ts[i].lba<0 {
                ts[i].lba=end+(i==0 ? 0 : newSession ? 11400 : ts[i].gap)
            }
            try require(ts[i].lba>=end && ts[i].lba+ts[i].count<=limit,"Posiciones de pistas incompatibles.")
            end=ts[i].lba+ts[i].count
        }
        tracks=ts;prepared=ready;recommendation=issue ?? LocalLine(warning)
    }
    func export(to parent:URL,filename:String?=nil,_ progress:Feedback) throws ->URL {
        let fm=FileManager.default
        let stem=String(source.url.deletingPathExtension().lastPathComponent.prefix(100))
        let toCDI=output=="CDI"
        let name=filename ?? (stem+(toCDI ? ".cdi" : " - CUE"))
        try require(!name.isEmpty && !name.contains("/") && (!toCDI || name.lowercased().hasSuffix(".cdi")),"Elegí un nombre de archivo CDI válido.")
        let dest=parent.appendingPathComponent(name)
        try require(!fm.fileExists(atPath:dest.path),"Ya existe \(dest.lastPathComponent). Elegí otra carpeta.","\(dest.lastPathComponent) already exists. Choose another folder.")
        if toCDI,let space=try parent.resourceValues(forKeys:[.volumeAvailableCapacityKey]).volumeAvailableCapacity {
            try require(space>outputSize,"Falta espacio para guardar el CDI. Necesitás \(ByteCountFormatter.string(fromByteCount:Int64(outputSize),countStyle:.file)).","Not enough space to save the CDI. You need \(ByteCountFormatter.string(fromByteCount:Int64(outputSize),countStyle:.file)).")
        }
        let tmp=parent.appendingPathComponent(".spiral-"+UUID().uuidString)
        try fm.createDirectory(at:tmp,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer {try? fm.removeItem(at:tmp)}
        let image=tmp.appendingPathComponent(toCDI ? "Spiral.cdi" : stem+".cue")
        try Data().write(to:image)
        let index=try FileHandle(forWritingTo:image)
        var sheet="",lastSession=0,done=0,hashes=[Data]()
        let total=tracks.reduce(0){$0+($1.count+$1.gap)*$1.size}
        for (i,t) in tracks.enumerated() {
            let number=String(format:"%02d",i+1)
            let name="Track "+number+".bin"
            let bin=tmp.appendingPathComponent(name)
            let file:FileHandle
            if toCDI {file=index}
            else {
                try Data().write(to:bin);file=try FileHandle(forWritingTo:bin)
                if t.session != lastSession {
                    if isGD {sheet+=t.highDensity ? "REM HIGH-DENSITY AREA\n":"REM SINGLE-DENSITY AREA\n"}
                    else {sheet+="REM SESSION 0\(t.session)\n"}
                    lastSession=t.session
                }
                let type=t.audio ? "AUDIO" : "MODE\(t.mode)/\(t.size)"
                sheet+="FILE \"\(name)\" BINARY\n  TRACK \(number) \(type)\n    REM SPIRAL_LBA \(t.lba)\n"
                if t.stored>0 {sheet+="    INDEX 00 00:00:00\n"}
                else if t.gap>0 {sheet+="    PREGAP \(msf(t.gap))\n"}
                sheet+="    INDEX 01 \(msf(t.stored))\n"
            }
            let f=try FileHandle(forReadingFrom:t.url)
            defer {try? f.close();if !toCDI {try? file.close()}}
            try f.seek(toOffset:UInt64(t.start-t.stored*t.size))
            var h=SHA256()
            var missing=(t.gap-t.stored)*t.size
            while missing>0 {
                let z=Data(count:min(missing,524288));missing-=z.count
                if toCDI {try file.write(contentsOf:z)}
                h.update(data:z);done+=z.count
            }
            var n=(t.count+t.stored)*t.size
            while n>0 {
                guard let data=try f.read(upToCount:min(1048576,n)),!data.isEmpty else {throw Problem("Lectura incompleta de \(name).","Incomplete read of \(name).")}
                try file.write(contentsOf:data);h.update(data:data);n-=data.count;done+=data.count
                progress(L("Convirtiendo pista \(number)","Converting track \(number)"),Double(done)/Double(total))
            }
            hashes.append(Data(h.finalize()))
        }
        if toCDI {try index.write(contentsOf:writeIndex(tracks))}
        else {try index.write(contentsOf:Data(sheet.utf8))}
        try index.close()
        let check=try toCDI ? cdi(image) : cue(image)
        try require(check.count==tracks.count,"Faltan pistas en la conversión.")
        for (i,t) in check.enumerated() {
            let a=tracks[i]
            try require(t.size==a.size && t.count==a.count && t.mode==a.mode && t.session==a.session && t.lba==a.lba && t.gap==a.gap && t.highDensity==a.highDensity,"El índice convertido no coincide con el original.")
            let f=try FileHandle(forReadingFrom:t.url);defer{try? f.close()}
            try f.seek(toOffset:UInt64(t.start-t.stored*t.size))
            var h=SHA256(),n=(t.count+t.stored)*t.size
            if t.gap>t.stored {h.update(data:Data(count:(t.gap-t.stored)*t.size))}
            progress(L("Validando la conversión · Pista \(i+1)","Checking conversion · Track \(i+1)"),Double(i)/Double(check.count))
            while n>0 {
                guard let d=try f.read(upToCount:min(n,1048576)),!d.isEmpty else {throw Problem("Pista exportada incompleta.")}
                h.update(data:d);n-=d.count
            }
            try require(Data(h.finalize())==hashes[i],"La conversión alteró la pista \(i+1).","Conversion changed track \(i+1).")
        }
        try fm.moveItem(at:toCDI ? image : tmp,to:dest)
        return dest
    }
}
