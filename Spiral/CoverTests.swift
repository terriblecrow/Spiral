import AppKit
import PDFKit
import Combine
// Build this test with Language.swift, DiscPage.swift, Jewel.swift and Covers.swift instead of Spiral.swift.
final class Model:ObservableObject {
    @Published var showCovers=false
    func open(_ url:URL){fatalError("Unexpected open")}
}
let allowedImages=["cue","cdi","zip","7z","rar","tar","gz","tgz","xz","bz2"]
@main struct CoverTests {
    static func main() throws {
        let c=CoverModel()
        precondition(c.discs && c.matches.count==1154)
        precondition(Set(c.matches.map(\.id)).count==1154)
        precondition(Set(c.matches.map(\.title)).count==742)
        c.start("Soulcalibur (USA)")
        precondition(c.matches.filter{$0.title=="SoulCalibur"}.count==3)
        c.query="Soulcalibur Japón"
        let japanese=c.matches.map(\.id)
        c.query="Soulcalibur Japan"
        precondition(!japanese.isEmpty && japanese==c.matches.map(\.id))
        c.query="Biohazard Code Veronica USA"
        precondition(c.matches.count==2)
        c.query="King of Fighters 2002, The"
        precondition(c.matches.count==1 && c.matches[0].detail=="Japón")
        c.query="Bomberman Online"
        precondition(c.matches.count==1 && c.matches[0].url.host=="images.launchbox-app.com")
        let item=c.matches[0]
        c.discs=false
        precondition(!c.round && c.matches.count==1 && c.matches[0].url.host=="raw.githubusercontent.com")
        c.discs=true
        precondition(c.round && c.image==nil && c.selectionID.isEmpty)
        c.query="this title is not in the index"
        precondition(c.matches.isEmpty)
        let image=NSImage(size:NSSize(width:640,height:641))
        for diameter in [110.0,118.0,120.0] {
            let view=LabelPrintView(image,diameter,22,true,1.05)
            precondition(abs(view.frame.width*25.4/72-diameter)<0.001)
            precondition(view.frame.height==view.frame.width && view.holeMM==22)
        }
        print("OK · Catálogos, regiones, variantes, alias, selección e impresión a escala")
        c.diameter=115
        c.pairMode=true
        precondition(c.diameter==120 && c.pageLabels.isEmpty && !c.pageReady)
        func choose(_ id:String,_ color:NSColor){
            c.selectionID=id;c.selected=id
            c.image=NSImage(size:NSSize(width:500,height:500),flipped:false){rect in
                color.setFill();rect.fill();return true
            }
        }
        choose("Primero",.red)
        c.hole=20;c.zoom=1.1;c.appendLabel()
        c.query="Segundo"
        choose("Primero",.red);c.appendLabel()
        precondition(c.alreadyAdded && c.pageLabels.count==1)
        choose("Segundo",.blue)
        c.hole=24;c.zoom=1;c.appendLabel()
        precondition(c.pageReady && c.pageLabels[0].zoom==1.1 && c.pageLabels[1].hole==24)
        c.swapLabels();precondition(c.pageLabels[0].id=="Segundo");c.swapLabels()
        let page=DiscPage(c.pageLabels)
        let data=page.dataWithPDF(inside:page.bounds)
        let document=PDFDocument(data:data)!
        precondition(document.pageCount==1)
        let paper=document.page(at:0)!.bounds(for:.mediaBox)
        precondition(abs(paper.width*25.4/72-210)<0.2 && abs(paper.height*25.4/72-297)<0.2)
        let printInfo=NSPrintInfo.shared.copy() as! NSPrintInfo
        DiscPage.configure(printInfo)
        print("Papel",printInfo.paperSize,printInfo.localizedPaperName ?? "", "escala",printInfo.scalingFactor)
        precondition(abs(printInfo.paperSize.width*25.4/72-210)<0.2 && abs(printInfo.paperSize.height*25.4/72-297)<0.2 && printInfo.scalingFactor==1)
        if CommandLine.arguments.contains("--proof") {
            try data.write(to:URL(fileURLWithPath:"PairProof.pdf"))
        }
        // Sample the exported document at ten pixels per mm.
        let width=2100,height=2970
        let bitmap=CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        bitmap.scaleBy(x:25.4/7.2,y:25.4/7.2)
        bitmap.drawPDFPage(document.page(at:0)!.pageRef!)
        let pixels=bitmap.data!.assumingMemoryBound(to:UInt8.self)
        for i in 0...1 {
            let y=i==0 ? 815 : 2155
            let span=(0..<width).filter{x in
                let j=(width*y+x)*4
                return pixels[j+(i==0 ? 0:2)]>180 && pixels[j+1]<125
            }
            let diameter=span.last! - span.first! + 1
            let opening=span.first(where:{$0>1050})! - span.last(where:{$0<1050})! - 1
            print(i+1,"diámetro",Double(diameter)/10,"centro",Double(opening)/10)
            precondition(abs(diameter-1200)<=4 && abs(opening-(i==0 ? 200:240))<=4)
        }
        let ticks=(780...1320).filter{x in (1480...1490).contains{y in pixels[(width*y+x)*4]<210}}
        precondition(abs(ticks.last!-ticks.first!-500)<=3)
        c.removeLabel("Primero")
        precondition(!c.pageReady && c.pageLabels[0].id=="Segundo")
        c.pairMode=false
        precondition(c.diameter==115)
        print("OK · Una hoja A4, dos discos a escala, centros independientes y referencia de 50 mm")
        let j=c.jewel
        c.mode=2
        precondition(c.mode==2 && !c.pairMode && c.pageLabels.count==1)
        precondition(JewelModel.catalog.count==1053 && Set(JewelModel.catalog.map(\.id)).count==1053)
        j.query="King of Fighters 2002, The"
        precondition(j.matches.contains{$0.region=="Japón" && $0.spine?.count==2})
        j.query="Bomberman Online USA"
        let bomber=j.matches[0]
        precondition(bomber.spine?.count==1)
        j.query="Soulcalibur Japon"
        let soul=j.matches[0]
        j.query="Soulcalibur Japan"
        precondition(j.matches.first?.id==soul.id)
        precondition(soul.region=="Japón" && j.art==nil)
        c.mode=0
        precondition(!c.caseMode && !c.pairMode && c.diameter==115)
        func solid(_ color:NSColor)->NSImage {
            NSImage(size:NSSize(width:300,height:300),flipped:false){r in color.setFill();r.fill();return true}
        }
        for fold in [6.0,6.5] {
            let art=JewelArt(front:solid(.red),back:solid(.blue),left:solid(.green),right:solid(.green),fold:fold)
            let sheet=JewelPage(art)
            let pdf=PDFDocument(data:sheet.dataWithPDF(inside:sheet.bounds))!
            precondition(pdf.pageCount==1 && pdf.page(at:0)!.bounds(for:.mediaBox)==paper)
            bitmap.drawPDFPage(pdf.page(at:0)!.pageRef!)
            func measure(_ axis:Range<Int>,_ horizontal:Bool,_ fixed:Int,_ channel:Int)->Int {
                axis.filter{v in
                    let p=(horizontal ? fixed*width+v:v*width+fixed)*4
                    return pixels[p+channel]>175 && pixels[p+(channel+1)%3]<125
                }.count
            }
            precondition(abs(measure(0..<width,true,820,0)-1200)<=3)
            precondition(abs(measure(0..<height,false,1050,0)-1200)<=3)
            precondition(abs(measure(0..<width,true,2160,2)-1380)<=3)
            precondition(abs(measure(0..<height,false,1050,2)-1180)<=3)
            for axis in [0..<1050,1050..<width] {
                precondition(abs(measure(axis,true,2160,1)-Int(10*fold))<=3)
            }
            for x in [360,1740,360-Int(10*fold),1740+Int(10*fold)] {
                for y in [1520,2760] {
                    precondition((x-2...x+2).contains{a in (y...y+39).contains{b in pixels[(width*b+a)*4]<200}})
                }
            }
            print("OK · Una página A4, tapa 120 × 120, dorso 138 × 118, cortes y dos lomos de",fold,"mm")
        }
        if CommandLine.arguments.contains("--online") {
            j.select(bomber);j.query="otro";precondition(j.art==nil && j.notes.isEmpty)
            for game in [bomber,soul] {
                j.select(game)
                let limit=Date().addingTimeInterval(38)
                while j.art==nil && Date()<limit {RunLoop.main.run(until:Date().addingTimeInterval(0.1))}
                print(game.name,j.notes,j.explanation)
                guard let art=j.art else {throw CocoaError(.fileReadCorruptFile)}
                precondition(j.embedded == (game.id==soul.id))
                if game.id==bomber.id {
                    precondition(art.left != nil && art.left === art.right)
                    j.wider=true;precondition(j.art?.width==151)
                } else {
                    precondition(art.left==nil && art.right==nil)
                    j.mode = .separate;precondition(j.art==nil)
                }
            }
        }
        if CommandLine.arguments.contains("--online") {
            c.load(item)
            let deadline=Date().addingTimeInterval(28)
            while c.loading && Date()<deadline {RunLoop.main.run(until:Date().addingTimeInterval(0.1))}
            print(c.status)
            guard let art=c.image, c.fromDisc, c.round, art.size.width>0 else {throw CocoaError(.fileReadCorruptFile)}
            c.discs=false
            precondition(c.image==nil && !c.loading)
        }
    }
}
