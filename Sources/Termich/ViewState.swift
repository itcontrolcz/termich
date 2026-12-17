import SwiftUI

// New SDKs also export a State macro whose implementation ships with Xcode,
// but not standalone Command Line Tools. The distinct attribute name always
// selects the established property wrapper, retaining macOS 13 compatibility.
typealias ViewState<Value> = SwiftUI.State<Value>
