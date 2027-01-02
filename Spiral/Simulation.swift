import Foundation
@main struct Simulation {
    static func checkXA(_ p:Prepared) throws {
        let t=p.plan.original[0]
        let cueTracks=try cue(p.cueURL)
        precondition(cueTracks.count==1 && cueTracks[0].size==2352 && cueTracks[0].count==t.count && cueTracks[0].mode==2)
        precondition(p.plan.second==t.count+11400 && p.plan.tracks[0].count==t.count)
        let original=try Data(contentsOf:t.url,options:.alwaysMapped)
        let written=try Data(contentsOf:p.files[0],options:.alwaysMapped)
        func bcd(_ n:Int)->UInt8 {UInt8(n/10*16+n%10)}
        original.withUnsafeBytes { (src:UnsafeRawBufferPointer) in
            written.withUnsafeBytes { (dst:UnsafeRawBufferPointer) in
                for i in 0..<t.count {
                    let start=i*2352,f=i+150
                    precondition(dst[start+12]==bcd(f/4500) && dst[start+13]==bcd(f/75%60) && dst[start+14]==bcd(f%75) && dst[start+15]==2)
                    precondition(memcmp(src.baseAddress!+t.start+i*t.size+t.offset,dst.baseAddress!+start+24,2048)==0)
                    if i<2 || i%4096==0 || i>=t.count-2 {
                        var crc:UInt32=0
                        for j in (start+16)..<(start+2072) {
                            crc ^= UInt32(dst[j])
                            for _ in 0..<8 {crc=(crc>>1) ^ (crc&1==1 ? 0xd8018001:0)}
                        }
                        for j in 0..<4 {precondition(dst[start+2072+j]==UInt8(truncatingIfNeeded:crc>>(j*8)))}
                    }
                }
            }
        }
        print("XA íntegra ·",t.count,"sectores · todos los datos y direcciones, muestreo EDC · sesión 2",p.plan.second)
    }
    // Reproduce both the standalone read and the recheck after confirmation.
    static func recoveryFailure(_ disc:Drive,_ p:Prepared) throws {
        if !p.plan.audio {
            let sample=Writer(disc,8,p){_,_ in}
            let sector=min(p.plan.tracks[0].count-1,279232)
            try sample.inspectSector(sector)
            precondition(!sample.started && !sample.closed && sample.commands.count==1)
            for invalid in [-1,p.plan.tracks[0].count] {
                do {try sample.inspectSector(invalid);fatalError()} catch {precondition(sample.commands.count==1)}
            }
            sample.corrupt=true
            do {try sample.inspectSector(sector);fatalError()} catch {precondition(!sample.started && sample.recoveryStop==nil)}
            sample.badSector=true
            do {try sample.inspectSector(sector);fatalError()} catch {precondition(!sample.started && sample.recoveryStop != nil)}
        }
        for confirmed in [false,true] {
            let attempt=Writer(disc,8,p){_,_ in}
            attempt.badSector=true;attempt.verify=false;attempt.eject=true
            do {
                if confirmed {try attempt.burn()} else {try attempt.inspect()}
                fatalError("An unreadable sector allowed recovery")
            } catch {
                guard let stop=attempt.recoveryStop else {throw error}
                precondition(!attempt.started && !attempt.closed && attempt.ejectCount==0)
                precondition(attempt.commands.count==1 && attempt.commands[0][0].hasPrefix("sectors=0-"))
                if !p.plan.audio {precondition(attempt.commands[0].contains("retries=12") && attempt.commands[0].contains("speed=8"))}
                precondition(stop.es.contains("279232") && stop.en.contains("279232"))
                var gate=RecoveryGate()
                gate.block(disc,stop)
                var changed=disc;changed.speeds=[4,8]
                let now=Date()
                gate.observe([changed],now:now)
                var other=disc;other.id="other"
                precondition(gate.reason(changed) != nil && gate.reason(other)==nil)
                changed.empty=true;changed.occupied=false
                gate.observe([changed],now:now)
                gate.observe([disc],now:now.addingTimeInterval(4))
                precondition(gate.reason(disc) != nil)
                gate.observe([changed],now:now.addingTimeInterval(5))
                gate.observe([changed],now:now.addingTimeInterval(9))
                precondition(gate.reason(disc)==nil)
                gate.block(disc,stop);changed.blank=true;changed.empty=false
                gate.observe([changed]);precondition(gate.reason(disc)==nil)
                gate.block(disc,stop);changed.blank=false;changed.trayOpen=true
                gate.observe([changed]);precondition(gate.reason(disc)==nil)
            }
        }
        let check=Writer(disc,8,p){_,_ in}
        try check.checkReadOutput("Error on sector 279232 corrected after 11 tries.",exit:0)
        precondition(check.recoveryStop==nil)
        do {try check.checkReadOutput("Error on sector 20 not corrected.",exit:0);fatalError()}
        catch {precondition(check.recoveryStop != nil)}
    }
    static func savedCheck(_ d:Drive,_ p:Prepared) throws {
        let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:folder)}
        var stamp:MediumIdentity?=MediumIdentity(boot:"test",entry:34)
        func cache()->VerificationCache {VerificationCache(folder:folder,identify:{_ in stamp})}
        func writer()->Writer {
            let w=Writer(d,8,p){_,_ in}
            w.verify=false;w.cache=cache()
            return w
        }
        let check=writer()
        try check.inspect()
        guard let proof=check.verifiedSession else {fatalError("No proof")}
        precondition(check.commands.count==p.plan.tracks.count-1 && !check.started)
        // Independent cache instance, as on a relaunch. No reread of the CD.
        precondition(cache().lookup(d,p)==proof)
        var other=d;other.target="different"
        precondition(cache().lookup(other,p)==nil)
        other=d;other.id="different"
        precondition(cache().lookup(other,p)==nil)
        other=d;other.free+=1
        precondition(cache().lookup(other,p)==nil)
        other=d;other.next+=1
        precondition(cache().lookup(other,p)==nil)
        other=d;other.trayOpen=true
        precondition(cache().lookup(other,p)==nil)
        other=d;other.speeds=[8,16]
        precondition(cache().lookup(other,p)==proof)
        for i in p.hashes.indices {
            p.hashes[i][0]^=1
            precondition(cache().lookup(d,p)==nil)
            p.hashes[i][0]^=1
        }
        for newIdentity in [MediumIdentity(boot:"new",entry:34),MediumIdentity(boot:"test",entry:35),nil] {
            stamp=newIdentity
            let stale=writer();stale.reuse=proof
            do {try stale.burn();fatalError("accepted stale proof")} catch {
                precondition(!stale.started && stale.commands.isEmpty)
            }
        }
        stamp=proof.medium
        // An exchange during the final device check must stop before cdrecord.
        let swapped=writer()
        var lookups=0
        swapped.cache=VerificationCache(folder:folder,identify:{_ in
            lookups+=1
            return lookups>=3 ? MediumIdentity(boot:"test",entry:36):proof.medium
        })
        swapped.reuse=proof
        do {try swapped.burn();fatalError("accepted swap")} catch {
            precondition(!swapped.started && swapped.commands.isEmpty && lookups==3)
        }
        let resume=writer();resume.reuse=cache().lookup(d,p)
        try resume.burn()
        precondition(resume.closed && resume.commands.count==1 && resume.commands[0].contains("-tao"))
        precondition(!resume.commands[0].contains("-multi") && cache().lookup(d,p)==nil)
        if p.plan.blocks<100000 {
            let after=writer()
            try after.inspect()
            let verified=writer()
            verified.reuse=cache().lookup(d,p)
            verified.verify=true
            try verified.burn()
            let reads=verified.commands.filter{$0[0].hasPrefix("sectors=")}
            precondition(verified.closed && verified.verified && reads.count==1)
            precondition(reads[0][0].hasPrefix("sectors="+String(p.plan.second)+"-"))
            precondition(verified.commands.contains(["-toc"]))
            // Corrupt and missing receipts, interrupted inspection, single-pass fallback.
            let again=writer();try again.inspect()
            let url=try FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil).first!
            try Data([1]).write(to:url)
            precondition(cache().lookup(d,p)==nil)
            let retry=writer();retry.badSector=true
            do {try retry.inspect();fatalError()} catch {precondition(cache().lookup(d,p)==nil)}
            stamp=nil
            let once=writer()
            try once.burn()
            precondition(once.closed && once.commands.filter{$0[0].hasPrefix("sectors=")}.count==p.plan.tracks.count-1)
            precondition(once.commands.filter{$0.contains("-tao")}.count==1)
        }
        print("OK · comprobación persistente, cambio de disco, sesión 2 sin releer ·",p.plan.method)
    }
    static func main() throws {
        let d=Drive(id:"local",name:"Sim",product:"Fake",target:"test",speeds:[8],free:359847,blank:true)
        for file in CommandLine.arguments.dropFirst() {
            let selection=try Selection(URL(fileURLWithPath:file),progress:{_,_ in}){items in precondition(items.count==1);return items[0]}
            let document=try Document(selection){_,_ in}
            guard let p=document.prepared else {throw Problem(document.advice)}
            if p.plan.saoData {try checkXA(p)}
            if selection.url.lastPathComponent=="Daytona USA (USA).cdi" {
                precondition(p.plan.saoData && p.plan.second==340220 && p.plan.blocks==340524)
            }
            let a=Writer(d,8,p){_,_ in}
            try a.burn()
            precondition(a.closed && a.commands[1].contains("-multi") && !a.commands[2].contains("-multi"))
            precondition(a.commands[1].contains("-sao")==p.plan.saoData)
            let firstSession=try a.waitDisc(false)
            try recoveryFailure(firstSession,p)
            try savedCheck(firstSession,p)
            if !p.plan.audio && !p.plan.saoData && p.plan.blocks>100000 {
                let resumed=Writer(firstSession,8,p){_,_ in}
                resumed.verify=false
                try resumed.burn()
                precondition(resumed.closed && !resumed.verified && resumed.commands.filter{$0.contains("-tao")}.count==1 && !resumed.commands.contains{$0.contains("-multi")})
                print(file,p.plan.second,p.plan.blocks,p.plan.tracks.map{$0.count},p.hashes.map{$0.base64EncodedString()},"OK · lectura, bloqueo y recuperación simulada")
                continue
            }
            if p.plan.saoData {
                precondition(a.verified && a.commands[1].suffix(3).elementsEqual(["-multi","-sao","cuefile=session1.cue"]))
                precondition(a.commands[2].suffix(3).elementsEqual(["-tao","-xa",p.files[1].path]))
                let unsupported=Writer(d,8,p){_,_ in}
                unsupported.noSAO=true
                do {try unsupported.burn();fatalError()} catch {precondition(!unsupported.started && unsupported.commands==[["-atip"]])}
                let mismatch=Writer(d,8,p){_,_ in}
                mismatch.wrong=true
                do {try mismatch.burn();fatalError()} catch {
                    precondition(mismatch.commands.count==2 && !mismatch.closed && error.localizedDescription.contains(String(p.plan.second+2)))
                }
                let open=try a.waitDisc(false)
                let recovery=Writer(open,8,p){_,_ in}
                recovery.verify=false;try recovery.burn()
                precondition(recovery.closed && !recovery.verified && !recovery.commands.contains{$0.contains("-multi")} && recovery.commands.first![0].hasPrefix("sectors="))
                print("OK · SAO, TAO, relectura, recuperación, rechazo sin SAO y bloqueo de LBA +2")
                if p.plan.blocks>100000 {continue}
            }
            for verify in [true,false] {
                for eject in [true,false] {
                    let test=Writer(d,8,p){_,_ in}
                    test.verify=verify;test.eject=eject;test.failMount=true
                    try test.burn()
                    precondition(test.closed && test.verified==verify && test.ejected==eject && test.ejectCount==(eject ? 1 : 0))
                    let writes=test.commands.filter{$0.contains("-tao") || $0.contains("-dao") || $0.contains("-sao")}
                    precondition(writes.count==2 && writes[0].contains("-multi") && !writes[1].contains("-multi"))
                    precondition(test.commands.contains{ $0.contains("-toc") }==verify && test.releases>=2)
                }
            }
            let b=Writer(d,8,p){_,_ in}
            b.wrong=true;b.eject=true
            do {try b.burn();fatalError()} catch {precondition(!b.closed && b.commands.count==2 && b.ejectCount==0)}
            do {
                let absent=Writer(d,8,p){_,_ in}
                absent.verify=false;absent.eject=true;absent.absent=true
                try absent.burn()
                precondition(absent.closed && !absent.verified && absent.ejectCount==0 && !absent.successLine.es.contains("verific") && !absent.successLine.en.contains("verified"))
                let stuck=Writer(d,8,p){_,_ in}
                stuck.verify=false;stuck.eject=true;stuck.failEject=true
                try stuck.burn()
                precondition(stuck.closed && !stuck.ejected && stuck.successLine.es.contains("pendiente") && stuck.successLine.en.contains("pending"))

                let openDisc=try a.waitDisc(false)
                let check=Writer(openDisc,8,p){_,_ in}
                try check.inspect()
                precondition(!check.started && check.commands.count==p.plan.tracks.count-1 && check.commands.allSatisfy{$0[0].hasPrefix("sectors=")})
                let bad=Writer(openDisc,8,p){_,_ in}
                bad.corrupt=true
                do {try bad.burn();fatalError()} catch {precondition(!bad.started && !bad.closed)}
                let resumed=Writer(openDisc,8,p){_,_ in}
                resumed.verify=false;try resumed.burn()
                precondition(resumed.closed && resumed.commands[0][0].hasPrefix("sectors=") && !resumed.commands.contains{$0.contains("-multi")} && resumed.commands.filter{$0.contains("-tao")}.count==1)
            }
            var small=d; small.free=200
            let c=Writer(small,8,p){_,_ in}
            do {try c.burn();fatalError()} catch {precondition(c.commands.isEmpty)}
            print(p.plan.method,"OK · cierre, relectura, discrepancia LBA y capacidad")
        }
    }
}
