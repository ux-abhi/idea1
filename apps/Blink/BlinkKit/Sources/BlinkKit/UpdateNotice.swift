// © Pexilim
import Foundation

/// The notch's "Blink updated to 0.5" peek, once after an automatic update. Nothing on a first install.
public enum UpdateNotice {
    /// `last`: the version saved at the previous launch (nil before 0.5 saved it). `onboarded`: setup was finished, so a
    /// missing `last` means an older copy was updated, not a new install.
    public static func text(last: String?, current: String, onboarded: Bool) -> String? {
        if let last { return last == current ? nil : "Blink updated to \(current)" }
        return onboarded ? "Blink updated to \(current)" : nil
    }
}
