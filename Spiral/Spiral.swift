import SwiftUI
import Combine
import UniformTypeIdentifiers

final class Model:ObservableObject {
    @Published var hover=false
    @Published var showCovers=false
    @Published var checked:Drive?
    let covers=CoverModel()
    private let mount=MountGuard()
    private var protectedID=""
    private var guardUntil=Date.distantPast
    func search() {
        guard !busy else{return}
        covers.start(document?.source.url.deletingPathExtension().lastPathComponent ?? "")
        showCovers=true
    }
    func releaseMount(){
        protectedID=""
        mount.clear()
    }
    func protect(_ d:Drive,_ p:Prepared,_ w:Writer){
        if p.plan.audio {
            protectedID=d.id
            guardUntil=Date.distantFuture
            let ok=mount.protect(d.id)
            w.trace(ok ? L("Protección de montaje de audio solicitada para la unidad seleccionada.") : L("No se pudo activar el control de montaje de audio."))
        }
    }
    @Published var drives=[Drive](); @Published var selection=""; @Published var speed=0
    @Published var document:Document?
    @Published var verify=UserDefaults.standard.object(forKey:"verifyDisc") as? Bool ?? true {didSet {UserDefaults.standard.set(verify,forKey:"verifyDisc")}}
    @Published var eject=UserDefaults.standard.bool(forKey:"ejectAfter") {didSet {UserDefaults.standard.set(eject,forKey:"ejectAfter")}}
    @Published var saved:URL?
    var prep:Prepared? {document?.prepared}
    @Published var busy=false; @Published var writing=false; @Published var done=false
    @Published var completionLine=LocalLine("")
    @Published var note=""; @Published var fraction=0.0; @Published var failureLine=LocalLine("")
    var error:String {
        get {failureLine.current}
        set {failureLine=LocalLine(newValue)}
    }
     @Published var log=""; @Published var showLog=false
    var drive:Drive? {drives.first{$0.id==selection}}
    var rate:Int {speed==0 ? drive?.speeds.first ?? 0 : speed}
    var problem:String? {guard let d=drive else{return L("Conectá una grabadora de CD.")};return d.issue(prep?.plan,speed:rate)}
    @Published var openingTray=false
    func openTray() {
        guard !busy,!writing,let d=drive,!d.trayOpen else{return}
        busy=true;openingTray=true
        DispatchQueue.global(qos:.userInitiated).async {
            let result=Result{try Tray.perform(id:d.id,product:d.product,occupied:d.occupied)}
            DispatchQueue.main.async {
                self.openingTray=false;self.busy=false;self.refresh()
                if case .failure(let failure)=result {
                    let alert=NSAlert()
                    alert.messageText=L("Revisá la grabadora")
                    alert.informativeText=failure.localizedDescription
                    alert.runModal()
                }
            }
        }
    }
    func refresh() {
        guard !writing,!openingTray else{return}
        let list=Drive.scan()
        if !protectedID.isEmpty {
            if let d=list.first(where:{$0.id==protectedID}) {
                if d.blank || d.trayOpen || d.sessions>=2 || Date()>guardUntil {releaseMount()}
            } else {releaseMount()}
        }
        if drives != list {
            drives=list
            if drive==nil {selection=list.first?.id ?? ""}
            if checked != drive {checked=nil}
            if done && drive?.blank==true {done=false;note="";error=""}
            if !(drive?.speeds.contains(speed) ?? false) {speed=0}
        }
    }
    func report(_ label:String,_ f:Double) {
        DispatchQueue.main.async { self.note=label;self.fraction=f }
    }
    func open(_ url:URL,makeCDI:Bool=false) {
        guard !busy else{return}
        checked=nil;document=nil;saved=nil;busy=true;done=false;error="";note=L("Leyendo imagen");fraction=0
        DispatchQueue.global(qos:.userInitiated).async {
            do {
                let selected=try Selection(url,onlyCUE:makeCDI,progress:self.report) { choices in
                    try DispatchQueue.main.sync {
                        let alert=NSAlert()
                        alert.messageText=L("Elegí una imagen del comprimido")
                        let menu=NSPopUpButton(frame:NSRect(x:0,y:0,width:365,height:28))
                        for (i,file) in choices.enumerated() {menu.addItem(withTitle:"\(i+1) · "+file.deletingLastPathComponent().lastPathComponent+"/"+file.lastPathComponent)}
                        alert.accessoryView=menu;alert.addButton(withTitle:L("Abrir"));alert.addButton(withTitle:L("Cancelar"))
                        guard alert.runModal() == .alertFirstButtonReturn else {throw Problem("Apertura cancelada.")}
                        return choices[menu.indexOfSelectedItem]
                    }
                }
                let p=try Document(selected,self.report)
                DispatchQueue.main.async {self.document=p;self.busy=false
                    if p.prepared==nil {self.log+=L("\n\(url.lastPathComponent) · análisis · \(p.advice)\n","\n\(url.lastPathComponent) · Analysis · \(p.advice)\n")}
                    if let plan=p.prepared?.plan,plan.saoData {
                        self.log+=L("\n\(url.lastPathComponent) · análisis sin escritura\nSesión 1 · SAO · \(plan.tracks[0].count) sectores XA completos.\nSesión 2 · TAO · inicio previsto \(plan.second) · \(plan.tracks[1].count) sectores de datos.\n","\n\(url.lastPathComponent) · Read-only analysis\nSession 1 · SAO · \(plan.tracks[0].count) complete XA sectors.\nSession 2 · TAO · expected start \(plan.second) · \(plan.tracks[1].count) data sectors.\n")
                    }
                    self.note=L("Ensayo completo · Sin escritura");self.refresh()
                    if makeCDI {self.convert()}
                }
            } catch {
                DispatchQueue.main.async {self.busy=false;self.note="";self.failureLine=LocalLine(error:error);self.log+=L("\n\(url.lastPathComponent) · apertura · \(error.localizedDescription)\n","\n\(url.lastPathComponent) · Opening · \(error.localizedDescription)\n")}
            }
        }
    }
    func convert() {
        guard !busy,let doc=document else {return}
        let host=NSApp.windows.first { $0.isVisible && $0.canBecomeMain && !($0 is NSPanel) }
        let destination:NSSavePanel
        if doc.output=="CDI" {
            let panel=NSSavePanel()
            panel.title="CUE + BIN → CDI"
            panel.allowedContentTypes=[UTType(filenameExtension:"cdi") ?? .data]
            panel.canCreateDirectories=true
            panel.nameFieldStringValue=doc.source.url.deletingPathExtension().lastPathComponent+".cdi"
            panel.prompt=L("Crear CDI")
            let size=ByteCountFormatter.string(fromByteCount:Int64(doc.outputSize),countStyle:.file)
            panel.message=L("\(doc.tracks.count) pista(s) · \(size)\n","\(doc.tracks.count) tracks · \(size)\n")+(doc.isGD ? L("GD-ROM de archivo. Conserva las pistas completas y no se puede grabar en CD-R.") : L("Se verificarán todas las pistas. Los archivos originales se conservan."))
            destination=panel
        } else {
            let panel=NSOpenPanel()
            panel.canChooseFiles=false;panel.canChooseDirectories=true;panel.canCreateDirectories=true
            panel.prompt=L("Guardar aquí");panel.message=L("Elegí una carpeta para la copia en CUE + BIN. Se conservará el original.")
            destination=panel
        }
        let finish:(NSApplication.ModalResponse)->Void = { [weak self] response in
            guard let self=self,response == .OK,let dest=destination.url else{return}
            let cdi=doc.output=="CDI"
            self.saveConversion(doc,cdi ? dest.deletingLastPathComponent():dest,cdi ? dest.lastPathComponent:nil)
        }
        if let host=host {
            destination.beginSheetModal(for:host,completionHandler:finish)
        } else {
            destination.begin(completionHandler:finish)
        }
    }
    private func saveConversion(_ doc:Document,_ parent:URL,_ filename:String?) {
        guard !busy,document===doc else{return}
        busy=true;note=L("Preparando conversión");fraction=0;saved=nil;error=""
        DispatchQueue.global(qos:.userInitiated).async {
            do {
                let file=try doc.export(to:parent,filename:filename,self.report)
                DispatchQueue.main.async {self.saved=file;self.busy=false;self.note=L("Conversión verificada")
                    self.log+=L("\n\(doc.source.url.lastPathComponent) → \(file.lastPathComponent) · \(doc.tracks.count) pistas verificadas por SHA-256. Sin escritura en disco óptico.\n","\n\(doc.source.url.lastPathComponent) → \(file.lastPathComponent) · \(doc.tracks.count) tracks verified with SHA-256. Nothing written to the optical disc.\n")
                }
            } catch {DispatchQueue.main.async {self.failureLine=LocalLine(error:error);self.log+=L("\nConversión · ")+self.error+"\n";self.busy=false}}
        }
    }
    func cueToCDI() {
        guard !busy else{return}
        if document?.output=="CDI" {convert();return}
        let panel=NSOpenPanel()
        panel.title="CUE + BIN → CDI"
        panel.allowedContentTypes=allowedImages.filter{$0 != "cdi"}.compactMap{UTType(filenameExtension:$0)}
        panel.canChooseDirectories=true
        panel.canChooseFiles=true
        panel.message=L("Elegí la carpeta del juego, el CUE, un BIN o un comprimido. Elegir la carpeta permite leer todas las pistas que contiene.")
        panel.prompt=L("Continuar")
        if panel.runModal() == .OK,let url=panel.url {open(url,makeCDI:true)}
    }
    func choose() {
        guard !busy else{return}
        let panel=NSOpenPanel()
        panel.allowedContentTypes=allowedImages.compactMap{UTType(filenameExtension:$0)}
        panel.message=L("Elegí un CDI, un CUE, uno de sus BIN o un archivo comprimido.")
        if panel.runModal() == .OK,let url=panel.url {open(url)}
    }
    func inspect() {
        guard !busy else{return}
        refresh()
        guard let d=drive,d.resume,let p=prep,problem==nil else{return}
        checked=nil;saved=nil;busy=true;writing=true;error="";fraction = -1;note=L("Revisando el CD-R sin grabar")
        let w=Writer(d,rate,p,report)
        protect(d,p,w)
        DispatchQueue.global(qos:.userInitiated).async {
            let outcome=Result{try w.inspect()}
            DispatchQueue.main.async {
                self.guardUntil=Date().addingTimeInterval(90)
                self.busy=false;self.writing=false;self.refresh()
                self.log+=L("\nRevisión sin escritura\n")+w.log
                switch outcome {
                case .success:
                    if self.drive==d {self.checked=d;self.note=L("Sesión 1 comprobada.")}
                    else {self.error="Cambió el disco durante la comprobación."}
                case .failure(let e):self.failureLine=LocalLine(error:e)
                }
                self.log+=(self.error.isEmpty ? self.note : self.error)+"\n"
            }
        }
    }
    func confirm() {
        guard !busy else{return}
        refresh()
        guard let d=drive,let p=prep,problem==nil,!busy,!done else{return}
        if d.resume && checked != d {inspect();return}
        let requestedRate=rate
        let alert=NSAlert()
        alert.alertStyle = .warning
        alert.messageText=d.resume ? L("¿Completar solo la sesión 2 a \(rate)×?","Complete only session 2 at \(rate)×?") : L("¿Grabar este CD-R a \(rate)×?","Burn this CD-R at \(rate)×?")
        alert.informativeText=(d.resume ? L("Se volverá a comprobar la sesión 1. Si contiene audio en blanco, puede coincidir con otros juegos. Confirmá que elegiste la imagen original.\n\n") : "")+L("\(p.plan.title)\n\(d.name)\n\(p.plan.method) · \(p.plan.blocks) sectores\n\nLa escritura es irreversible. Si se interrumpe, el disco puede quedar inutilizable. No desconectes la unidad ni cierres la tapa.","\(p.plan.title)\n\(d.name)\n\(p.plan.method) · \(p.plan.blocks) sectors\n\nBurning is irreversible. An interruption could ruin the disc. Keep the drive connected and the lid open.")
        if p.plan.saoData && !d.resume {
            alert.informativeText+=L("\n\nLa sesión 1 requiere SAO multisesión. Si la unidad no confirma el sector \(p.plan.second), Spiral se detendrá antes de la sesión 2.","\n\nSession 1 requires multisession SAO. Spiral will stop before session 2 if the drive does not confirm sector \(p.plan.second).")
        }
        alert.addButton(withTitle:L("Cancelar"))
        alert.addButton(withTitle:d.resume ? L("Grabar sesión 2") : L("Grabar ahora")).hasDestructiveAction=true
        guard alert.runModal() == .alertSecondButtonReturn else{return}
        refresh()
        guard !busy,drive==d,rate==requestedRate,prep===p,problem==nil else {error="Cambió la unidad, el disco o la imagen. Revisá la selección.";return}
        checked=nil
        writing=true;busy=true;error="";fraction = -1;note=L("Preparando grabación")
        let w=Writer(d,rate,p,report);w.verify=verify;w.eject=eject
        protect(d,p,w)
        DispatchQueue.global(qos:.userInitiated).async {
            let failure:LocalLine?
            do {
                try w.burn()
                failure=nil
            } catch {
                let state=w.closed ? "CD-R grabado. Falló la verificación solicitada. " : w.started ? "Escritura interrumpida. Conservá el CD-R. " : "No se inició la escritura. "
                let message=LocalLine(state)+w.stepLine+LocalLine(" · ")+LocalLine(error:error)
                failure=message
                w.trace(message.current)
            }
            DispatchQueue.main.async {
                self.guardUntil=Date().addingTimeInterval(90)
                if w.closed || (!w.started && !d.resume) {self.releaseMount()}
                self.log+="\n"+w.log+(failure?.current ?? w.success)+"\n"
                self.failureLine=failure ?? LocalLine("")
                self.done=w.closed
                self.completionLine=failure==nil ? w.successLine : LocalLine("")
                self.note=self.completionLine.current
                self.writing=false;self.busy=false;self.refresh()
            }
        }
    }
}
final class Delegate:NSObject,NSApplicationDelegate {
    let model=Model()
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply {
        if model.busy {NSSound.beep();return .terminateCancel}
        model.releaseMount();model.document=nil
        return .terminateNow
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {true}
    func application(_ application:NSApplication,open urls:[URL]) {
        if let u=urls.first(where:{allowedImages.contains($0.pathExtension.lowercased())}) {model.open(u)}
    }
}
@main struct SpiralApp:App {
    @AppStorage(SpiralLanguage.key) private var english=false
    @NSApplicationDelegateAdaptor(Delegate.self) var delegate
    var body:some Scene {
        Window("Spiral",id:"spiral") {MainView(m:delegate.model)}
        .windowResizability(.contentSize)
        .commands { CommandGroup(replacing:.newItem) {Button(english ? "Open image…" : "Abrir imagen…"){if !delegate.model.busy {delegate.model.choose()}}.keyboardShortcut("o")
            Button(english ? "Convert CUE + BIN to CDI…" : "Convertir CUE + BIN a CDI…"){delegate.model.cueToCDI()}.keyboardShortcut("c",modifiers:[.command,.shift])
        } }
    }
}
