// Ed25519 signing for in-app updates (CryptoKit, no dependencies).
//   swift tools/update-key.swift generate <keyfile>          create a key; prints the public key
//   swift tools/update-key.swift public   <keyfile>          print the public key
//   swift tools/update-key.swift sign     <keyfile> <text>   print a signature over <text>
// The private key never goes in the repo: keep it at ~/.config/storage-sweep/update-signing.key.
// The app embeds the public key (Sources/Updater.swift) and refuses updates not signed by it.
import CryptoKit
import Foundation

let args = CommandLine.arguments.dropFirst()
guard let cmd = args.first, let path = args.dropFirst().first else {
    FileHandle.standardError.write("usage: update-key.swift generate|public|sign <keyfile> [text]\n".data(using: .utf8)!)
    exit(2)
}
let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)

func load() -> Curve25519.Signing.PrivateKey {
    guard let raw = try? Data(contentsOf: url), let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw) else {
        FileHandle.standardError.write("can't read key at \(url.path)\n".data(using: .utf8)!)
        exit(1)
    }
    return key
}

switch cmd {
case "generate":
    guard !FileManager.default.fileExists(atPath: url.path) else {
        FileHandle.standardError.write("refusing to overwrite \(url.path)\n".data(using: .utf8)!)
        exit(1)
    }
    let key = Curve25519.Signing.PrivateKey()
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try key.rawRepresentation.write(to: url)
    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    print(key.publicKey.rawRepresentation.base64EncodedString())
case "public":
    print(load().publicKey.rawRepresentation.base64EncodedString())
case "sign":
    guard let text = args.dropFirst(2).first else { exit(2) }
    print(try load().signature(for: Data(text.utf8)).base64EncodedString())
default:
    exit(2)
}
