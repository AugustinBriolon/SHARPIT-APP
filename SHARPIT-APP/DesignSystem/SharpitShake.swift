import UIKit

extension Notification.Name {
    /// The iPhone was shaken while the app was in front.
    static let sharpitDeviceShaken = Notification.Name("sharpit.deviceShaken")
}

extension UIWindow {
    /// SwiftUI has no shake event: the window hears it and says so. Only the onboarding listens
    /// (start over), so everywhere else a shake does nothing, as before.
    open override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        super.motionEnded(motion, with: event)
        if motion == .motionShake {
            NotificationCenter.default.post(name: .sharpitDeviceShaken, object: nil)
        }
    }
}
