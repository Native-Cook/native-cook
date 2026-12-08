internal import Foundation
internal import NitroModules

final class HybridLaunchArguments: HybridLaunchArgumentsSpec {
  func value(name: String) throws -> String {
    // `-name value` arguments land in the argument domain of the standard defaults.
    UserDefaults.standard.string(forKey: name) ?? ""
  }
}
