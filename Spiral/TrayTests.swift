import DiscRecording
import Foundation

private final class Mock:TrayDevice {
    var trayID="usb",trayProduct="Optical"
    var trayStatus:[String:Any]=[DRDeviceMediaStateKey:DRDeviceMediaStateNone]
    var opens=0,ejects=0,accepted=true
    func openTray()->Bool {opens+=1;return accepted}
    func ejectMedia()->Bool {ejects+=1;return accepted}
}
@main struct TrayTests {
    static func main() throws {
        let selected=Mock(), other=Mock()
        other.trayID="internal"
        func run(_ occupied:Bool=false,_ expected:TrayFailure?=nil) throws {
            do {
                try Tray.request(id:"usb",product:"Optical",occupied:occupied,devices:[other,selected])
                precondition(expected==nil)
            } catch let e as TrayFailure {precondition(e==expected)}
        }
        try run()
        selected.trayStatus[DRDeviceIsTrayOpenKey]=true
        try run()
        selected.trayStatus[DRDeviceIsTrayOpenKey]=false
        selected.trayStatus[DRDeviceIsBusyKey]=true
        try run(false,.busy)
        selected.trayStatus[DRDeviceIsBusyKey]=false
        selected.trayStatus[DRDeviceMediaStateKey]=DRDeviceMediaStateInTransition
        try run(false,.busy)
        selected.trayStatus[DRDeviceMediaStateKey]=DRDeviceMediaStateMediaPresent
        try run(false,.changed)
        try run(true)
        selected.accepted=false
        try run(true,.ejecting)
        selected.trayStatus[DRDeviceMediaStateKey]=DRDeviceMediaStateNone
        try run(true,.changed)
        try run(false,.opening)
        selected.trayID="gone"
        try run(false,.missing)
        selected.trayID="usb";other.trayID="usb"
        try run(false,.missing)
        precondition(other.opens==0 && other.ejects==0 && selected.opens==2 && selected.ejects==2)
        print("OK · bandeja vacía, expulsión, unidad ocupada, abierta, cambio de disco, errores e identificación")
    }
}
