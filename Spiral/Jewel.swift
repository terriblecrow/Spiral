import SwiftUI
import Combine
import UniformTypeIdentifiers

struct JewelEntry:Decodable,Identifiable {
    let title:String,region:String,aliases:[String]
    let front:[String],back:[String],spine:[String]?
    var id:String {front[0]}
    var name:String {title+" · "+(SpiralLanguage.english ? SpiralLanguage.region(region):region)}
    var key:String {keyFor(([title,region,SpiralLanguage.region(region)]+aliases).joined(separator:" "))}
}

enum JewelPart:String,CaseIterable {
    case front="Tapa",back="Contratapa",left="Lomo izquierdo",right="Lomo derecho"
}
enum SpineMode:String,CaseIterable {
    case automatic="Auto",embedded="Incluidos",separate="Separados"
}

struct JewelArt {
    let front:NSImage,back:NSImage,left:NSImage?,right:NSImage?
    let fold:CGFloat
    var width:CGFloat {138+2*fold}
}

final class JewelPage:NSView {
    let art:JewelArt
    init(_ art:JewelArt){
        self.art=art
        super.init(frame:NSRect(origin:.zero,size:DiscPage.paper))
    }
    required init?(coder:NSCoder){fatalError()}
    override func draw(_ dirtyRect:NSRect) {
        NSGraphicsContext.saveGraphicsState()
        defer {NSGraphicsContext.restoreGraphicsState()}
        NSGraphicsContext.current?.imageInterpolation = .high
        NSColor.white.setFill();bounds.fill()
        let mm=DiscPage.mm
        let front=NSRect(x:mm(45),y:mm(155),width:mm(120),height:mm(120))
        let back=NSRect(x:mm((210-art.width)/2),y:mm(22),width:mm(art.width),height:mm(118))
        let fold=mm(art.fold)
        art.front.draw(in:front)
        if let left=art.left,let right=art.right {
            art.back.draw(in:back.insetBy(dx:fold,dy:0))
            drawSpine(left,in:NSRect(x:back.minX,y:back.minY,width:fold,height:back.height))
            drawSpine(right,in:NSRect(x:back.maxX-fold,y:back.minY,width:fold,height:back.height))
        } else {art.back.draw(in:back)}
        NSColor(white:0.22,alpha:1).setStroke()
        let cuts=NSBezierPath(),folds=NSBezierPath()
        // All marks stay outside the inked rectangles. Score before trimming.
        for frame in [front,back] {
            for sx:CGFloat in [-1,1] {
                let x=sx<0 ? frame.minX:frame.maxX
                for sy:CGFloat in [-1,1] {
                    let y=sy<0 ? frame.minY:frame.maxY
                    cuts.move(to:NSPoint(x:x+sx*mm(1),y:y))
                    cuts.relativeLine(to:NSPoint(x:sx*mm(4),y:0))
                    cuts.move(to:NSPoint(x:x,y:y+sy*mm(1)))
                    cuts.relativeLine(to:NSPoint(x:0,y:sy*mm(4)))
                    if frame==back {
                        folds.move(to:NSPoint(x:x-sx*fold,y:y+sy*mm(1)))
                        folds.relativeLine(to:NSPoint(x:0,y:sy*mm(4)))
                    }
                }
            }
        }
        cuts.lineWidth=0.45;cuts.stroke()
        folds.lineWidth=0.55;folds.setLineDash([2,1.6],count:2,phase:0);folds.stroke()
        DiscPage.calibration(at:147.5)
    }
    private func drawSpine(_ image:NSImage,in rect:NSRect) {
        guard image.size.width>image.size.height else {image.draw(in:rect);return}
        NSGraphicsContext.saveGraphicsState()
        defer {NSGraphicsContext.restoreGraphicsState()}
        let transform=NSAffineTransform()
        transform.translateX(by:rect.minX,yBy:rect.maxY)
        transform.rotate(byDegrees:-90);transform.concat()
        image.draw(in:NSRect(x:0,y:0,width:rect.height,height:rect.width))
    }
}

final class JewelModel:ObservableObject {
    static let catalog:[JewelEntry] = {
        guard let url=Bundle.main.url(forResource:"Jewel",withExtension:"json"),
              let data=try? Data(contentsOf:url),
              let entries=try? JSONDecoder().decode([JewelEntry].self,from:data) else{return []}
        return entries
    }()
    private static let keys=catalog.map(\.key)
    private var lastSeed:String?
    @Published var query="" {didSet{if oldValue != query {reset()}}}
    @Published private(set) var entry:JewelEntry?
    @Published private(set) var images=[JewelPart:NSImage]()
    @Published private(set) var notes=[JewelPart:LocalLine]()
    @Published var mode=SpineMode.automatic
    @Published var swapped=false
    @Published var wider=false
    private var tasks=[JewelPart:URLSessionDataTask]()
    private var tokens=[JewelPart:UUID]()
    func start(_ seed:String){
        if seed != lastSeed {lastSeed=seed;query=seed}
    }
    var matches:[JewelEntry] {
        let q=keyFor(query)
        if q.isEmpty {return Self.catalog}
        let terms=query.split(whereSeparator:{$0.isWhitespace}).map{keyFor(String($0))}
        return zip(Self.catalog,Self.keys).compactMap { item,key in
            key.contains(q) || terms.allSatisfy{key.contains($0)} ? item : nil
        }
    }
    func reset(){
        for task in tasks.values {task.cancel()}
        tokens.removeAll();tasks.removeAll();images.removeAll();notes.removeAll()
        entry=nil;swapped=false;mode = .automatic
    }
    var embedded:Bool {
        if mode != .automatic {return mode == .embedded}
        guard let size=images[.back]?.size else {return false}
        // Midpoint between the ratios for 138 mm and 150 mm, both 118 mm tall.
        return size.width/size.height >= 144/118.0
    }
    var art:JewelArt? {
        guard let front=images[.front],let back=images[.back] else{return nil}
        let left=images[.left],right=images[.right] ?? (notes[.right]==nil ? left:nil)
        if !embedded && (left==nil || right==nil) {return nil}
        return JewelArt(front:front,back:back,left:embedded ? nil:(swapped ? right:left),
                        right:embedded ? nil:(swapped ? left:right),fold:wider ? 6.5:6)
    }
    var explanation:String {
        if images[.back]==nil {return L("Elegí una edición o cargá tus escaneos.")}
        if embedded {return L("Se usa la contratapa completa. Revisá que incluya ambos lomos.")}
        if images[.left]==nil {return L("Falta el lomo. Cargá uno o elegí Incluidos si ya se ve en la contratapa.")}
        if notes[.right]==nil {return L("Se repite el mismo lomo a ambos lados.")}
        return L("Revisá el orden de los dos lomos en la vista previa.")
    }
    func options(_ part:JewelPart)->[String] {
        guard let entry=entry else{return []}
        switch part {
        case .front:return entry.front
        case .back:return entry.back
        case .left,.right:return entry.spine ?? []
        }
    }
    func select(_ item:JewelEntry) {
        reset();entry=item
        for part in JewelPart.allCases {
            let files=options(part),i=part == .right ? 1:0
            if i<files.count {load(part,files[i])}
        }
    }
    func clear(_ part:JewelPart){
        tokens[part]=nil;tasks.removeValue(forKey:part)?.cancel()
        images[part]=nil;notes[part]=nil
        if part == .left || part == .right {swapped=false}
    }
    func load(_ part:JewelPart,_ file:String) {
        clear(part)
        let id=UUID()
        tokens[part]=id;notes[part]=LocalLine("Descargando…")
        let url=URL(string:"https://images.launchbox-app.com/")!.appendingPathComponent(file)
        let task=URLSession.shared.dataTask(with:URLRequest(url:url,timeoutInterval:35)){ [weak self] data,response,error in
            let code=(response as? HTTPURLResponse)?.statusCode ?? 0
            let rep=code==200 ? data.flatMap{$0.count<=40_000_000 ? NSBitmapImageRep(data:$0):nil}:nil
            DispatchQueue.main.async {
                guard let self=self,self.tokens[part]==id else{return}
                self.tasks[part]=nil
                guard let rep=rep,rep.pixelsWide>0,rep.pixelsHigh>0 else {
                    self.notes[part]=error.map{LocalLine($0.localizedDescription)} ?? (code==200 ? LocalLine("Imagen inválida") : LocalLine("Error HTTP \(code)","HTTP error \(code)"))
                    return
                }
                let image=NSImage(size:NSSize(width:rep.pixelsWide,height:rep.pixelsHigh))
                image.addRepresentation(rep);self.images[part]=image
                self.notes[part]=LocalLine("\(rep.pixelsWide) × \(rep.pixelsHigh) px")
            }
        }
        tasks[part]=task;task.resume()
    }
    func chooseLocal(_ part:JewelPart){
        let panel=NSOpenPanel();panel.allowedContentTypes=[.png,.jpeg,.tiff,.heic]
        panel.title=L(part.rawValue)
        guard panel.runModal() == .OK,let url=panel.url else{return}
        guard let image=NSImage(contentsOf:url),image.isValid else {NSAlert(error:CocoaError(.fileReadCorruptFile)).runModal();return}
        clear(part);images[part]=image;notes[part]=LocalLine(url.lastPathComponent,url.lastPathComponent)
        if part == .left || part == .right {mode = .separate}
    }
    func save(){
        guard let art=art else{return}
        let panel=NSSavePanel();panel.allowedContentTypes=[.pdf]
        panel.nameFieldStringValue=L("Spiral - Caja A4.pdf")
        guard panel.runModal() == .OK,let url=panel.url else{return}
        let page=JewelPage(art)
        do {try page.dataWithPDF(inside:page.bounds).write(to:url,options:.atomic)}
        catch {NSAlert(error:error).runModal()}
    }
    func printSheet(){
        guard let art=art,let info=NSPrintInfo.shared.copy() as? NSPrintInfo else{return}
        DiscPage.configure(info)
        let job=NSPrintOperation(view:JewelPage(art),printInfo:info)
        job.jobTitle=L("Spiral · Caja A4")
        job.showsPrintPanel=true;job.showsProgressPanel=true
        job.run()
    }
}

struct JewelPane:View {
    @ObservedObject var j:JewelModel
    var body:some View {
        TextField(L("Nombre del juego"),text:$j.query).textFieldStyle(.roundedBorder)
        HStack(alignment:.top,spacing:18) {
            VStack(alignment:.leading,spacing:8) {
                HStack {
                    Text(L("Caja de CD · LaunchBox")).font(.headline)
                    Spacer()
                    Button(L("Limpiar")){j.reset()}.controlSize(.small)
                }
                results
                Divider()
                HStack {
                    Text(L("Lomos")).font(.headline)
                    Picker(L("Lomos"),selection:$j.mode) {
                        ForEach(SpineMode.allCases,id:\.self){m in Text(L(m.rawValue)).tag(m)}
                    }.labelsHidden().pickerStyle(.segmented)
                }
                ForEach(JewelPart.allCases,id:\.self){p in row(p)}
                HStack {
                    Picker(L("Ancho de lomo"),selection:$j.wider) {
                        Text("6 mm").tag(false)
                        Text(L("6,5 mm")).tag(true)
                    }.pickerStyle(.menu).fixedSize()
                    Spacer()
                    Button(L("Invertir lomos")){j.swapped.toggle()}.disabled(j.embedded || j.images[.right]==nil || j.images[.left]==nil)
                }.controlSize(.small)
                Text(j.explanation).font(.caption).foregroundStyle(.secondary).frame(height:30,alignment:.topLeading)
            }.frame(maxWidth:.infinity)
            Divider()
            VStack(spacing:9) {
                Group {
                    if let art=j.art {PageProof(page:JewelPage(art))}
                    else {
                        VStack(spacing:14) {
                            placeholder(.front,115,115)
                            placeholder(.back,144,113)
                        }
                    }
                }.frame(width:202,height:286).background(.white).shadow(color:.black.opacity(0.17),radius:4,y:2)
                Text(L("Tapa 120 × 120 · Dorso \(j.wider ? 151:150) × 118 mm","Front 120 × 120 · Back \(j.wider ? 151:150) × 118 mm")).font(.callout.bold())
                Text(L("Marcá los pliegues por las líneas punteadas antes de cortar por las guías continuas.")).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
                Text(L("A4 al 100 % · La línea debe medir 50 mm.")).font(.caption.bold())
                HStack {
                    Button(L("Guardar PDF…")){j.save()}
                    Button(L("Imprimir A4…")){j.printSheet()}.buttonStyle(.borderedProminent)
                }.disabled(j.art==nil)
            }.frame(width:284)
        }
    }
    func placeholder(_ part:JewelPart,_ w:CGFloat,_ h:CGFloat)->some View {
        ZStack {
            if let image=j.images[part] {
                Image(nsImage:image).resizable().scaledToFit()
            } else {
                Rectangle().fill(Color.blue.opacity(0.04))
                Text(L(part.rawValue)).foregroundStyle(.secondary)
            }
        }.frame(width:w,height:h).overlay(Rectangle().strokeBorder(.gray.opacity(0.4),style:StrokeStyle(lineWidth:1,dash:[3,3])))
    }
    var results:some View {
        let entries=j.matches
        return ScrollView {
            LazyVStack(alignment:.leading,spacing:2) {
                if entries.isEmpty {
                    Text(L("Sin coincidencias con tapa y contratapa. Probá con menos palabras o cargá tus imágenes.")).foregroundStyle(.secondary)
                }
                ForEach(entries) {item in
                    Button {j.select(item)} label:{
                        HStack(spacing:7) {
                            Image(systemName:"square.stack").foregroundStyle(.blue)
                            Text(item.title).lineLimit(1).help(item.name)
                            Spacer()
                            Text(SpiralLanguage.artwork(item.region)).font(.caption).foregroundStyle(.secondary)
                            if j.entry?.id==item.id {Image(systemName:"checkmark").foregroundStyle(.blue)}
                        }.padding(6).background(j.entry?.id==item.id ? Color.blue.opacity(0.12):.clear,in:RoundedRectangle(cornerRadius:6)).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
        }.id(j.query).frame(minHeight:65,maxHeight:.infinity)
    }
    func row(_ part:JewelPart)->some View {
        let spine=part == .left || part == .right
        let note=j.notes[part]?.current ?? (part == .right ? L("Repetir izquierdo"):L("Sin imagen"))
        let files=j.options(part)
        return HStack(spacing:7) {
            if let image=j.images[part] {
                Image(nsImage:image).resizable().scaledToFit().frame(width:26,height:28)
            } else {Image(systemName:"photo").foregroundStyle(.secondary).frame(width:26,height:28)}
            Text(L(part.rawValue)).font(.callout).frame(width:103,alignment:.leading)
            Text(spine && j.embedded ? L("En contratapa"):note).font(.caption).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary).help(note)
            Spacer(minLength:0)
            Menu(L("Elegir")) {
                Button(L("Imagen local…")){j.chooseLocal(part)}
                ForEach(Array(files.enumerated()),id:\.offset){i,file in
                    Button(files.count==1 ? L("Recargar original"):"Original \(i+1)"){
                        if spine {j.mode = .separate}
                        j.load(part,file)
                    }
                }
                if part == .right {Button(L("Repetir lomo izquierdo")){j.clear(.right)}}
            }.controlSize(.small).fixedSize().accessibilityLabel(L("Elegir ")+L(part.rawValue).lowercased())
        }.padding(.horizontal,7).frame(height:34).background(.quaternary.opacity(0.5),in:RoundedRectangle(cornerRadius:6))
    }
}
