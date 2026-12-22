import CryptoKit
import Foundation

// Release signing only. No private material belongs in the repository or app.
let folder=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/PaperAlong-Release")
let key=folder.appendingPathComponent("ed25519.key")
let args=CommandLine.arguments
guard args.count==2 else{print("swift scripts/sign-update.swift --init | /path/to/PaperAlong-VERSION.dmg");exit(2)}
umask(0o077)
if args[1]=="--init" && !FileManager.default.fileExists(atPath:key.path) {
    try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
    try Curve25519.Signing.PrivateKey().rawRepresentation.write(to:key,options:.withoutOverwriting)
}
let signer=try Curve25519.Signing.PrivateKey(rawRepresentation:Data(contentsOf:key))
let publicKey=signer.publicKey.rawRepresentation.base64EncodedString()
if args[1]=="--init" {
    print(publicKey)
} else {
    let source=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Source/ReleasePackage.swift")
    guard try String(contentsOf:source,encoding:.utf8).contains("\"\(publicKey)\"") else{print("本机签名密钥与应用公钥不匹配。");exit(3)}
    let disk=URL(fileURLWithPath:args[1])
    guard disk.pathExtension=="dmg" else{exit(4)}
    let data=try Data(contentsOf:disk,options:.mappedIfSafe)
    let signature=try signer.signature(for:data)
    try signature.write(to:disk.appendingPathExtension("sig"),options:.atomic)
    print(disk.lastPathComponent+".sig")
}
