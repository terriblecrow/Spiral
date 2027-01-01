import Foundation
@main struct Test {
 static func main() { for d in Drive.scan(){print(d.name,d.target,d.free,d.blank,d.speeds)}; for s in CommandLine.arguments.dropFirst(){do{let p=try Plan(URL(fileURLWithPath:s));let a=try Prepared(p){_,_ in};print(p.title,p.second,p.blocks,a.hashes.map{$0.base64EncodedString()})}catch{print(error.localizedDescription)}} }
}
