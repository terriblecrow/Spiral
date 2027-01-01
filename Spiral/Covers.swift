import SwiftUI
import Combine
import UniformTypeIdentifiers

func keyFor(_ value:String)->String {
    value.folding(options:[.diacriticInsensitive,.caseInsensitive],locale:Locale(identifier:"en_US_POSIX"))
        .components(separatedBy:CharacterSet.alphanumerics.inverted).joined()
}
struct DiscEntry:Decodable {
    let title:String,region:String,file:String,variant:String,aliases:[String]
}
struct Artwork:Identifiable {
    let title:String,detail:String,url:URL,search:String
    var id:String {url.absoluteString}
    init(disc:DiscEntry){
        title=disc.title
        detail=disc.region+disc.variant
        url=URL(string:"https://images.launchbox-app.com/")!.appendingPathComponent(disc.file)
        search=keyFor(([title,disc.region,SpiralLanguage.region(disc.region)]+disc.aliases).joined(separator:" "))
    }
    init(box:String) {
        title=box;detail="";search=keyFor(box)
        url=URL(string:"https://raw.githubusercontent.com/libretro-thumbnails/Sega_-_Dreamcast/master/Named_Boxarts/")!.appendingPathComponent(box+".png")
    }
}
final class CoverModel:ObservableObject {
    let jewel=JewelModel()
    @Published var caseMode=false
    var mode:Int {
        get {caseMode ? 2 : (pairMode ? 1:0)}
        set {
            if pairMode != (newValue==1) {pairMode=newValue==1}
            caseMode=newValue==2
            if caseMode {jewel.start(query)}
        }
    }
    @Published var pairMode=false {
        didSet {
            if pairMode {
                singleRound=round;round=true;singleDiameter=diameter
                diameter=120
            } else {
                diameter=singleDiameter
                round=fromDisc || discs || singleRound
            }
        }
    }
    private var singleRound=true
    private var singleDiameter=120.0
    @Published private(set) var pageLabels=[PrintLabel]()
    var pageReady:Bool {pairMode && pageLabels.count==2}
    var alreadyAdded:Bool {pageLabels.contains{$0.id==selectionID}}
    func appendLabel(){
        guard pairMode,pageLabels.count<2,let image=image,!alreadyAdded,!loading else{return}
        pageLabels.append(PrintLabel(id:selectionID,name:selected,image:image,fit:fromDisc,zoom:zoom,hole:hole))
        if pageLabels.count==1 {query="";reset()}
    }
    func removeLabel(_ id:String){
        pageLabels.removeAll{$0.id==id}
    }
    func swapLabels(){if pageLabels.count==2 {pageLabels.swapAt(0,1)}}
    @Published var query="" {didSet {if query != oldValue {reset()}}}
    @Published var discs=true {didSet {if discs != oldValue {reset();round=discs || pairMode}}}
    @Published var selectionID=""
    @Published var zoom=1.0
    @Published var loading=false
    @Published var fromDisc=false
    @Published var selected=""
    @Published var image:NSImage?
    @Published private var statusLine=LocalLine("")
    var status:String {statusLine.current}
    @Published var round=true
    @Published var diameter=120.0
    @Published var hole=22.0
    @Published var folder:URL=FileManager.default.urls(for:.downloadsDirectory,in:.userDomainMask).first!
    @Published var files=[URL]()
    @Published var scanning=false
    @Published var fileNote=LocalLine("")
    private var request:URLSessionDataTask?
    private var token=UUID()
    private static let boxes:[Artwork] = {
        guard let url=Bundle.main.url(forResource:"Dreamcast",withExtension:"txt"),
              let s=try? String(contentsOf:url,encoding:.utf8) else{return []}
        return s.split(separator:"\n").map{Artwork(box:String($0))}
    }()
    private static let labels:[Artwork] = {
        guard let url=Bundle.main.url(forResource:"DiscArt",withExtension:"json"),
              let data=try? Data(contentsOf:url),
              let rows=try? JSONDecoder().decode([DiscEntry].self,from:data) else{return []}
        return rows.map(Artwork.init(disc:))
    }()
    var matches:[Artwork] {
        let index=discs ? Self.labels : Self.boxes
        let q=keyFor(query)
        if q.isEmpty {return index}
        let terms=query.split(whereSeparator:{$0.isWhitespace}).map{keyFor(String($0))}
        return index.filter{item in item.search.contains(q) || terms.allSatisfy{item.search.contains($0)}}
    }
    var local:[URL] {
        let q=keyFor(query)
        return files.filter{q.isEmpty || keyFor($0.lastPathComponent).contains(q)}
    }
    private var previous=""
    func start(_ name:String) {
        if name != previous {
            previous=name
            query=String(name.prefix(while:{$0 != "(" && $0 != "["})).trimmingCharacters(in:.whitespaces)
            reset()
            if caseMode {jewel.start(query)}
        }
    }
    func reset(){
        request?.cancel();token=UUID();statusLine=LocalLine("");image=nil;selected="";selectionID=""
        zoom=1;loading=false;fromDisc=false
    }
    func load(_ item:Artwork) {
        reset()
        selectionID=item.id
        selected=item.title+(item.detail.isEmpty ? "" : " · "+item.detail)
        loading=true;fromDisc=discs
        if discs {round=true}
        statusLine=LocalLine(discs ? "Cargando arte del disco…" : "Cargando tapa de caja…")
        let id=token
        request=URLSession.shared.dataTask(with:URLRequest(url:item.url,timeoutInterval:25)) { [weak self] data,response,error in
            DispatchQueue.main.async {
                guard let self=self,self.token==id else{return}
                self.loading=false
                let code=(response as? HTTPURLResponse)?.statusCode ?? 0
                guard code==200,let data=data,data.count<40_000_000,
                      let rep=NSBitmapImageRep(data:data),rep.pixelsWide>0,rep.pixelsHigh>0 else {
                    let reason=error?.localizedDescription ?? (code==200 ? "Formato o tamaño no admitido." : "HTTP \(code).")
                    self.statusLine=LocalLine("No se pudo cargar la imagen. ")+LocalLine(reason)
                    return
                }
                let art=NSImage(size:NSSize(width:rep.pixelsWide,height:rep.pixelsHigh))
                art.addRepresentation(rep)
                self.image=art
                self.statusLine=LocalLine(self.fromDisc ? "Disco · LaunchBox" : "Caja · Libretro")+LocalLine(" · \(rep.pixelsWide) × \(rep.pixelsHigh) px")
            }
        }
        request?.resume()
    }
    func importImage(){
        let panel=NSOpenPanel();panel.allowedContentTypes=[.png,.jpeg,.tiff,.heic]
        if panel.runModal() == .OK,let url=panel.url,let art=NSImage(contentsOf:url) {
            reset();selectionID=url.resolvingSymlinksInPath().absoluteString;image=art;selected=url.lastPathComponent;statusLine=LocalLine("Imagen local")
        }
    }
    func pickFolder(){
        let panel=NSOpenPanel()
        panel.canChooseFiles=false;panel.canChooseDirectories=true;panel.directoryURL=folder
        if panel.runModal() == .OK,let url=panel.url {folder=url;scan()}
    }
    func scan(){
        guard !scanning else{return}
        scanning=true
        let root=folder
        files=[];fileNote=LocalLine("Buscando archivos…")
        DispatchQueue.global(qos:.userInitiated).async {
            var urls=[URL]()
            var denied=false
            var last=Date()
            let wanted=Set(allowedImages)
            if let iter=FileManager.default.enumerator(at:root,includingPropertiesForKeys:[.isRegularFileKey],options:[.skipsHiddenFiles,.skipsPackageDescendants],errorHandler:{_,_ in denied=true;return true}) {
                for case let u as URL in iter where wanted.contains(u.pathExtension.lowercased()) {
                    if (try? u.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile)==true {
                        urls.append(u)
                        if urls.count==1 || Date().timeIntervalSince(last)>0.6 {
                            last=Date()
                            let partial=urls
                            DispatchQueue.main.async {self.files=partial;self.fileNote=LocalLine("Buscando… \(partial.count) archivos","Searching… \(partial.count) files")}
                        }
                    }
                }
            } else {denied=true}
            let sorted=urls.sorted{$0.lastPathComponent < $1.lastPathComponent}
            let msg=LocalLine(denied ? "Acceso parcial. Elegí una carpeta." : "Seleccioná un archivo para abrirlo.")
            DispatchQueue.main.async {self.files=sorted;self.scanning=false;self.fileNote=msg}
        }
    }
    func saveA4() {
        guard pageReady else{return}
        let page=DiscPage(pageLabels)
        let panel=NSSavePanel()
        panel.allowedContentTypes=[.pdf]
        panel.nameFieldStringValue=L("Spiral - Dos discos A4.pdf")
        guard panel.runModal() == .OK,let url=panel.url else{return}
        do {try page.dataWithPDF(inside:page.bounds).write(to:url,options:.atomic)}
        catch {NSAlert(error:error).runModal()}
    }
    func printArt() {
        if pairMode {
            guard pageReady,let info=NSPrintInfo.shared.copy() as? NSPrintInfo else{return}
            DiscPage.configure(info)
            let job=NSPrintOperation(view:DiscPage(pageLabels),printInfo:info)
            job.jobTitle=L("Spiral · Dos discos A4")
            job.showsPrintPanel=true;job.showsProgressPanel=true
            job.run()
            return
        }
        guard let image=image,let info=NSPrintInfo.shared.copy() as? NSPrintInfo else{return}
        let view=LabelPrintView(image,round ? diameter : 120,round ? hole : 0,fromDisc,round ? zoom : 1)
        info.scalingFactor=1
        info.horizontalPagination = .clip
        info.verticalPagination = .clip
        info.isHorizontallyCentered=true;info.isVerticallyCentered=true
        let job=NSPrintOperation(view:view,printInfo:info)
        job.jobTitle="Spiral · "+(fromDisc ? SpiralLanguage.artwork(selected):selected)
        job.showsPrintPanel=true;job.showsProgressPanel=true
        job.run()
    }
}
final class LabelPrintView:NSView {
    let art:NSImage, holeMM:Double, fit:Bool, zoom:Double
    init(_ image:NSImage,_ mm:Double,_ hole:Double,_ fit:Bool,_ zoom:Double) {
        art=image;holeMM=hole;self.fit=fit;self.zoom=zoom
        let side=mm*72/25.4
        super.init(frame:NSRect(x:0,y:0,width:side,height:side))
    }
    required init?(coder:NSCoder){fatalError()}
    override func draw(_ dirtyRect:NSRect) {
        PrintLabel(id:"",name:"",image:art,fit:fit,zoom:zoom,hole:holeMM).draw(in:bounds)
    }
}
struct CoverSheet:View {
    @ObservedObject var c:CoverModel
    @ObservedObject var m:Model
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Text(L("Juegos y carátulas")).font(.title2.bold())
                Spacer()
                Picker(L("Impresión"),selection:$c.mode) {
                    Text(L("Individual")).tag(0)
                    Text(L("Dos discos · A4")).tag(1)
                    Text(L("Caja · A4")).tag(2)
                }.labelsHidden().pickerStyle(.segmented).frame(width:345)
                Button(L("Cerrar")){m.showCovers=false}.keyboardShortcut(.cancelAction)
            }
            if c.caseMode {JewelPane(j:c.jewel)} else {discPane}
        }.padding(22).frame(width:730,height:585).preferredColorScheme(.light)
    }
    @ViewBuilder var discPane:some View {
            HStack {
                TextField(L("Nombre del juego"),text:$c.query).textFieldStyle(.roundedBorder)
                if !c.pairMode {
                Button(c.folder.lastPathComponent=="Downloads" ? L("Buscar en Descargas") : L("Buscar en ")+c.folder.lastPathComponent){c.scan()}.disabled(c.scanning)
                Button(L("Otra carpeta…")){c.pickFolder()}.disabled(c.scanning)
                }
            }
            HStack(alignment:.top,spacing:20) {
                VStack(alignment:.leading,spacing:8){
                    if c.pairMode {slots}
                    else {
                    Text(L("Archivos locales")).font(.headline)
                    ScrollView {
                        LazyVStack(alignment:.leading,spacing:4) {
                            if c.files.isEmpty || c.local.isEmpty {Text(c.scanning ? L("Buscando…") : c.fileNote.current.isEmpty ? L("Usá Buscar para ubicar el juego en tu Mac.") : L("Sin coincidencias en esta carpeta.")).foregroundStyle(.secondary)}
                            ForEach(c.local,id:\.self){u in
                                Button {m.showCovers=false;m.open(u)} label:{
                                    Label(u.lastPathComponent,systemImage:"folder").lineLimit(2)
                                }.buttonStyle(.link).help(u.path)
                            }
                        }.frame(maxWidth:.infinity,alignment:.leading)
                    }.frame(height:66)
                    if !c.fileNote.current.isEmpty {Text(c.fileNote.current).font(.caption)}
                    }
                    Divider()
                    catalog.disabled(c.pageReady)
                }.frame(maxWidth:.infinity)
                Divider()
                Group {
                    if c.pageReady {proof} else {preview}
                }.frame(width:290)
            }
    }
    var slots:some View {
        VStack(alignment:.leading,spacing:6) {
            HStack {
                Text(L("Hoja A4 · 2 × Ø 120 mm")).font(.headline)
                Spacer()
                Button {c.swapLabels()} label:{Label(L("Invertir"),systemImage:"arrow.up.arrow.down")}
                    .disabled(!c.pageReady).controlSize(.small)
            }
            ForEach(0..<2,id:\.self) {i in
                HStack(spacing:8) {
                    Text("\(i+1)").font(.caption.bold()).foregroundStyle(.secondary)
                    if i<c.pageLabels.count {
                        let disc=c.pageLabels[i]
                        Image(nsImage:disc.image).resizable().aspectRatio(contentMode:disc.fit ? .fit:.fill)
                            .frame(width:34,height:34).scaleEffect(disc.zoom).clipShape(Circle())
                            .overlay(Circle().fill(.white).frame(width:34*disc.hole/120))
                        VStack(alignment:.leading,spacing:1) {
                            Text((disc.fit ? SpiralLanguage.artwork(disc.name):disc.name)).font(.callout.bold()).lineLimit(1).truncationMode(.middle).help((disc.fit ? SpiralLanguage.artwork(disc.name):disc.name))
                            Text(L("Centro \(Int(disc.hole)) mm · Zoom \(Int((disc.zoom*100).rounded())) %","Center \(Int(disc.hole)) mm · Zoom \(Int((disc.zoom*100).rounded()))%")).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {c.removeLabel(disc.id)} label:{Image(systemName:"xmark.circle.fill")}
                            .buttonStyle(.plain).help(L("Quitar de la hoja")).accessibilityLabel(L("Quitar disco \(i+1)","Remove disc \(i+1)"))
                    } else {
                        Image(systemName:"opticaldisc").font(.title2).foregroundStyle(.tertiary).frame(width:34)
                        Text(i==0 ? L("Elegí la primera carátula") : L("Buscá otra carátula")).foregroundStyle(.secondary)
                        Spacer()
                    }
                }.padding(.horizontal,9).frame(height:46).background(.quaternary.opacity(0.55),in:RoundedRectangle(cornerRadius:8))
            }
        }
    }
    var proof:some View {
        VStack(spacing:11) {
            PageProof(labels:c.pageLabels).frame(width:205,height:290).background(Color.white)
                .shadow(color:.black.opacity(0.18),radius:4,y:2)
            Text(L("A4 vertical · 210 × 297 mm")).font(.headline)
            Text(L("Cortá por los círculos punteados. La línea entre los discos debe medir 50 mm."))
                .multilineTextAlignment(.center).font(.callout).foregroundStyle(.secondary)
            Text(L("Imprimí al 100 % sin ajustar a página.")).font(.caption.bold())
            HStack {
                Button(L("Guardar PDF…")){c.saveA4()}
                Button(L("Imprimir A4…")){c.printArt()}.buttonStyle(.borderedProminent)
            }
        }
    }
    var catalog:some View {
        let entries=c.matches
        return VStack(alignment:.leading,spacing:8) {
            Picker(L("Origen de la carátula"),selection:$c.discs) {
                Text(L("Disco original")).tag(true)
                Text(L("Tapa de caja")).tag(false)
            }.pickerStyle(.segmented).labelsHidden()
            Text(c.discs ? L("Elegí el diseño del disco por edición y región.") : L("Elegí una portada de caja de Libretro."))
                .font(.caption).foregroundStyle(.secondary)
            ScrollView {
                LazyVStack(alignment:.leading,spacing:2) {
                    if entries.isEmpty {
                        Text(c.discs ? L("Sin arte de disco para esta búsqueda. Probá con otro título, una tapa de caja o una imagen local.") : L("Sin portadas. Probá con menos palabras o elegí una imagen local."))
                            .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    }
                    ForEach(entries) {entry in
                        Button {c.load(entry)} label:{
                            HStack(spacing:9) {
                                Image(systemName:c.discs ? "opticaldisc" : "photo").foregroundStyle(Color.blue)
                                VStack(alignment:.leading,spacing:3){
                                    Text(entry.title).fontWeight(.medium).multilineTextAlignment(.leading)
                                    if !entry.detail.isEmpty {Text(SpiralLanguage.artwork(entry.detail)).font(.caption).foregroundStyle(.secondary)}
                                }
                                Spacer()
                                if c.selectionID==entry.id {Image(systemName:"checkmark").foregroundStyle(Color.blue)}
                            }.padding(7).background(c.selectionID==entry.id ? Color.blue.opacity(0.12):.clear,in:RoundedRectangle(cornerRadius:6)).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
            }.id(String(c.discs)+c.query)
        }
    }
    var preview:some View {
        VStack(spacing:9) {
            ZStack {
                if let art=c.image {
                    Image(nsImage:art).resizable().aspectRatio(contentMode:c.fromDisc ? .fit:.fill)
                        .frame(width:210,height:210).scaleEffect(c.round ? c.zoom:1)
                        .clipShape(RoundedRectangle(cornerRadius:c.round ? 105:0,style:.circular))
                    if c.round {Circle().fill(.white).frame(width:210*c.hole/c.diameter)}
                } else if c.loading {ProgressView()}
                else {Image(systemName:c.discs ? "opticaldisc":"photo").font(.system(size:84)).foregroundStyle(.tertiary)}
            }.frame(width:210,height:210).shadow(radius:3,y:1)
            Text(c.selected.isEmpty ? L("Vista previa") : (c.fromDisc ? SpiralLanguage.artwork(c.selected):c.selected)).font(.headline).multilineTextAlignment(.center).lineLimit(2)
            Text(c.status.isEmpty ? L("Seleccioná una imagen de la lista.") : c.status).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            if !c.pairMode && !c.fromDisc && (!c.discs || c.image != nil) {
                Picker(L("Formato"),selection:$c.round){Text("CD-R").tag(true);Text(L("Caja · 120 mm")).tag(false)}.labelsHidden().pickerStyle(.segmented)
            }
            if c.round {
                HStack {
                    if c.pairMode {Text("Ø 120 mm").bold();Spacer()}
                    else {Stepper("Ø \(Int(c.diameter)) mm",value:$c.diameter,in:110...120)}
                    Stepper(L("Centro \(Int(c.hole)) mm","Center \(Int(c.hole)) mm"),value:$c.hole,in:15...45)
                }.font(.callout)
                HStack {
                    Text(L("Zoom \(Int((c.zoom*100).rounded())) %","Zoom \(Int((c.zoom*100).rounded()))%")).monospacedDigit()
                    Slider(value:$c.zoom,in:1...1.20,step:0.005).accessibilityLabel(L("Zoom del diseño"))
                    Button {c.zoom=1} label:{Image(systemName:"arrow.counterclockwise")}.help(L("Restablecer zoom"))
                }.font(.caption).disabled(c.image==nil)
            }
            if c.pairMode {
                Text(c.alreadyAdded ? L("Ya está en la hoja. Elegí otra imagen.") : L("A4 a tamaño real con guías de corte.")).font(.caption).foregroundStyle(.secondary)
            } else {Text(L("Imprimí al 100 % sin ajustar a página.")).font(.caption).foregroundStyle(.secondary)}
            HStack {
                Button(L("Imagen local…")){c.importImage()}
                if c.pairMode {
                    Button(c.pageLabels.isEmpty ? L("Agregar disco 1") : L("Agregar disco 2")){c.appendLabel()}
                        .buttonStyle(.borderedProminent).disabled(c.image==nil || c.alreadyAdded)
                } else {Button(L("Imprimir…")){c.printArt()}.buttonStyle(.borderedProminent).disabled(c.image==nil)}
            }
        }
    }
}
