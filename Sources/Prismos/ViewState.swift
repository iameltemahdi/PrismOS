import SwiftUI

// Use the back-deployed property wrapper across SDKs, including macro-free builds.
typealias ViewState<Value> = SwiftUI.State<Value>
