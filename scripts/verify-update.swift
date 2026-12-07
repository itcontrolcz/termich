import Foundation
import CryptoKit
// Public-key verification only: this process never reads Keychain or private keys.
guard CommandLine.arguments.count == 4,
      let publicData = Data(base64Encoded: CommandLine.arguments[1]),
      let signature = Data(base64Encoded: CommandLine.arguments[2]),
      let key = try? Curve25519.Signing.PublicKey(rawRepresentation: publicData),
      let archive = try? Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[3])),
      key.isValidSignature(signature, for: archive) else {
    fputs("Update signature verification failed.\n", stderr)
    exit(1)
}
print("Update signature verified against the app's public key.")
