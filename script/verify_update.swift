// Usage: swift script/verify_update.swift <public key> <signature> <file>
import CryptoKit
import Foundation

let arguments = CommandLine.arguments
guard arguments.count == 4, let key = Data(base64Encoded: arguments[1]), let signature = Data(base64Encoded: arguments[2]),
  let file = FileManager.default.contents(atPath: arguments[3]),
  try Curve25519.Signing.PublicKey(rawRepresentation: key).isValidSignature(signature, for: file)
else {
  FileHandle.standardError.write(Data("the signature does not match the app's public key\n".utf8))
  exit(1)
}
