import DiscRecording
import Foundation

// Keep manual ejection independent of the writer's end-of-burn workflow.
protocol TrayDevice {
    var trayID:String { get }
    var trayProduct:String { get }
    var trayStatus:[String:Any] { get }
    func openTray()->Bool
    func ejectMedia()->Bool
}
extension DRDevice:TrayDevice {
    var trayID:String { ioRegistryEntryPath() ?? "" }
    var trayProduct:String {
        (info()?[DRDeviceProductNameKey] as? String ?? "").trimmingCharacters(in:.whitespaces)
    }
    var trayStatus:[String:Any] { status() as? [String:Any] ?? [:] }
}
enum TrayFailure:String,LocalizedError {
    case missing="La unidad seleccionada ya no está disponible. Actualizá la lista de grabadoras."
    case busy="La unidad está ocupada o leyendo el disco. Probá de nuevo en unos segundos."
    case changed="Cambió el disco en la unidad. Revisá el estado y volvé a intentarlo."
    case opening="La unidad no pudo abrir la bandeja. Si tiene un botón físico, usalo para abrirla."
    case ejecting="No se pudo expulsar el disco. Cerrá los archivos en uso y volvé a intentarlo."
    var errorDescription:String? { L(rawValue) }
}
enum Tray {
    static func request(id:String,product:String,occupied:Bool,devices:[TrayDevice]) throws {
        let matches=devices.filter{$0.trayID==id && $0.trayProduct==product}
        guard !id.isEmpty,!product.isEmpty,matches.count==1,let device=matches.first else {throw TrayFailure.missing}
        let status=device.trayStatus
        guard status[DRDeviceIsBusyKey] as? Bool != true else {throw TrayFailure.busy}
        if status[DRDeviceIsTrayOpenKey] as? Bool == true {return}
        let state=status[DRDeviceMediaStateKey] as? String
        if state==DRDeviceMediaStateMediaPresent {
            guard occupied else {throw TrayFailure.changed}
            guard device.ejectMedia() else {throw TrayFailure.ejecting}
        } else if state==DRDeviceMediaStateNone {
            guard !occupied else {throw TrayFailure.changed}
            guard device.openTray() else {throw TrayFailure.opening}
        } else { throw TrayFailure.busy }
    }
    static func perform(id:String,product:String,occupied:Bool)throws {
        try request(id:id,product:product,occupied:occupied,devices:DRDevice.devices().compactMap{$0 as? DRDevice})
    }
}
