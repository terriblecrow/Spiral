import SwiftUI
import Combine
import UniformTypeIdentifiers

private let ink=Color(red:0.09,green:0.16,blue:0.28)
private let ocean=Color(red:0.09,green:0.31,blue:0.65)
private let slate=Color(red:0.28,green:0.36,blue:0.47)
private let scarlet=Color(red:0.88,green:0.065,blue:0.055)
private let silver=Color(red:0.84,green:0.87,blue:0.91)
private let ice=Color(red:0.945,green:0.96,blue:0.98)
private let green=Color(red:0.02,green:0.41,blue:0.29)
private let selfBootURL=URL(string:"https://archive.org/download/DreamcastSelfBoot")!

private struct SpiralMark:View {
    let width:CGFloat
    var body:some View {
        Path(swirl(CGRect(x:0,y:0,width:width,height:width*0.885)))
            .stroke(scarlet,style:StrokeStyle(lineWidth:width*0.071,lineCap:.round))
            .frame(width:width,height:width*0.885).accessibilityHidden(true)
    }
}

private struct ClassicButton:ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    var primary=false
    func makeBody(configuration:Configuration)->some View {
        let p=configuration.isPressed
        let colors:[Color]=primary && enabled ? [Color(red:1,green:0.43,blue:0.25),scarlet] : [.white,ice,silver]
        return configuration.label
            .font(.system(size:primary ? 14 : 13,weight:.semibold))
            .foregroundStyle(primary && enabled ? Color.white : (enabled ? ocean : slate.opacity(0.68)))
            .padding(.horizontal,primary ? 19:12).frame(height:primary ? 38:30)
            .background(LinearGradient(colors:colors,startPoint:p ? .bottom:.top,endPoint:p ? .top:.bottom),in:RoundedRectangle(cornerRadius:7))
            .overlay(RoundedRectangle(cornerRadius:7).stroke(primary && enabled ? scarlet : slate.opacity(0.45)))
            .shadow(color:ink.opacity(p ? 0:0.13),radius:1,y:1)
            .contentShape(Rectangle()).offset(y:p ? 1:0)
    }
}

// Reflective disc with a printed label ring and a transparent hub.
private struct CompactDisc:View {
    var body:some View {
        ZStack {
            Circle().fill(AngularGradient(colors:[silver,.white,.cyan.opacity(0.55),.indigo.opacity(0.42),.white,silver,.white,.yellow.opacity(0.45),.pink.opacity(0.48),.purple.opacity(0.48),.white,silver],center:.center))
            Circle().stroke(.white,lineWidth:2)
            ForEach(0..<7,id:\.self){i in Circle().stroke(ink.opacity(0.14),lineWidth:0.6).padding(CGFloat(i)*1.4+3)}
            Circle().fill(LinearGradient(colors:[.white,ice,silver],startPoint:.topLeading,endPoint:.bottomTrailing)).padding(13)
            Circle().stroke(ocean.opacity(0.8),lineWidth:1.2).padding(13)
            SpiralMark(width:20).offset(y:-27)
            Text("Dreamcast").font(.system(size:9,weight:.medium,design:.serif)).foregroundStyle(ink).offset(y:24)
            Circle().fill(silver).overlay(Circle().stroke(.white,lineWidth:2)).frame(width:33,height:33)
            Circle().fill(ice).overlay(Circle().stroke(slate.opacity(0.6))).frame(width:16,height:16)
        }.frame(width:116,height:116).rotationEffect(.degrees(-14))
        .shadow(color:ink.opacity(0.24),radius:4,x:2,y:4).accessibilityHidden(true)
    }
}

// A tiny monochrome VMU in the status bar.
private struct MemoryUnit:View {
    var warning:Bool
    var body:some View {
        Canvas {c,_ in
            let face=warning ? ["00100","00100","00100","00000","00100"] : ["01010","01010","00000","10001","01110"]
            c.fill(Path(roundedRect:CGRect(x:2,y:1,width:30,height:37),cornerRadius:5),with:.color(.white))
            c.stroke(Path(roundedRect:CGRect(x:2,y:1,width:30,height:37),cornerRadius:5),with:.color(slate))
            c.fill(Path(CGRect(x:5,y:5,width:24,height:16)),with:.color(Color(red:0.71,green:0.79,blue:0.71)))
            for (i,row) in face.enumerated() {
                for (j,bit) in row.enumerated() where bit=="1" {
                    c.fill(Path(CGRect(x:12+2*j,y:8+2*i,width:2,height:2)),with:.color(ink))
                }
            }
            for rect in [CGRect(x:7,y:28,width:8,height:2),CGRect(x:10,y:25,width:2,height:8)] {
                c.fill(Path(rect),with:.color(slate))
            }
            for x in [19,24] {c.fill(Path(ellipseIn:CGRect(x:x,y:x==19 ? 29:25,width:4,height:4)),with:.color(ocean))}
        }.frame(width:34,height:40).accessibilityHidden(true)
    }
}

private struct SectionBand:View {
    let title:String
    var tag:String
    var body:some View {
        HStack(spacing:9) {
            ForEach(0..<3,id:\.self) {i in
                Rectangle().fill(.white.opacity(1-Double(i)*0.25)).frame(width:4,height:13).rotationEffect(.degrees(22)).padding(.trailing,-6)
            }
            Text(title).font(.system(size:14,weight:.bold)).padding(.leading,6)
            Spacer()
            Text(tag).font(.system(size:10,weight:.bold,design:.monospaced)).tracking(1.25)
        }.padding(.horizontal,17).frame(height:29).foregroundStyle(.white)
        .background(LinearGradient(colors:[ink,ocean,Color(red:0.11,green:0.39,blue:0.71)],startPoint:.leading,endPoint:.trailing))
    }
}

private struct CrowCredit:View {
    @Binding var english:Bool
    let busy:Bool
    private static let site=URL(string:"https://terriblecrow.com")!
    private static let icon=Bundle.main.url(forResource:"TerribleCrow",withExtension:"svg")
        .flatMap { NSImage(contentsOf:$0) }

    var body:some View {
        HStack(spacing:12) {
            Color.clear.frame(width:98,height:1)
            Rectangle().fill(silver).frame(height:1)
            Link(destination:Self.site) {
                HStack(spacing:5) {
                    if let icon=Self.icon {
                        Image(nsImage:icon).renderingMode(.original).resizable()
                            .frame(width:18,height:18).padding(.trailing,2)
                    }
                    // Mirrored copyright gives a copyleft mark even on fonts without U+1F12F.
                    Text("©").font(.system(size:15,weight:.medium))
                        .scaleEffect(x:-1,y:1)
                    Text("Copyleft").foregroundStyle(slate)
                    Text(verbatim:"terriblecrow.com").fontWeight(.semibold)
                    Image(systemName:"arrow.up.right").font(.system(size:9,weight:.bold))
                }.font(.system(size:11)).foregroundStyle(ocean)
                 .frame(height:26).contentShape(Rectangle())
            }.buttonStyle(.plain).fixedSize()
             .accessibilityLabel("Copyleft terriblecrow.com")
             .help(L("Abrir en el navegador · ")+Self.site.absoluteString)
            Rectangle().fill(silver).frame(height:1)
            Button { english.toggle() } label: {
                Label(english ? "Español" : "English",systemImage:"globe")
                    .font(.system(size:12,weight:.semibold)).foregroundStyle(ocean)
                    .frame(width:98,height:24)
                    .background(.white.opacity(0.8),in:Capsule())
                    .overlay(Capsule().stroke(ocean.opacity(0.4)))
                    .contentShape(Capsule())
            }.buttonStyle(.plain).disabled(busy)
             .help(english ? "Switch to Spanish" : "Cambiar a inglés")
        }.padding(.horizontal,24).padding(.bottom,7)
    }
}

struct MainView:View {
    @ObservedObject var m:Model
    @AppStorage(SpiralLanguage.key) private var english=false
    let clock=Timer.publish(every:3,on:.main,in:.common).autoconnect()
    var body:some View {
        VStack(spacing:0) {
            header
            SectionBand(title:L("2   Abrí la imagen del juego"),tag:m.document?.source.url.pathExtension.uppercased() ?? "CDI  /  CUE + BIN")
            imageArea
            SectionBand(title:L("3   Revisá la grabadora y el disco"),tag:"CD-R")
            hardware
            SectionBand(title:m.blocked != nil ? L("4   Revisá el CD-R","4   Check the CD-R") : m.checked ? L("4   Completá la sesión 2","4   Complete session 2") : m.singlePass ? L("4   Verificá y continuá","4   Verify and resume") : m.drive?.resume==true ? L("4   Verificá la sesión 1 antes de continuar") : L("4   Grabá el disco"),tag:m.drive?.resume==true ? L("RECUPERACIÓN") : "SPIRAL  0.5.9")
            footer
            CrowCredit(english:$english,busy:m.busy)
        }.frame(width:714).background(ice).foregroundStyle(ink).tint(ocean).preferredColorScheme(.light)
        .environment(\.locale,Locale(identifier:english ? "en_US":"es_AR"))
        .onAppear{m.refresh()}.onReceive(clock){_ in m.refresh()}.onChange(of:m.selection){_,_ in m.refresh()}
        .sheet(isPresented:$m.showCovers){CoverSheet(c:m.covers,m:m)}
        .sheet(isPresented:$m.showLog) {VStack(alignment:.trailing){
            ScrollView {Text(m.log).font(.system(size:11,design:.monospaced)).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)}
            HStack {
                Button(L("Copiar registro")){NSPasteboard.general.clearContents();NSPasteboard.general.setString(m.log,forType:.string)}
                Spacer()
                Button(L("Cerrar")){m.showLog=false}.keyboardShortcut(.defaultAction)
            }
        }.padding().frame(width:620,height:430)}
        .onDrop(of:[UTType.fileURL],isTargeted:$m.hover){items in
            guard !m.busy,let item=items.first else{return false}
            _=item.loadObject(ofClass:URL.self){item,_ in
                if let u=item,u.hasDirectoryPath || allowedImages.contains(u.pathExtension.lowercased()) {DispatchQueue.main.async{m.open(u)}}
            }
            return true
        }
    }
    var header:some View {
        HStack(spacing:12) {
            SpiralMark(width:48)
            Text("Spiral").font(.custom("Baskerville",size:42)).tracking(-1.25)
            Divider().frame(height:32).padding(.horizontal,4)
            VStack(alignment:.leading,spacing:3) {
                Text("DREAMCAST").tracking(2.1)
                Text(english ? "CD-R UTILITY":"UTILIDAD CD-R").tracking(1.1).foregroundStyle(slate)
            }.font(.system(size:11,weight:.bold,design:.monospaced))
            Spacer()
            VStack(alignment:.trailing,spacing:2){
                Text(L("1   Descargá el juego")).font(.headline)
                Text(L("desde Archive.org")).font(.callout).foregroundStyle(slate)
            }
            Image(systemName:"arrow.right").foregroundStyle(scarlet).font(.headline)
            Link(destination:selfBootURL) {
                HStack(spacing:6) {
                    Image(systemName:"globe")
                    Text("SelfBoot")
                    Image(systemName:"arrow.up.right").font(.caption.bold())
                }
            }.accessibilityLabel("Dreamcast SelfBoot").buttonStyle(ClassicButton()).help(L("Abrir en el navegador · ")+selfBootURL.absoluteString)
        }.padding(.horizontal,24).frame(height:69)
        .background(LinearGradient(colors:[.white,ice,silver],startPoint:.top,endPoint:.bottom))
    }

    var imageArea:some View {
        let p=m.prep?.plan
        let source=m.document?.source.url
        let title=p?.title ?? source?.lastPathComponent ?? L("Arrastrá una imagen acá")
        return HStack(spacing:22) {
            VStack(spacing:12) {
                CompactDisc().scaleEffect(0.83).frame(height:101)
                Button {m.search()} label:{Label(L("Buscar y carátulas"),systemImage:"magnifyingglass")}
                    .buttonStyle(ClassicButton()).disabled(m.busy).keyboardShortcut("f")
            }
            VStack(alignment:.leading,spacing:7) {
                Text(m.hover ? L("Soltá el archivo para abrirlo") : title)
                    .font(.system(size:20,weight:.semibold)).lineLimit(2).truncationMode(.middle).help(source?.path ?? L("Abrir con ⌘O"))
                if let p=p {
                    Text(p.source.lastPathComponent).lineLimit(1).truncationMode(.middle).foregroundStyle(slate).help(p.source.path)
                    Text(L("\(p.method)  ·  \(p.tracks.count) pistas  ·  \(p.blocks) sectores  ·  LBA \(p.second)","\(p.method)  ·  \(p.tracks.count) tracks  ·  \(p.blocks) sectors  ·  LBA \(p.second)"))
                        .font(.system(size:12,weight:.medium,design:.monospaced)).foregroundStyle(ocean).lineLimit(1).minimumScaleFactor(0.82)
                } else if let d=m.document {
                    Text(L("\(d.tracks.count) pista(s) · Solo conversión","\(d.tracks.count) tracks · Conversion only")).foregroundStyle(slate)
                } else {
                    Text(L("CDI, CUE con sus BIN o un archivo comprimido")).foregroundStyle(slate)
                    Text("ZIP  ·  7Z  ·  RAR  ·  TAR").font(.caption.monospaced().bold()).foregroundStyle(ocean)
                }
                HStack(spacing:12) {
                    Button {m.choose()} label:{Label(m.document==nil ? L("Abrir imagen…") : L("Cambiar…"),systemImage:"folder")}
                    Button {m.cueToCDI()} label:{Label("CUE + BIN → CDI…",systemImage:"square.and.arrow.down")}
                        .help(L("Convertir todas las pistas a CDI sin grabar · ⇧⌘C"))
                    if m.document?.output=="CUE + BIN" {
                        Button {m.convert()} label:{Text("CDI → CUE + BIN…")}
                    }
                }.buttonStyle(ClassicButton()).disabled(m.busy).padding(.top,5)
                if let d=m.document {
                    Text(d.advice).foregroundStyle(slate).font(.callout).fixedSize(horizontal:false,vertical:true)
                }
            }.frame(maxWidth:.infinity,alignment:.leading)
        }.padding(.horizontal,20).padding(.vertical,11).frame(minHeight:166)
        .background(m.hover ? Color.blue.opacity(0.09) : Color.white)
        .overlay(Rectangle().strokeBorder(ocean.opacity(m.hover ? 1:0),style:StrokeStyle(lineWidth:3,dash:[6,4])))
    }
    var mediaLabel:String {
        guard let d=m.drive else {return L("Sin unidad")}
        if d.trayOpen {return L("Bandeja abierta")}
        if d.resume {return d.next<0 ? L("Sesión 1 · esperando LBA") : L("Sesión 1 grabada · LBA \(d.next)","Session 1 written · LBA \(d.next)")}
        if d.blank {return L("CD-R virgen · \(d.free) sectores","Blank CD-R · \(d.free) sectors")}
        if d.isCD {return L("CD-R grabado")}
        return d.occupied ? L("Disco sin soporte de escritura") : L("Sin disco")
    }

    var hardware:some View {
        VStack(spacing:13) {
            HStack(spacing:10) {
                Label(L("Unidad"),systemImage:"externaldrive").frame(width:87,alignment:.leading)
                if m.drives.isEmpty { Text(L("Sin detectar")).foregroundStyle(slate);Spacer() }
                else {
                    Picker(L("Grabadora"),selection:$m.selection){ForEach(m.drives){d in Text(d.name).tag(d.id)}}
                        .labelsHidden().frame(maxWidth:.infinity).onChange(of:m.selection){_,_ in m.speed=0}
                }
                Button {m.refresh()} label:{Image(systemName:"arrow.clockwise")}.help(L("Buscar unidades")).accessibilityLabel(L("Buscar unidades"))
                Button {m.openTray()} label:{
                    Label(m.drive?.occupied == true ? L("Expulsar disco") : L("Abrir bandeja"),systemImage:"eject.fill")
                }.help(L("Abrir la bandeja de la unidad seleccionada. Si hay un disco, se expulsará."))
                .disabled(m.drive==nil || m.drive?.trayOpen==true)
            }.buttonStyle(ClassicButton())
            HStack(spacing:10) {
                Label(L("Disco"),systemImage:"opticaldisc").frame(width:87,alignment:.leading)
                Text(mediaLabel).foregroundStyle(m.drive?.blank==true ? green : slate).lineLimit(1).minimumScaleFactor(0.85)
                Spacer()
                Text(L("Velocidad"))
                Picker(L("Velocidad"),selection:$m.speed){
                    Text(m.drive?.speeds.first.map{L("Automática · \($0)×","Auto · \($0)×")} ?? L("Automática")).tag(0)
                    ForEach(m.drive?.speeds ?? [],id:\.self){r in Text("\(r)×").tag(r)}
                }.labelsHidden().frame(width:159).disabled(m.drive?.speeds.isEmpty != false)
                .help(L("Automática usa la velocidad más baja que ofrecen la unidad y el disco."))
            }
            Divider()
            HStack {
                Toggle(m.drive?.resume==true ? L("Verificar sesión 2 al terminar","Verify session 2 after burning") : L("Verificar datos al terminar"),isOn:$m.verify)
                    .help(m.drive?.resume==true ? L("Comprueba el índice final y los datos recién grabados de la sesión 2.","Check the final table of contents and the newly written session 2 data.") : L("Relee las pistas de datos grabadas y comprueba su integridad."))
                Spacer()
                Toggle(L("Expulsar al finalizar"),isOn:$m.eject).help(L("Solo expulsa al completar la grabación y la verificación elegida."))
            }.toggleStyle(.checkbox)
        }.padding(.horizontal,24).padding(.vertical,17).disabled(m.busy)
    }
    var footer:some View {
        HStack(spacing:14) {
            MemoryUnit(warning:m.blocked != nil || !m.error.isEmpty)
            VStack(alignment:.leading,spacing:5) {
                if m.openingTray {Text(L("Abriendo la bandeja…"))}
                else if m.busy {
                    if m.fraction>=0 {ProgressView(value:min(1,m.fraction)).tint(ocean)}
                    Text(m.note).font(.callout).lineLimit(2).truncationMode(.middle)
                } else if let stop=m.blocked {
                    Text(stop.current).font(.callout).foregroundStyle(Color(red:0.65,green:0.09,blue:0.02)).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
                } else if !m.error.isEmpty {
                    ScrollView {Text(m.error).foregroundStyle(Color(red:0.65,green:0.09,blue:0.02)).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)}.frame(height:46)
                }
                
                else if let u=m.saved {Button(L("Conversión lista · Mostrar en Finder")){NSWorkspace.shared.activateFileViewerSelecting([u])}.buttonStyle(.link)}
                else if m.done {Text(m.completionLine.current).foregroundStyle(green)}
                else if m.document != nil && m.prep==nil {Text(m.document?.isGD==true ? L("GD-ROM · Solo conversión de archivo.") : L("Disponible para convertir.")).foregroundStyle(ink)}
                else if let e=m.problem {Text(e)}
                else if m.drive?.resume==true,let sample=m.sampleLine {Text(sample.current)}
                else if m.drive?.resume==true {Text(m.sessionHint)}
                else {Text(m.prep==nil ? L("Elegí una imagen para analizarla sin grabar.") : L("Lista para grabar a \(m.rate)×.","Ready to burn at \(m.rate)×.")).foregroundStyle(m.prep==nil ? ink : green)}
                if !m.busy && m.drive?.resume==true && !m.error.isEmpty,let reason=m.problem {Text(reason).font(.caption)}
                if !m.log.isEmpty {Button(L("Ver registro")){m.showLog=true}.buttonStyle(.link)}
            }.frame(maxWidth:.infinity,alignment:.leading)
            Button {m.confirm()} label:{
                if m.blocked != nil {Label(L("Bloqueado","Blocked"),systemImage:"lock.fill")}
                else if m.drive?.resume==true && m.singlePass {Label(L("Verificar y grabar…","Verify and burn…"),systemImage:"checkmark.shield")}
                else if m.drive?.resume==true && !m.checked {Label(L("Verificar sesión 1"),systemImage:"checkmark.shield")}
                else {Label(m.drive?.resume==true ? L("Grabar sesión 2") : L("Grabar CD-R"),systemImage:"flame.fill")}
            }
                .buttonStyle(ClassicButton(primary:true)).disabled(m.busy || m.prep==nil || m.done || m.problem != nil)
        }.padding(.vertical,13).padding(.horizontal,24)
        .background(LinearGradient(colors:[silver,ice],startPoint:.top,endPoint:.bottom))
        .overlay(alignment:.top){Divider()}
    }
}
