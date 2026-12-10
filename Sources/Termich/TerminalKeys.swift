import AppKit
import SwiftTerm

/// Function keys are identified by their character/code, not by whether Fn is held.
/// Some external keyboards and remappers omit NSEvent.ModifierFlags.function.
enum TerminalKeys {
    static func sequence(_ event: NSEvent, applicationCursor: Bool) -> String? {
        let flags = event.modifierFlags
        guard !flags.contains(.command) else { return nil }
        let scalar = event.charactersIgnoringModifiers?.unicodeScalars.first?.value
        let codes: [UInt16] = [122,120,99,118,96,97,98,100,101,109,103,111]
        let function: Int?
        if let scalar, (0xF704...0xF70F).contains(scalar) { function = Int(scalar - 0xF704) }
        else { function = codes.firstIndex(of: event.keyCode) }
        let modifier = 1 + (flags.contains(.shift) ? 1 : 0) + (flags.contains(.option) ? 2 : 0) + (flags.contains(.control) ? 4 : 0)
        // Modified navigation must bypass Cocoa's Control-character conversion.
        // Fn-Left/Right keep their physical key codes but carry Home/End characters.
        if modifier != 1 {
            if scalar == 0xF729 || event.keyCode == 115 { return "\u{1b}[1;\(modifier)H" }
            if scalar == 0xF72B || event.keyCode == 119 { return "\u{1b}[1;\(modifier)F" }
            if scalar == 0xF72C || event.keyCode == 116 { return "\u{1b}[5;\(modifier)~" }
            if scalar == 0xF72D || event.keyCode == 121 { return "\u{1b}[6;\(modifier)~" }
        }
        if let index = function {
            if modifier == 1 { return String(decoding: EscapeSequences.cmdF[index], as: UTF8.self) }
            if index < 4 { return "\u{1b}[1;\(modifier)\(Array("PQRS")[index])" }
            return "\u{1b}[\([15,17,18,19,20,21,23,24][index - 4]);\(modifier)~"
        }
        if let scalar, (0xF700...0xF703).contains(scalar) {
            let code = ["A", "B", "D", "C"][Int(scalar - 0xF700)]
            if modifier != 1 { return "\u{1b}[1;\(modifier)\(code)" }
            return (applicationCursor ? "\u{1b}O" : "\u{1b}[") + code
        }
        return nil
    }
}
