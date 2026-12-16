// © Pexilim
import Foundation

/// The parts of Blink that aren't for everyone (ADR-0006): Pro parts come with Blink Pro, removed parts are off for
/// everybody (hidden, not deleted, so they can come back). Everything not listed here is the free core.
public enum Feature: String, CaseIterable, Sendable {
    // Blink Pro
    case mail, bulkMail, spaces, agent, connector
    // Removed for now
    case content, money, meetingRecording, voiceCommands, spokenReplies, calendarPage

    public var isPro: Bool { [.mail, .bulkMail, .spaces, .agent, .connector].contains(self) }

    /// Whether someone has this part: Pro parts with Pro, removed parts never.
    public func isOn(pro: Bool) -> Bool { isPro && pro }
}
