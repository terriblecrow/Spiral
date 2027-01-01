import Foundation
@main struct GuardTests {
    static func main(){
        let id="IOService:/usb/Optical@1"
        precondition(MountGuard.matches(id,id+"/Driver/IOCDMedia"))
        precondition(!MountGuard.matches(id,id+"0/Driver/IOCDMedia"))
        precondition(!MountGuard.matches(id,"IOService:/usb/Other/IOCDMedia"))
        precondition(!MountGuard.matches("","/Driver/IOCDMedia"))
        print("OK · alcance del control de montaje")
    }
}
