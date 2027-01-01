import Foundation

@main struct LanguageTests {
    static func main() throws {
        // Process-local preference overrides, independent of the installed app.
        let defaults = UserDefaults.standard
        func setEnglish(_ value:Bool) {
            defaults.setVolatileDomain([SpiralLanguage.key:value],forName:UserDefaults.argumentDomain)
        }
        setEnglish(false)
        let input = try Selection(URL(fileURLWithPath:"cases/sao2352.cue"),progress:{_,_ in}) {$0[0]}
        let doc = try Document(input) {_,_ in}
        let original = doc.advice
        precondition(original.contains("Sesión 1 completa"))
        let warning = Problem("Falta pista 2.","Track 2 is missing.")
        let drive = Drive(id:"local",name:"Sim",product:"Fake",target:"test",speeds:[8],free:359847,blank:false)
        precondition(drive.issue(nil,speed:8) == "Insertá un CD-R en blanco.")
        setEnglish(true)
        precondition(doc.advice.hasPrefix("Session 1 uses SAO."))
        precondition(doc.prepared?.plan.method == "SAO data + data")
        precondition(warning.localizedDescription == "Track 2 is missing.")
        precondition(drive.issue(nil,speed:8) == "Insert a blank CD-R.")
        precondition(SpiralLanguage.artwork("Japón · Variante 1 de 2") == "Japan · Variant 1 of 2")
        precondition(L("Grabar CD-R") == "Burn CD-R")
        let out=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:out,withIntermediateDirectories:false)
        defer {try? FileManager.default.removeItem(at:out)}
        var messages=[String]()
        let file=try doc.export(to:out){s,_ in messages.append(s)}
        precondition(file.pathExtension=="cdi" && messages.contains("Converting track 01"))
        precondition(messages.contains("Checking conversion · Track 2"))
        setEnglish(false)
        precondition(doc.advice == original && warning.localizedDescription == "Falta pista 2.")
        precondition(L("Grabar CD-R") == "Grabar CD-R")
        print("OK · ES → EN → ES · drive, image, artwork, errors, CUE → CDI")
    }
}
