import Foundation
import CryptoKit
import DiscRecording
import IOKit

typealias Feedback = (String,Double)->Void
func digest(_ url:URL) throws -> Data {
    let f=try FileHandle(forReadingFrom:url);defer{try? f.close()}
    var h=SHA256()
    while let d=try f.read(upToCount:1048576), !d.isEmpty {h.update(data:d)}
    return Data(h.finalize())
}
final class Prepared {
    let plan:Plan
    let folder=FileManager.default.temporaryDirectory.appendingPathComponent("Spiral-"+UUID().uuidString)
    var files=[URL](),hashes=[Data]()
    // hashes are always over the payload returned by readcd, not XA framing.
    private var rawHash:Data?
    static let cue=Data("FILE \"session1.bin\" BINARY\n  TRACK 01 MODE2/2352\n    INDEX 01 00:00:00\n".utf8)
    var cueURL:URL {folder.appendingPathComponent("session1.cue")}
    private static func xaBuffer(_ t:Track,_ start:Int,_ source:Data,_ logical:Data) throws -> Data {
        let count=logical.count/2048
        var raw=Data(count:count*2352)
        try raw.withUnsafeMutableBytes { (dst:UnsafeMutableRawBufferPointer) in
            try logical.withUnsafeBytes { (data:UnsafeRawBufferPointer) in
                try source.withUnsafeBytes { (src:UnsafeRawBufferPointer) in
                    for i in 0..<count {
                        let frame=dst.baseAddress!.advanced(by:i*2352).assumingMemoryBound(to:UInt8.self)
                        if t.offset>0 {
                            memcpy(frame+16,src.baseAddress!+i*t.size+t.offset-8,8)
                        }
                        // CDI images may have placeholder subheaders and no EDC/ECC.
                        if (16..<24).allSatisfy({frame[$0]==0}) {frame[18]=8;frame[22]=8}
                        memcpy(frame+24,data.baseAddress!+i*2048,2048)
                        let address=UInt32(t.lba+start+i+150)
                        guard do_encode_L2(frame,Int32(SPIRAL_XA_FORM1),address)==0,
                              frame[15]==2,memcmp(frame+24,data.baseAddress!+i*2048,2048)==0 else {
                            throw Problem("No se pudo preparar el sector XA \(start+i) de la sesión 1.","Could not prepare XA sector \(start+i) in session 1.")
                        }
                    }
                }
            }
        }
        return raw
    }
    deinit {try? FileManager.default.removeItem(at:folder)}
    init(_ p:Plan,_ progress:Feedback) throws {
        plan=p
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        let room=try folder.resourceValues(forKeys:[.volumeAvailableCapacityKey]).volumeAvailableCapacity
        let encodedExtra=p.saoData ? p.tracks[0].count*(2352-2048):0
        let required=p.tracks.reduce(0){$0+$1.count*$1.length}+(p.tracks.map{$0.count*$0.length}.max() ?? 0)+encodedExtra
        if let room=room {try require(room>required+16_777_216,"Se necesita más espacio temporal para preparar y verificar el CD-R.")}
        let total=p.tracks.reduce(0){$0+$1.count}
        var done=0
        for (index,t) in p.tracks.enumerated() {
            let raw=p.saoData && index==0
            let out=folder.appendingPathComponent(raw ? "session1.bin":"track\(index)."+(t.audio ? "raw":"iso"))
            files.append(out)
            try Data().write(to:out)
            let f=try FileHandle(forReadingFrom:t.url),g=try FileHandle(forWritingTo:out)
            defer { try? f.close();try? g.close() }
            try f.seek(toOffset:UInt64(t.start))
            var h=SHA256(),encoded=SHA256()
            for at in stride(from:0,to:t.count,by:512) {
                let k=min(t.count-at,512)
                guard let chunk=try f.read(upToCount:k*t.size),chunk.count==k*t.size else {throw Problem("Lectura incompleta de la pista \(index+1).","Incomplete read of track \(index+1).")}
                var payload=chunk
                if t.offset>0 {
                    payload=Data(count:k*2048)
                    try chunk.withUnsafeBytes { (input:UnsafeRawBufferPointer) in
                        try payload.withUnsafeMutableBytes { (output:UnsafeMutableRawBufferPointer) in
                            for i in 0..<k {
                                let x=i*t.size+t.offset
                                guard (t.size != 2352 || input[x-9]==2), input[x-6]&32==0,
                                    memcmp(input.baseAddress!+x-8,input.baseAddress!+x-4,4)==0 else {
                                    throw Problem("Sector XA incompatible en pista \(index+1), sector \(at+i).","Unsupported XA sector in track \(index+1), sector \(at+i).")
                                }
                                memcpy(output.baseAddress!+i*2048,input.baseAddress!+x,2048)
                            }
                        }
                    }
                }
                if at+k==t.count && t.padding>0 {payload.append(Data(count:t.padding*t.length))}
                h.update(data:payload)
                if raw {
                    let frameData=try Self.xaBuffer(t,at,chunk,payload)
                    try g.write(contentsOf:frameData);encoded.update(data:frameData)
                } else {try g.write(contentsOf:payload)}
                done+=k;progress(L("Analizando pista \(index+1) de \(p.tracks.count)","Analyzing track \(index+1) of \(p.tracks.count)"),Double(done)/Double(total))
            }
            try g.synchronize()
            if raw {
                rawHash=Data(encoded.finalize())
                try Self.cue.write(to:cueURL,options:.withoutOverwriting)
            }
            hashes.append(Data(h.finalize()))
        }
        try check(progress)
    }
    func check(_ progress:Feedback) throws {
        if plan.saoData {
            try require(try bytes(files[0])==plan.tracks[0].count*2352 && rawHash != nil &&
                        Data(contentsOf:cueURL)==Self.cue,"La pista o el CUE temporal de la sesión SAO cambió.")
        }
        for (i,u) in files.enumerated() {
            progress(L("Comprobando pista \(i+1) sin grabar","Checking track \(i+1) without burning"),Double(i)/Double(files.count))
            let expected=i==0 ? rawHash ?? hashes[i]:hashes[i]
            try require(try digest(u)==expected,"La copia temporal cambió. Abrí la imagen otra vez.")
        }
    }
}
func targets()->[String:String] {
    var list=[String:String]()
    for kind in ["IOCompactDiscServices","IODVDServices","IOBDServices"] {
        var it:io_iterator_t=0
        guard IOServiceGetMatchingServices(kIOMainPortDefault,IOServiceMatching(kind),&it)==KERN_SUCCESS else {continue}
        defer { IOObjectRelease(it) }
        var i=0
        while true {
            let obj=IOIteratorNext(it);if obj==0 {break}
            defer{IOObjectRelease(obj)}
            var buf=[CChar](repeating:0,count:4096)
            if IORegistryEntryGetPath(obj,kIOServicePlane,&buf)==0 {
                // libscg 3.02a09 increments its iterator twice per skipped service.
                list[String(cString:buf)]="\(kind)/\(i*2)"
            }
            i+=1
        }
    }
    return list
}
struct Drive:Identifiable,Equatable {
    var id:String,name:String,product:String,target:String,speeds:[Int],free:Int,blank:Bool
    var bsd="", appendable=false, next = -1, used=0, sessions=0, recorded=0, mode2=false, isCD=false, burnfree=false
    var trayOpen=false, occupied=false, empty=false
    var audioStarts=[Int]()
    var resume:Bool {
        isCD && !blank && appendable && sessions==1 && recorded>0 &&
        ((mode2 && recorded==1) || audioStarts.count==recorded)
    }
    var summary:String {
        L("\(name) · \(target) · \(bsd) · sesiones \(sessions) · pistas \(recorded) · siguiente LBA \(next) · libres \(free) · ampliable \(appendable) · velocidades \(speeds)","\(name) · \(target) · \(bsd) · sessions \(sessions) · tracks \(recorded) · next LBA \(next) · free \(free) · appendable \(appendable) · speeds \(speeds)")
    }
    static func scan()->[Drive] {
        let map=targets()
        var list=[Drive]()
        for case let d as DRDevice in DRDevice.devices() {
            let info=d.info() ?? [:], status=d.status() ?? [:]
            let caps=info[DRDeviceWriteCapabilitiesKey] as? NSDictionary
            if (caps?[DRDeviceCanWriteCDRKey] as? Bool)==false {continue}
            let media=status[DRDeviceMediaInfoKey] as? NSDictionary
            let speeds=((media?[DRDeviceBurnSpeedsKey] ?? status[DRDeviceBurnSpeedsKey]) as? [NSNumber] ?? []).map{Int(($0.floatValue/DRDeviceBurnSpeedCD1x).rounded())}.filter{$0>0 && $0<=56}
            let free=Int((media?[DRDeviceMediaFreeSpaceKey] as? DRMSF)?.sectors() ?? 0)
            let cdr=(media?[DRDeviceMediaTypeKey] as? String)==DRDeviceMediaTypeCDR
            let name=(info[DRDeviceProductNameKey] as? String ?? "").trimmingCharacters(in:.whitespaces)
            let path=d.ioRegistryEntryPath() ?? ""
            let bus=(info[DRDevicePhysicalInterconnectKey] as? String ?? "").replacingOccurrences(of:"DRDevicePhysicalInterconnect",with:"")
            let match=map.filter{path==$0.key || path.hasPrefix($0.key+"/") || $0.key.hasPrefix(path+"/")}
            let target=match.count==1 ? match.first!.value : (map.count==1 && DRDevice.devices().count==1 ? map.first!.value : "")
            var item=Drive(id:path,name:"\(info[DRDeviceVendorNameKey] as? String ?? "") \(name) · \(bus)",product:name,target:target,speeds:Array(Set(speeds)).sorted(),free:free,blank:cdr && (media?[DRDeviceMediaIsBlankKey] as? Bool)==true)
            item.burnfree=caps?[DRDeviceCanUnderrunProtectCDKey] as? Bool ?? false
            item.trayOpen=status[DRDeviceIsTrayOpenKey] as? Bool ?? false
            item.occupied=(status[DRDeviceMediaStateKey] as? String)==DRDeviceMediaStateMediaPresent
            item.empty=(status[DRDeviceMediaStateKey] as? String)==DRDeviceMediaStateNone
            item.isCD=cdr
            item.bsd=media?[DRDeviceMediaBSDNameKey] as? String ?? ""
            item.appendable=media?[DRDeviceMediaIsAppendableKey] as? Bool ?? false
            item.sessions=media?[DRDeviceMediaSessionCountKey] as? Int ?? 0
            item.recorded=media?[DRDeviceMediaTrackCountKey] as? Int ?? 0
            if let tracks=media?[DRDeviceTrackInfoKey] as? NSDictionary {
                for case let t as NSDictionary in tracks.allValues {
                    if t[DRTrackIsEmptyKey] as? Bool == true {
                        if t[DRSessionNumberKey] as? Int == 2 {item.next=t[DRNextWritableAddressKey] as? Int ?? -1}
                    } else if t[DRBlockTypeKey] as? Int == 0,let start=t[DRTrackStartAddressKey] as? Int {
                        item.audioStarts.append(start)
                    } else if t[DRTrackNumberKey] as? Int == 1 {
                        item.used=t[DRTrackLengthKey] as? Int ?? 0
                        item.mode2=t[DRBlockTypeKey] as? Int == 10 && t[DRTrackStartAddressKey] as? Int == 0
                    }
                }
            }
            item.audioStarts.sort()
            list.append(item)
        }
        return list
    }
    func issue(_ p:Plan?,speed:Int)->String? {
        if target.isEmpty || product.isEmpty {return L("No se pudo identificar la unidad de forma inequívoca.")}
        if resume {
            guard let p=p else {return L("Elegí la imagen original para reanudar.")}
            if next<0 {return L("La unidad aún no informó el inicio de la sesión 2. Actualizá la lista de unidades.")}
            if next != p.second {return L("Inicio de sesión 2 · disco \(next), imagen \(p.second). No se puede continuar.","Session 2 start · disc \(next), image \(p.second). Cannot continue.")}
            if p.audio {
                if audioStarts != p.tracks.dropLast().map(\.lba) {return L("Las pistas de audio no coinciden con la imagen.")}
            } else if !mode2 || p.tracks[0].count != used {return L("La primera pista de datos no coincide con esta imagen.")}
            if p.blocks-next>free {return L("No hay espacio para la segunda sesión.")}
        } else if !blank {return L("Insertá un CD-R en blanco.")}
        if !speeds.contains(speed) {return L("No hay velocidad de escritura válida.")}
        if !resume,let p=p,p.blocks>free {return L("Faltan \(p.blocks-free) sectores. No se usará sobregrabación.","Short by \(p.blocks-free) sectors. Overburning is disabled.")}
        return nil
    }
}
func match(_ s:String,_ pattern:String)->[String] {
    guard let exp=try? NSRegularExpression(pattern:pattern) else{return []}
    return exp.matches(in:s,range:NSRange(s.startIndex...,in:s)).compactMap{m in
        guard let r=Range(m.range(at:1),in:s) else{return nil};return String(s[r])
    }
}
// A polling refresh, a speed change or opening a different image must not
// re-enable a failed recovery. A transient "unknown" is not a disc change.
struct RecoveryGate {
    private var stops=[String:LocalLine]()
    private var emptySince=[String:Date]()
    func reason(_ d:Drive?)->LocalLine? {
        guard let d=d else{return nil}
        return stops[d.id]
    }
    mutating func block(_ d:Drive,_ line:LocalLine) {
        stops[d.id]=line
        emptySince[d.id]=nil
    }
    mutating func observe(_ list:[Drive],now:Date=Date()) {
        for id in Array(stops.keys) {
            guard let d=list.first(where:{$0.id==id}) else {emptySince[id]=nil;continue}
            if d.empty && !d.occupied {
                if emptySince[id]==nil {emptySince[id]=now}
            } else {emptySince[id]=nil}
            if d.trayOpen || d.blank || (emptySince[id].map{now.timeIntervalSince($0)>=3} ?? false) {
                stops[id]=nil;emptySince[id]=nil
            }
        }
    }
}
// The IOMedia entry is scoped to one insertion. A drive path, disc size or
// disk number can all be reused when another CD is inserted. Never use one
// of those, or a sample of the contents, to identify a previously checked CD.
struct MediumIdentity: Codable,Equatable {
    let boot:String, entry:UInt64
    private static let bootSession:String = {
        var size=0
        if sysctlbyname("kern.bootsessionuuid",nil,&size,nil,0)==0, size>1,size<256 {
            var bytes=[CChar](repeating:0,count:size)
            if sysctlbyname("kern.bootsessionuuid",&bytes,&size,nil,0)==0,
               let uuid=UUID(uuidString:String(cString:bytes)) {return uuid.uuidString}
        }
        // If the boot UUID is unavailable, allow reuse in this process only.
        return UUID().uuidString
    }()
    static func current(_ d:Drive)->Self? {
        guard d.resume,!d.trayOpen,!d.empty,!d.id.isEmpty,!d.bsd.isEmpty,
              let matching=IOBSDNameMatching(kIOMainPortDefault,0,d.bsd) else{return nil}
        let media=IOServiceGetMatchingService(kIOMainPortDefault,matching)
        guard media != 0 else{return nil}
        defer{IOObjectRelease(media)}
        var path=[CChar](repeating:0,count:4096), entry:UInt64=0
        guard IOObjectConformsTo(media,"IOMedia") != 0,
              IORegistryEntryGetPath(media,kIOServicePlane,&path)==KERN_SUCCESS,
              String(cString:path).hasPrefix(d.id+"/"),
              IORegistryEntryGetRegistryEntryID(media,&entry)==KERN_SUCCESS,entry != 0 else{return nil}
        return Self(boot:bootSession,entry:entry)
    }
}

struct SessionProof:Codable,Equatable {
    let medium:MediumIdentity
    let drive:String,target:String,product:String
    let next:Int,free:Int,used:Int,recorded:Int
    let audio:[Int],layout:[[Int]],hashes:[Data]
    let sao:Bool
    init(_ d:Drive,_ p:Prepared,_ id:MediumIdentity) {
        medium=id;drive=d.id;target=d.target;product=d.product
        next=d.next;free=d.free;used=d.used;recorded=d.recorded;audio=d.audioStarts
        hashes=p.hashes;sao=p.plan.saoData
        layout=p.plan.tracks.map{[$0.mode,$0.session,$0.lba,$0.count,$0.padding,$0.gap]}
    }
}

// Only metadata and SHA-256 fingerprints, never a game, path to an image,
// or a write authorization. One atomic record per drive, bounded across discs.
final class VerificationCache {
    static let shared=VerificationCache(folder:FileManager.default.urls(for:.cachesDirectory,in:.userDomainMask).first?.appendingPathComponent("local.spiral.DiscWriter/verified-v1"))
    let folder:URL?
    let identify:(Drive)->MediumIdentity?
    private var memory=[String:SessionProof]()
    private let lock=NSLock()
    init(folder:URL?,identify:@escaping (Drive)->MediumIdentity?=MediumIdentity.current) {
        self.folder=folder;self.identify=identify
    }
    private func file(_ d:Drive)->URL? {
        let key=SHA256.hash(data:Data(d.id.utf8)).map{String(format:"%02x",$0)}.joined()
        return folder?.appendingPathComponent(key+".json")
    }
    func snapshot(_ d:Drive,_ p:Prepared)->SessionProof? {
        guard d.resume,!d.empty,!d.trayOpen,d.recorded==p.plan.tracks.count-1,
              d.next==p.plan.second,d.free>=p.plan.blocks-d.next,
              d.issue(p.plan,speed:d.speeds.first ?? 0)==nil,
              let id=identify(d) else{return nil}
        return SessionProof(d,p,id)
    }
    func lookup(_ d:Drive,_ p:Prepared)->SessionProof? {
        guard let expected=snapshot(d,p) else{return nil}
        lock.lock();defer{lock.unlock()}
        if let backup=memory[d.id] {return expected==backup ? expected:nil}
        guard let url=file(d),let raw=try? Data(contentsOf:url),raw.count<65536,
              let saved=try? JSONDecoder().decode(SessionProof.self,from:raw),saved==expected else{return nil}
        return expected
    }
    @discardableResult func save(_ proof:SessionProof,_ d:Drive)->Bool {
        lock.lock();defer{lock.unlock()}
        memory[d.id]=proof
        guard let folder=folder,let url=file(d) else{return false}
        do {
            try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
            try JSONEncoder().encode(proof).write(to:url,options:.atomic)
            memory[d.id]=nil
            return true
        } catch {return false}
    }
    func forget(_ d:Drive) {
        lock.lock();defer{lock.unlock()}
        memory[d.id]=nil
        if let url=file(d) {try? FileManager.default.removeItem(at:url)}
    }
}

final class Writer {
    var cache=VerificationCache.shared
    var reuse:SessionProof?
    private(set) var verifiedSession:SessionProof?
    private func requireProof(_ proof:SessionProof,_ now:Drive) throws {
        try require(cache.lookup(now,prepared)==proof,
                    "Cambió el disco o venció la comprobación. Verificá la sesión 1 para continuar.",
                    "Disc changed or verification expired. Verify session 1 to continue.")
    }
    private(set) var recoveryStop:LocalLine?
    let d:Drive,speed:Int,prepared:Prepared,progress:Feedback
    var log="",started=false,closed=false,verify=true,eject=false,verified=false,ejected=false
    var stepLine=LocalLine("Controles previos"),ejectLine=LocalLine("")
    var step:String {stepLine.current}
    var ejectNote:String {ejectLine.current}
    func trace(_ text:String) {
        log+="\n[\(ISO8601DateFormatter().string(from:Date()))] \(text)\n"
    }
    var successLine:LocalLine {
        LocalLine(verified ? "CD-R grabado y datos verificados." : "CD-R grabado.") +
            (ejected ? LocalLine(" Disco expulsado.") : ejectLine)
    }
    var success:String {successLine.current}
    init(_ drive:Drive,_ rate:Int,_ p:Prepared,_ feedback:@escaping Feedback) {
        d=drive;speed=rate;prepared=p;progress=feedback
        trace(L("\(p.plan.title) · \(p.plan.method) · \(rate)× · LBA esperado \(p.plan.second) · \(p.plan.blocks) sectores\n\(drive.summary)","\(p.plan.title) · \(p.plan.method) · \(rate)× · expected LBA \(p.plan.second) · \(p.plan.blocks) sectors\n\(drive.summary)"))
        if p.plan.original.last!.count != p.plan.tracks.last!.count {
            trace(L("Se validaron dos sectores XA de cierre. TAO aporta el cierre de la segunda sesión. La imagen se conserva completa.","Two XA closing sectors validated. TAO supplies the second session run-out. The source image is unchanged."))
        }
        if p.plan.saoData {trace(L("Sesión 1 SAO · XA 2352 · \(p.plan.tracks[0].count) sectores íntegros · sesión 2 TAO · \(p.plan.tracks[1].count) sectores de datos.","Session 1 SAO · XA 2352 · \(p.plan.tracks[0].count) intact sectors · session 2 TAO · \(p.plan.tracks[1].count) data sectors."))}
    }
    func checkReadOutput(_ text:String,exit:Int32) throws {
        let lower=text.lowercased()
        guard lower.contains("not corrected") || lower.contains("could not be read correctly") else {return}
        let sector=match(lower,"error on sector +([0-9]+) +not corrected").first
        let es=sector.map{"Sector \($0) ilegible"} ?? "Lectura incompleta"
        let en=sector.map{"Sector \($0) unreadable"} ?? "Incomplete read"
        trace("readcd · \(exit) · "+L(es,en))
        if d.resume && !started {
            cache.forget(d)
            let failure=Problem("\(es) en la sesión 1. No se grabó la sesión 2. El CD-R no se puede sobrescribir. Expulsalo y revisalo o usá otro.","\(en) in session 1. Session 2 was not written. CD-Rs cannot be overwritten. Eject and inspect this disc or use another.")
            recoveryStop=failure.line
            throw failure
        }
        throw Problem(es,en)
    }
    @discardableResult func run(_ args:[String],_ read:Bool=false,_ stage:String="") throws ->String {
        let proc=Process(),pipe=Pipe()
        proc.executableURL=Bundle.main.executableURL!.deletingLastPathComponent().appendingPathComponent(read ? "readcd":"cdrecord")
        proc.arguments=["dev="+d.target]+args
        proc.environment=["LC_ALL":"C","PATH":"/usr/bin:/bin"]
        proc.currentDirectoryURL=prepared.folder
        proc.standardInput=FileHandle.nullDevice;proc.standardOutput=pipe;proc.standardError=pipe
        trace("\(step) · \(proc.executableURL!.lastPathComponent) \((proc.arguments ?? []).joined(separator:" "))")
        try proc.run()
        var result="",lastPercent = -1
        while true {
            let chunk=pipe.fileHandleForReading.availableData
            if chunk.isEmpty {break}
            let s=String(decoding:chunk,as:UTF8.self)
            result+=s
            if !stage.isEmpty,let row=s.components(separatedBy:.newlines).last(where:{$0.contains("MB written") || $0.contains("Fixating") || $0.contains("addr:")}) {
                if read,let addr=match(row,"addr: +([0-9]+)").last.flatMap(Int.init),let range=args.first?.dropFirst(8).split(separator:"-").compactMap({Int($0)}),range.count==2,range[1]>range[0] {
                    let rate=min(1,max(0,Double(addr-range[0])/Double(range[1]-range[0])))
                    let percent=Int(rate*100)
                    if percent != lastPercent {
                        lastPercent=percent
                        progress(stage+" · "+String(percent)+" %",rate)
                    }
                } else {progress(stage+" · "+String(row.prefix(65)),-1)}
            }
        }
        proc.waitUntilExit()
        // Retain all errors and retries, not thousands of transient progress rows.
        let detail=read ? result.components(separatedBy:.newlines).filter { row in
            !row.isEmpty && row.range(of:"^addr: +[0-9]+( +cnt: +[0-9]+)? *$",options:.regularExpression)==nil
        }.joined(separator:"\n") : result
        log+="\n"+(stage.isEmpty ? args.joined(separator:" ") : stage)+L(" · salida ")+String(proc.terminationStatus)+"\n"+detail+"\n"
        if read {try checkReadOutput(result,exit:proc.terminationStatus)}
        guard proc.terminationStatus==0 else {
            let lines=result.split(whereSeparator:\.isNewline).map(String.init)
            let cause=lines.last {line in
                ["sense key","sense code","input/output error","cannot ","failed","busy","not ready","write error"].contains(where:line.lowercased().contains) && !line.contains("Cannot read drive buffer")
            } ?? lines.last ?? L("Sin detalle de la unidad")
            throw Problem("\(stage.isEmpty ? args[0] : stage) · salida \(proc.terminationStatus) · \(cause.prefix(210))","\(stage.isEmpty ? args[0] : stage) · exit code \(proc.terminationStatus) · \(cause.prefix(210))")
        }
        return result
    }
    func validate() throws {
        guard let current=Drive.scan().first(where:{$0.id==d.id}) else {throw Problem("La grabadora seleccionada se desconectó.")}
        if current != d {trace(L("Antes · \(d.summary)\nAhora · \(current.summary)","Before · \(d.summary)\nNow · \(current.summary)"));throw Problem("Cambió la unidad o el disco. Volvé a comprobarlos.")}
        if let e=current.issue(prepared.plan,speed:speed){throw Problem(e)}
    }
    // Exclusive access by cdrecord temporarily removes the medium from DiscRecording.
    // Require two complete, unchanged snapshots after the helper has released the drive.
    func waitForMedia() throws {
        progress(L("Esperando que macOS reconozca el CD-R…"),-1)
        var consecutive=0
        let start=ProcessInfo.processInfo.systemUptime
        while ProcessInfo.processInfo.systemUptime-start < 12 {
            if let current=Drive.scan().first(where:{$0.id==d.id}) {
                try require(current.product==d.product && (current.target.isEmpty || current.target==d.target),"Cambió la grabadora durante la consulta.")
                if current==d {
                    consecutive+=1
                    if consecutive>=2 {
                        if let e=current.issue(prepared.plan,speed:speed){throw Problem(e)}
                        let elapsed=ProcessInfo.processInfo.systemUptime-start
                        log+=L("Medio confirmado tras ")+String(format:"%.2f",elapsed)+" s · "+String(current.free)+L(" sectores libres · ")+String(speed)+"×\n"
                        return
                    }
                } else {
                    consecutive=0
                    if current.free>0 && !current.speeds.isEmpty && !current.target.isEmpty {
                        throw Problem("El disco o sus velocidades cambiaron. Revisá la unidad antes de continuar.")
                    }
                }
            } else {consecutive=0}
            Thread.sleep(forTimeInterval:0.35)
        }
        throw Problem("macOS no volvió a confirmar el CD-R virgen en 12 segundos. No se inició la escritura.")
    }
    func preflight() throws ->String {
        try prepared.check(progress)
        try validate()
        progress(L("Consultando la grabadora…"),-1)
        let id=try run(["-atip"])
        let modes=id.split(whereSeparator:\.isNewline).first{$0.hasPrefix("Supported modes:")}?.split(whereSeparator:\.isWhitespace) ?? []
        try require(id.contains(d.product) && id.contains("ATIP start of lead out") && modes.contains("TAO"),"El motor no confirmó la unidad, el disco o el modo TAO.")
        if prepared.plan.audio || prepared.plan.saoData {
            try require(modes.contains("SAO"),"Esta imagen requiere SAO en la primera sesión y la unidad no lo confirmó. No se inició la escritura.")
        }
        try waitForMedia()
        return id
    }
    // Mounted ISO volumes prevent exclusive access. Release the optical disk only.
    func releaseOptical(_ media:Drive, ejecting:Bool=false) throws {
        try require(media.isCD && media.bsd.range(of:"^disk[0-9]+$",options:.regularExpression) != nil && media.id==d.id && media.target==d.target && targets()[d.id]==d.target,"No se pudo identificar el dispositivo óptico.")
        let task=Process(),pipe=Pipe()
        task.executableURL=URL(fileURLWithPath:"/usr/sbin/diskutil")
        task.arguments=[ejecting ? "eject" : "unmountDisk","/dev/"+media.bsd]
        task.standardOutput=pipe;task.standardError=pipe;task.standardInput=FileHandle.nullDevice
        try task.run()
        let msg=pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        trace(L("diskutil \(task.arguments!.joined(separator:" ")) · salida \(task.terminationStatus) · \(String(decoding:msg,as:UTF8.self))","diskutil \(task.arguments!.joined(separator:" ")) · exit code \(task.terminationStatus) · \(String(decoding:msg,as:UTF8.self))"))
        try require(task.terminationStatus==0,ejecting ? "No se pudo expulsar el disco. Usá Finder." : "Cerrá los archivos abiertos del CD-R y volvé a probar. No se forzó el desmontaje.")
    }
    func waitDisc(_ final:Bool) throws ->Drive {
        let start=ProcessInfo.processInfo.systemUptime
        var previous:Drive?
        while ProcessInfo.processInfo.systemUptime-start<45 {
            Thread.sleep(forTimeInterval:0.6)
            guard let now=Drive.scan().first(where:{$0.id==d.id}),now.target==d.target,now.product==d.product,now.isCD,!now.bsd.isEmpty else {previous=nil;continue}
            if now != previous {trace(L("Esperando \(final ? "cierre" : "sesión 2") · \(now.summary)","Waiting for \(final ? "disc finalization" : "session 2") · \(now.summary)"))}
            if now==previous && (final ? now.sessions==2 : (now.sessions==1 && now.next>=0 && now.appendable && now.free>0 && !now.speeds.isEmpty && now.recorded>0)) {return now}
            previous=now
        }
        throw Problem("macOS no confirmó \(final ? "el cierre para releer datos" : "la sesión abierta") en 45 s. Conservá el CD-R y revisá el registro.","macOS did not confirm \(final ? "finalization for readback" : "an open session") within 45 seconds. Keep the CD-R and check the log.")
    }
    func checkSecond(_ now:Drive) throws {
        let p=prepared.plan
        trace(L("Sesión abierta · \(now.summary)","Open session · \(now.summary)"))
        try require(now.next==p.second,"La segunda sesión empieza en \(now.next) y la imagen requiere \(p.second).","Session 2 starts at \(now.next) but the image requires \(p.second).")
        try require(now.recorded==p.tracks.count-1,"Pistas grabadas \(now.recorded), esperadas \(p.tracks.count-1).","Tracks written: \(now.recorded), expected: \(p.tracks.count-1).")
        try require(now.free>=p.blocks-p.second,"Quedan \(now.free) sectores y se necesitan \(p.blocks-p.second).","\(now.free) sectors available, \(p.blocks-p.second) required.")
        try require(now.speeds.contains(speed),"La unidad dejó de ofrecer \(speed)×. Velocidades actuales \(now.speeds).","The drive no longer offers \(speed)×. Current speeds: \(now.speeds).")
        if !p.audio {try require(now.resume && now.used==p.tracks[0].count,"Tipo o longitud de la primera sesión incorrectos.")}
    }
    func compareTrack(_ i:Int) throws {
        let t=prepared.plan.tracks[i]
        let out=prepared.folder.appendingPathComponent("readback-\(i).bin")
        defer {
            try? FileManager.default.removeItem(at:out)
            try? FileManager.default.removeItem(atPath:out.path+".toc")
        }
        let count=t.count+t.padding
        if let space=try prepared.folder.resourceValues(forKeys:[.volumeAvailableCapacityKey]).volumeAvailableCapacity {
            try require(space>count*(t.audio ? 2448:2048)+16_777_216,
                "Falta espacio temporal en la Mac para verificar la pista. Liberá espacio y volvé a intentar.",
                "Not enough temporary space on your Mac to verify the track. Free up space and try again.")
        }
        var args=["sectors=\(t.lba)-\(t.lba+count)","f="+out.path,"retries=4"]
        if t.audio {args.append("-clone")}
        else if d.resume && !started {
            // readcd seeks again after ten retries. Limit this to read-only recovery.
            args[2]="retries=12"
            args.append("speed=8")
        }
        try run(args,true,L("Lectura de pista \(i+1)","Reading track \(i+1)"))
        var actual:Data
        if t.audio {
            try require(try bytes(out)==count*2448,"La unidad no entregó todos los sectores de audio de la pista \(i+1).","The drive did not return all audio sectors of track \(i+1).")
            let f=try FileHandle(forReadingFrom:out);defer{try? f.close()}
            var h=SHA256()
            for at in stride(from:0,to:count,by:256) {
                let n=min(256,count-at)
                guard let data=try f.read(upToCount:n*2448),data.count==n*2448 else{throw Problem("Audio incompleto en \(at).","Incomplete audio at \(at).")}
                var payload=Data()
                for j in 0..<n {payload.append(data[j*2448..<(j*2448+2352)])}
                h.update(data:payload)
            }
            actual=Data(h.finalize())
        } else {
            try require(try bytes(out)==count*2048,"Lectura de datos incompleta. No se pudo verificar la pista.","Incomplete data read. The track could not be verified.")
            actual=try digest(out)
        }
        try require(actual==prepared.hashes[i],"La pista \(i+1) no coincide con la imagen seleccionada.","Track \(i+1) does not match the selected image.")
        trace(L("Pista \(i+1) · \(count) sectores verificados por SHA-256.","Track \(i+1) · \(count) sectors verified with SHA-256."))
    }
    // Diagnostic only. A matching sample never grants permission to resume.
    func inspectSector(_ sector:Int) throws {
        let t=prepared.plan.tracks[0]
        stepLine=LocalLine("Comparar sector \(sector)","Compare sector \(sector)")
        try require(d.resume && !t.audio && t.lba==0 && (0..<t.count).contains(sector),
                    "Sector fuera de la primera pista de datos.","Sector outside the first data track.")
        try validate()
        let now=try waitDisc(false)
        try checkSecond(now)
        try require(now==d,"Cambió el disco antes de verificar.")
        let out=prepared.folder.appendingPathComponent("sector.bin")
        defer {try? FileManager.default.removeItem(at:out)}
        let expected=try t.sector(sector)
        cache.forget(d)
        try releaseOptical(now)
        try run(["sectors=\(sector)-\(sector+1)","f="+out.path,"retries=12","speed=8"],true,step)
        let actual=try Data(contentsOf:out)
        try require(actual.count==2048 && expected==actual,
                    "El sector \(sector) no coincide. Revisá la imagen original.",
                    "Sector \(sector) does not match. Check the original image.")
        let after=try waitDisc(false)
        try require(after==d,"Cambió el disco durante la comprobación.")
        trace(L("Sector \(sector) · coinciden los 2048 bytes. Falta verificar la sesión completa.","Sector \(sector) · all 2048 bytes match. Full session verification still required."))
    }
    func inspect() throws {
        stepLine=LocalLine("Comprobar la primera sesión")
        try require(d.resume,"La primera sesión no está abierta para continuar.")
        try prepared.check(progress)
        try validate()
        cache.forget(d)
        try prepareSecond(true,inspectOnly:true)
    }
    func prepareSecond(_ resume:Bool,inspectOnly:Bool=false) throws {
        stepLine=LocalLine(resume ? "Comprobar la primera sesión" : "Transición a sesión 2")
        progress(L("Confirmando la sesión abierta…"),-1)
        var now=try waitDisc(false)
        try checkSecond(now)
        if resume {
            try require(d.resume && now==d,"Cambió el disco antes de verificar.")
            if let proof=reuse,!inspectOnly {
                try requireProof(proof,now)
                trace(L("Se reutilizó la comprobación SHA-256 de la sesión 1. Mismo medio, pistas, posición y capacidad.",
                        "Reused session 1 SHA-256 verification. Same medium, tracks, position and capacity."))
                progress(L("Sesión 1 verificada · comprobando la unidad","Session 1 verified · checking drive"),-1)
            } else {
                for i in prepared.plan.tracks.indices.dropLast() {
                    try releaseOptical(now)
                    progress(L("Verificando sesión 1 · pista \(i+1)","Verifying session 1 · track \(i+1)"),-1)
                    try compareTrack(i)
                    now=try waitDisc(false)
                    try checkSecond(now)
                    try require(now==d,"Cambió el disco durante la comprobación.")
                }
                if inspectOnly {
                    // readcd temporarily removes the IOMedia. Bind the proof to
                    // the stable entry after the last track has been released.
                    if let proof=cache.snapshot(now,prepared) {
                        verifiedSession=proof
                        let persisted=cache.save(proof,now)
                        trace(persisted ? L("Verificación guardada para esta inserción.","Verification saved for this insertion.") :
                            L("Verificación guardada en memoria.","Verification saved in memory."))
                    } else {trace(L("Medio sin identificador estable. No se guardó la verificación.","No stable media ID. Verification was not saved."))}
                    return
                }
            }
        }
        log+=L("DiscRecording · inicio de la segunda sesión \(now.next)\n","DiscRecording · session 2 start \(now.next)\n")
        // Finder may still be mounting the first ISO. Retry only unmounting, never a write.
        for attempt in 1...4 {
            do {try releaseOptical(now);break}
            catch {
                if attempt==4 {throw error}
                let check=try waitDisc(false)
                try checkSecond(check)
                try require(check==now,"La unidad o el CD-R cambió entre sesiones.")
            }
        }
        try require(targets()[d.id]==d.target,"La unidad cambió entre sesiones.")
    }
    func finishEject() {
        stepLine=LocalLine("Expulsión")
        progress(L("Expulsando el CD-R…"),-1)
        do {
            guard let disc=try ejectCandidate() else {
                ejectLine=LocalLine(" La unidad ya no muestra un disco.")
                trace(ejectNote);return
            }
            try releaseOptical(disc,ejecting:true)
            ejected=true
        } catch {
            ejectLine=LocalLine(" Expulsión pendiente. Usá el botón de bandeja.")
            trace(L("Expulsión · \(error.localizedDescription)","Ejection · \(error.localizedDescription)"))
        }
    }
    func ejectCandidate() throws ->Drive? {
        // No data reread or TOC query when verification is off.
        var previous:Drive?
        for _ in 0..<24 {
            Thread.sleep(forTimeInterval:0.5)
            guard let now=Drive.scan().first(where:{$0.id==d.id && $0.product==d.product}) else{previous=nil;continue}
            if previous != now {trace(L("Expulsión · \(now.summary)","Ejection · \(now.summary)"))}
            if now.trayOpen {return nil}
            if now.blank {throw Problem("Se detectó un disco virgen distinto.")}
            if now==previous && now.target==d.target && now.isCD && !now.bsd.isEmpty && !now.appendable &&
                now.recorded==prepared.plan.tracks.count {return now}
            previous=now
        }
        if let last=previous,!last.occupied && !last.isCD {return nil}
        throw Problem("No se pudo identificar el CD-R terminado en la unidad seleccionada.")
    }
    func burn() throws {
        trace(L("Verificar al finalizar \(verify) · expulsar \(eject) · recuperación \(d.resume)","Verify after burning \(verify) · eject \(eject) · recovery \(d.resume)"))
        let activity=ProcessInfo.processInfo.beginActivity(options:[.userInitiated,.idleSystemSleepDisabled],reason:L("Grabando CD-R"))
        defer {ProcessInfo.processInfo.endActivity(activity)}
        let p=prepared.plan
        var common=["-v","speed=\(speed)","fs=16m","gracetime=3"]
        if d.resume {
            if let proof=reuse {
                try requireProof(proof,d)
                // Only track 2 is sent to the drive on resume. Its staged data
                // must still match the fingerprint made when opening the image.
                try require(try digest(prepared.files.last!)==prepared.hashes.last!,
                            "La copia temporal cambió. Abrí la imagen otra vez.")
            } else {try prepared.check(progress)}
            try validate()
            if d.burnfree {common.append("driveropts=burnfree")}
            try prepareSecond(true)
        } else {
            let id=try preflight()
            if id.contains("BURNFREE") {common.append("driveropts=burnfree")}
            var first=["-multi"]
            if p.audio {
                first+=["-dao","-audio","-swab"]
                for i in 0..<(p.tracks.count-1) {
                    if i>0 {first.append("pregap=\(p.tracks[i].gap)")}
                    first.append(prepared.files[i].path)
                }
            } else if p.saoData {
                // Run in the private staging directory. Never pass the user's CUE to cdrecord.
                try require(p.tracks[0].count+11400==p.second,"Longitud SAO incompatible con la segunda sesión.")
                first+=["-sao","cuefile="+prepared.cueURL.lastPathComponent]
            } else {first+=["-tao","-xa",prepared.files[0].path]}
            try require(targets()[d.id]==d.target,"Unidad desconectada.")
            stepLine=LocalLine("Sesión 1")
            started=true
            progress(L("Grabando sesión 1 de 2"),-1)
            try run(common+first,false,L("Sesión 1"))
            try prepareSecond(false)
        }
        if d.resume {
            if let proof=reuse {
                try validate()
                try requireProof(proof,d)
            }
            cache.forget(d)
        }
        stepLine=LocalLine("Sesión 2")
        started=true
        progress(L("Grabando sesión 2 de 2"),-1)
        try run(common+["-tao","-xa",prepared.files.last!.path],false,L("Sesión 2"))
        closed=true
        trace(L("Escritura y cierre completos."))
        if verify {
            stepLine=LocalLine("Verificación de datos")
            try verifyData()
            verified=true
        }
        if eject {finishEject()}
    }
    func verifyData() throws {
        let p=prepared.plan
        progress(L("Verificando el disco"),-1)
        try releaseOptical(waitDisc(true))
        let toc=try run(["-toc"])
        let starts=match(toc,"track:\\s+\\d+\\s+lba:\\s+(\\d+)").compactMap(Int.init)
        try require(starts==p.tracks.map(\.lba),"Las posiciones leídas no coinciden con el plan.")
        // A resumed burn already verified every track of session 1. Check
        // the complete final TOC and read back only what this operation wrote.
        for (i,t) in p.tracks.enumerated() where !t.audio && (!d.resume || t.session==2) {
            try releaseOptical(waitDisc(true))
            try compareTrack(i)
        }
    }
}
