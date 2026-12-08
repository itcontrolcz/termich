import Foundation
import Darwin

/// Read available pipe chunks as they arrive. FileHandle.read(upToCount:) can
/// wait for a larger buffer, which hides live build progress on macOS.
func readProcessOutput(_ handle: FileHandle, receive: (Data) -> Void) throws {
    var buffer = [UInt8](repeating: 0, count: 8192)
    while true {
        let count = buffer.withUnsafeMutableBytes { Darwin.read(handle.fileDescriptor, $0.baseAddress, $0.count) }
        if count > 0 { receive(Data(buffer.prefix(count))) }
        else if count == 0 { return }
        else if errno != EINTR { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
    }
}
