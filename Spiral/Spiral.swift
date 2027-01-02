import SwiftUI
import Combine
import UniformTypeIdentifiers

final class Model:ObservableObject {
    @Published var hover=false
    @Published var showCovers=false
    @Published private(set) var proof:SessionProof?
    @Published private(set) var singlePass=false
    var checked:Bool {proof != nil && proof?.drive==drive?.id}
    var sessionHint:String {
        if checked {return L("Sesión 1 verificada y guardada. Solo falta grabar la segunda.","Session 1 verified and saved. Only session 2 remains.")}
        if singlePass {return L("La unidad no identifica el disco. Se verificará una sola vez antes de grabar.","No disc ID available. Spiral will verify once before writing.")}
        return L("Comprobá la primera sesión sin escribir en el disco.")
    }
    private func updateProof() {
        var saved:SessionProof?
        var combined=false
        if let d=drive,d.resume,let p=prep,problem==nil,!done {
            let cache=VerificationCache.shared
            saved=cache.lookup(d,p)
            combined=(saved==nil && cache.identify(d)==nil)
        }
        if singlePass != combined {singlePass=combined}
        if proof != saved {
            proof=saved
            if saved != nil {
                sampleLine=nil
                log+=L("\nSesión 1 verificada · comprobación guardada para este disco e imagen.\n","\nSession 1 verified · saved check for this disc and image.\n")
            }
        }
    }
    @Published var sampleLine:LocalLine?
    @Published private var recovery=RecoveryGate()
    var blocked:LocalLine? {recovery.reason(drive)}
    private func finishCheck(_ writer:Writer,_ failure:LocalLine?) {
        if let stop=writer.recoveryStop {
            proof=nil;note="";error=""
            recovery.block(writer.d,stop)
        } else {failureLine=failure ?? LocalLine("")}
    }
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
    var problem:String? {guard let d=drive else{return L("Conectá una grabadora de CD.")};return blocked?.current ?? d.issue(prep?.plan,speed:rate)}
    @Published var openingTray=false
    func openTray() {
        guard !busy,!writing,let d=drive,!d.trayOpen else{return}
        busy=true;openingTray=true;proof=nil;sampleLine=nil
        DispatchQueue.global(qos:.userInitiated).async {
            let result=Result{try Tray.perform(id:d.id,product:d.product,occupied:d.occupied)}
            DispatchQueue.main.async {
                if case .success=result {VerificationCache.shared.forget(d)}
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
        if blocked != nil || list.contains(where:{recovery.reason($0) != nil}) {
            recovery.observe(list)
        }
        if drives != list {
            for item in list where item.trayOpen || item.blank || item.empty || item.sessions>=2 {
                VerificationCache.shared.forget(item)
            }
            let old=drive
            drives=list
            if drive==nil {selection=list.first?.id ?? ""}
            if old != drive {sampleLine=nil}
            if done && drive?.blank==true {done=false;note="";error=""}
            if !(drive?.speeds.contains(speed) ?? false) {speed=0}
        }
        updateProof()
    }
    func report(_ label:String,_ f:Double) {
        DispatchQueue.main.async { self.note=label;self.fraction=f }
    }
    func open(_ url:URL,makeCDI:Bool=false) {
        guard !busy else{return}
        proof=nil;singlePass=false;sampleLine=nil;document=nil;saved=nil;busy=true;done=false;error="";note=L("Leyendo imagen");fraction=0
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
    var canSample:Bool {
        !busy && !done && drive?.resume==true && prep?.plan.audio==false && problem==nil
    }
    func chooseSector() {
        refresh()
        guard canSample,let p=prep,let d=drive else{return}
        let maximum=p.plan.tracks[0].count-1
        let dialog=NSAlert()
        dialog.messageText=L("Comparar un sector con la imagen","Compare a sector with the image")
        dialog.informativeText=L("Sector de la sesión 1 (0–\(maximum)). Solo lectura. Para continuar la grabación se exige verificar toda la sesión.","Session 1 sector (0–\(maximum)). Read only. Resuming requires verification of the entire session.")
        let field=NSTextField(frame:NSRect(x:0,y:0,width:260,height:25))
        field.placeholderString="LBA"
        dialog.accessoryView=field
        dialog.window.initialFirstResponder=field
        dialog.addButton(withTitle:L("Comparar","Compare"))
        dialog.addButton(withTitle:L("Cancelar"))
        guard dialog.runModal() == .alertFirstButtonReturn,prep===p,drive==d else{return}
        guard let sector=Int(field.stringValue.trimmingCharacters(in:.whitespacesAndNewlines)),(0...maximum).contains(sector) else {
            failureLine=LocalLine("Ingresá un sector entre 0 y \(maximum).","Enter a sector from 0 to \(maximum).")
            return
        }
        inspect(sector:sector)
    }
    func inspect(sector:Int?=nil) {
        guard !busy else{return}
        refresh()
        guard let d=drive,d.resume,let p=prep,problem==nil else{return}
        proof=nil;sampleLine=nil;saved=nil;busy=true;writing=true;error="";fraction = -1;note=L("Revisando el CD-R sin grabar")
        let w=Writer(d,rate,p,report)
        protect(d,p,w)
        DispatchQueue.global(qos:.userInitiated).async {
            let outcome=Result{
                if let sector=sector {try w.inspectSector(sector)}
                else {try w.inspect()}
            }
            DispatchQueue.main.async {
                self.guardUntil=Date().addingTimeInterval(90)
                self.busy=false;self.writing=false
                self.log+=L("\nRevisión sin escritura\n")+w.log
                switch outcome {
                case .success:
                    self.refresh()
                    if self.drive != d {self.error=L("Cambió el disco durante la comprobación.","The disc changed during verification.")}
                    else if let sector=sector {
                        self.note=L("El sector \(sector) coincide. Falta verificar la sesión 1 completa.","Sector \(sector) matches. Full session 1 verification is still required.")
                        self.sampleLine=LocalLine("El sector \(sector) coincide. Falta verificar la sesión 1 completa.","Sector \(sector) matches. Full session 1 verification is still required.")
                    } else {self.note=L("Sesión 1 comprobada.")}
                case .failure(let e):self.finishCheck(w,LocalLine(error:e))
                }
                self.refresh()
                self.log+=(w.recoveryStop?.current ?? (self.error.isEmpty ? self.note : self.error))+"\n"
            }
        }
    }
    func confirm() {
        guard !busy else{return}
        refresh()
        guard let d=drive,let p=prep,problem==nil,!busy,!done else{return}
        let receipt=proof,combined=singlePass
        if d.resume && receipt==nil && !combined {inspect();return}
        let requestedRate=rate
        let alert=NSAlert()
        alert.alertStyle = .warning
        alert.messageText=d.resume && combined ? L("¿Verificar y grabar la sesión 2?","Verify and burn session 2?") : d.resume ? L("¿Completar solo la sesión 2 a \(rate)×?","Complete only session 2 at \(rate)×?") : L("¿Grabar este CD-R a \(rate)×?","Burn this CD-R at \(rate)×?")
        var intro=""
        if d.resume {
            intro=combined ? L("Se leerá la primera sesión una sola vez. Si coincide, se grabará la segunda automáticamente.","Session 1 will be read once. If it matches, Spiral will automatically burn session 2.") :
                L("Sesión 1 verificada. Se confirmarán el disco, la posición y el espacio sin releer la pista.","Session 1 verified. Spiral will check the disc, position and space without rereading the track.")
            if p.plan.audio {intro+=L(" El audio en silencio puede coincidir entre juegos. Confirmá que elegiste la imagen original."," Silent audio can match other games. Confirm you selected the original image.")}
            intro+="\n\n"
        }
        alert.informativeText=intro+L("\(p.plan.title)\n\(d.name)\n\(p.plan.method) · \(p.plan.blocks) sectores\n\nLa escritura es irreversible. Si se interrumpe, el disco puede quedar inutilizable. No desconectes la unidad ni cierres la tapa.","\(p.plan.title)\n\(d.name)\n\(p.plan.method) · \(p.plan.blocks) sectors\n\nBurning is irreversible. An interruption could ruin the disc. Keep the drive connected and the lid open.")
        if p.plan.saoData && !d.resume {
            alert.informativeText+=L("\n\nLa sesión 1 requiere SAO multisesión. Si la unidad no confirma el sector \(p.plan.second), Spiral se detendrá antes de la sesión 2.","\n\nSession 1 requires multisession SAO. Spiral will stop before session 2 if the drive does not confirm sector \(p.plan.second).")
        }
        alert.addButton(withTitle:L("Cancelar"))
        alert.addButton(withTitle:d.resume && combined ? L("Verificar y grabar","Verify and burn") : d.resume ? L("Grabar sesión 2") : L("Grabar ahora")).hasDestructiveAction=true
        guard alert.runModal() == .alertSecondButtonReturn else{return}
        refresh()
        guard !busy,drive==d,rate==requestedRate,prep===p,problem==nil else {error="Cambió la unidad, el disco o la imagen. Revisá la selección.";return}
        guard !d.resume || (receipt==proof && combined==singlePass) else {
            failureLine=LocalLine("Cambió la verificación del disco. Revisá el estado antes de continuar.","Disc verification changed. Review the status before continuing.")
            return
        }
        proof=nil
        writing=true;busy=true;error="";fraction = -1;note=L("Preparando grabación")
        let w=Writer(d,rate,p,report);w.verify=verify;w.eject=eject;w.reuse=receipt
        protect(d,p,w)
        DispatchQueue.global(qos:.userInitiated).async {
            let failure:LocalLine?
            do {
                try w.burn()
                failure=nil
            } catch {
                let state=w.closed ? "CD-R grabado. Falló la verificación solicitada. " : w.started ? "Escritura interrumpida. Conservá el CD-R. " : "No se inició la escritura. "
                let prefix=d.resume && !w.started ? LocalLine("No se inició la sesión 2. ","Session 2 did not start. ") : LocalLine(state)
                let message=w.recoveryStop ?? (prefix+w.stepLine+LocalLine(" · ")+LocalLine(error:error))
                failure=message
                w.trace(message.current)
            }
            DispatchQueue.main.async {
                self.guardUntil=Date().addingTimeInterval(90)
                if w.closed || (!w.started && !d.resume) {self.releaseMount()}
                self.log+="\n"+w.log+(failure?.current ?? w.success)+"\n"
                self.finishCheck(w,failure)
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
    // Launching another copy from a mounted DMG must not present a second,
    // misleading "No disc" window while the original app owns the drive.
    func applicationWillFinishLaunching(_ notification:Notification) {
        guard let id=Bundle.main.bundleIdentifier else{return}
        let me=NSRunningApplication.current
        if let first=NSRunningApplication.runningApplications(withBundleIdentifier:id).first(where:{
            $0.processIdentifier != me.processIdentifier && !$0.isTerminated &&
            ($0.launchDate ?? .distantPast) < (me.launchDate ?? .distantFuture)
        }) {
            first.activate(options:[.activateAllWindows])
            DispatchQueue.main.async {NSApp.terminate(nil)}
        }
    }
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
struct SectorMenu:View {
    @ObservedObject var m:Model
    let english:Bool
    var body:some View {
        Button(english ? "Compare session 1 sector…" : "Comparar sector de la sesión 1…"){m.chooseSector()}
            .keyboardShortcut("r",modifiers:[.command,.shift]).disabled(!m.canSample)
            Button(english ? "Verify session 1 again…" : "Volver a verificar la sesión 1…"){m.inspect()}
                .disabled(!m.checked || m.busy)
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
            SectorMenu(m:delegate.model,english:english)
        } }
    }
}
