import Foundation
import DiskArbitration
import IOKit

// Disk Arbitration asks before mounting a newly detected audio volume.
// Scope the veto to descendants of the selected optical drive, never a disk number.
final class MountGuard {
    private var session:DASession?
    private let queue=DispatchQueue(label:"Spiral.audioMount")
    private var path=""
    static func matches(_ drive:String,_ media:String)->Bool {
        !drive.isEmpty && media.hasPrefix(drive+"/")
    }
    init() {
        guard let s=DASessionCreate(nil) else{return}
        session=s
        DARegisterDiskMountApprovalCallback(s,nil,{disk,ctx in
            guard let ctx=ctx else{return nil}
            let guarder=Unmanaged<MountGuard>.fromOpaque(ctx).takeUnretainedValue()
            guard !guarder.path.isEmpty else{return nil}
            let obj=DADiskCopyIOMedia(disk)
            guard obj != 0 else{return nil}
            defer {IOObjectRelease(obj)}
            var buf=[CChar](repeating:0,count:4096)
            guard IORegistryEntryGetPath(obj,kIOServicePlane,&buf)==KERN_SUCCESS,
                  MountGuard.matches(guarder.path,String(cString:buf)) else{return nil}
            return Unmanaged.passRetained(DADissenterCreate(nil,DAReturn(kDAReturnBusy),"Spiral · sesión de audio" as CFString))
        },Unmanaged.passUnretained(self).toOpaque())
        DASessionSetDispatchQueue(s,queue)
    }
    func protect(_ drive:String) ->Bool {
        queue.sync {path=drive}
        return session != nil
    }
    func clear(){queue.sync {path=""}}
    deinit {if let s=session {DASessionSetDispatchQueue(s,nil)};clear()}
}
