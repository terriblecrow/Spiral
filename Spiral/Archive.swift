import Foundation

let allowedImages=["cue","bin","cdi","zip","7z","rar","tar","gz","tgz","xz","bz2"]
final class Selection {
    let url:URL
    var folder:URL?
    deinit {if let f=folder {try? FileManager.default.removeItem(at:f)}}
    init(_ input:URL,onlyCUE:Bool=false,progress:Feedback,choose:([URL])throws->URL) throws {
        let ext=input.pathExtension.lowercased()
        if input.hasDirectoryPath {
            let contents=try FileManager.default.contentsOfDirectory(at:input,includingPropertiesForKeys:nil,options:[.skipsHiddenFiles])
            let choices=contents.filter{$0.pathExtension.lowercased()=="cue" && !$0.hasDirectoryPath}.sorted{$0.lastPathComponent<$1.lastPathComponent}
            guard let first=choices.first else {throw Problem("Elegí la carpeta que contiene el CUE y sus pistas BIN.")}
            url=try choices.count==1 ? first:choose(choices)
            return
        }
        if ext=="bin" {
            progress(L("Buscando el CUE junto al BIN. Si macOS pide acceso, revisá el aviso."),-1)
            let bin=input.resolvingSymlinksInPath().standardizedFileURL
            let siblings=try FileManager.default.contentsOfDirectory(at:bin.deletingLastPathComponent(),includingPropertiesForKeys:nil,options:[.skipsHiddenFiles])
            let matches=siblings.filter { candidate in
                guard candidate.pathExtension.lowercased()=="cue",let ts=try? cue(candidate) else{return false}
                return ts.contains{$0.url.standardizedFileURL==bin}
            }.sorted{$0.lastPathComponent<$1.lastPathComponent}
            guard let first=matches.first else {throw Problem("No encontré un CUE válido que mencione \(input.lastPathComponent). Abrí el .cue para revisar las pistas y los BIN que faltan.","No valid CUE references \(input.lastPathComponent). Open the .cue to check the tracks and missing BIN files.")}
            url=try matches.count==1 ? first:choose(matches)
            return
        }
        if onlyCUE && ext=="cdi" {throw Problem("Ya es un CDI. Elegí un CUE o uno de sus BIN.")}
        if ["cue","cdi"].contains(ext) {url=input;return}
        try require(allowedImages.contains(ext),"Usá un CDI o un CUE junto a sus BIN.")
        let fm=FileManager.default
        let root=fm.temporaryDirectory.appendingPathComponent("Spiral-"+UUID().uuidString,isDirectory:true)
        try fm.createDirectory(at:root,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        var ok=false
        defer {if !ok {try? fm.removeItem(at:root)}}
        guard let a=archive_read_new() else {throw Problem("No se pudo preparar el descompresor.")}
        defer {_=archive_read_free(a)}
        _=archive_read_support_filter_all(a);_=archive_read_support_format_all(a)
        let failure="Archivo dañado, dividido, cifrado o incompatible. Probá extraerlo en Finder."
        try require(archive_read_open_filename(a,input.path,131072)==0,failure)
        var e:OpaquePointer?,buffer=[UInt8](repeating:0,count:524288),total=0,n=0,images=[URL]()
        let bad="El comprimido contiene rutas, enlaces o tamaños no admitidos."
        while true {
            let result=archive_read_next_header(a,&e)
            if result==1 {break}
            guard result==0,let h=e,let path=archive_entry_pathname(h) else {throw Problem(failure)}
            n+=1
            try require(n<=4096 && archive_entry_symlink(h)==nil && archive_entry_hardlink(h)==nil,bad)
            if archive_entry_filetype(h)==0o040000 {continue}
            let name=String(cString:path).replacingOccurrences(of:"\\",with:"/")
            let parts=name.split(separator:"/").filter{$0 != "."}
            try require(archive_entry_filetype(h)==0o100000 && !name.hasPrefix("/") && !parts.contains("..") && !parts.isEmpty && parts.count<60,bad)
            let to=root.appendingPathComponent(parts.joined(separator:"/"))
            let kind=to.pathExtension.lowercased()
            if parts.contains("__MACOSX") || to.lastPathComponent.hasPrefix("._") || !["bin","cue","cdi"].contains(kind) {continue}
            let size=archive_entry_size(h)
            try require(size>=0 && size<=2_000_000_000 && total+Int(size)<=5_000_000_000 && !fm.fileExists(atPath:to.path),bad)
            try fm.createDirectory(at:to.deletingLastPathComponent(),withIntermediateDirectories:true)
            try Data().write(to:to,options:.withoutOverwriting)
            let f=try FileHandle(forWritingTo:to)
            defer {try? f.close()}
            var got=0
            while true {
                let k=buffer.withUnsafeMutableBytes {archive_read_data(a,$0.baseAddress,$0.count)}
                if k==0 {break}
                try require(k>0 && got+k<=size,failure)
                try f.write(contentsOf:Data(buffer.prefix(k)))
                got+=k;total+=k
                progress(L("Extrayendo \(to.lastPathComponent)","Extracting \(to.lastPathComponent)"),Double(got)/Double(max(1,size)))
            }
            try require(got==size,failure)
            if kind=="cue" || (kind=="cdi" && !onlyCUE) {images.append(to)}
        }
        guard let first=images.first else {throw Problem(onlyCUE ? "El comprimido no contiene un CUE. Necesitás el CUE y sus BIN para crear un CDI.":"No se encontró ningún CDI o CUE en el comprimido.")}
        url=try images.count==1 ? first : choose(images)
        folder=root;ok=true
    }
}
