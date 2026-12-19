import Foundation

struct AudioInputDevice: Identifiable, Hashable {
    let id: UInt32          // AudioDeviceID
    let uid: String
    let name: String
    let isDefault: Bool
}
