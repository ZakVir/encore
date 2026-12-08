import AVKit
import SwiftUI
import UIKit

/// AirPlay (C2 bottom row): shows the system output picker (AVRoutePickerView) from any SwiftUI button.
@MainActor
enum RoutePicker {
    private static let picker: AVRoutePickerView = {
        let view = AVRoutePickerView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        view.prioritizesVideoDevices = false
        view.isHidden = true
        return view
    }()

    /// Opens the AirPlay / Bluetooth / speaker picker, like tapping the system AirPlay button.
    static func show() {
        guard let window = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene }).flatMap(\.windows).first(where: \.isKeyWindow) else { return }
        if picker.superview == nil { window.addSubview(picker) }
        // The picker's own button presents the system route sheet.
        if let button = picker.subviews.compactMap({ $0 as? UIButton }).first {
            button.sendActions(for: .touchUpInside)
        }
    }
}
