import MergersKit
import SwiftUI
import UIKit

extension UIColor {
    nonisolated convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1
        )
    }
}

extension Color {
    /// One colour in light mode and another in dark, as the Android theme pairs them.
    nonisolated init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }

    nonisolated init(hex: UInt32) { self.init(uiColor: UIColor(hex: hex)) }

    /// The site's green.
    static let brand = Color(light: 0x335145, dark: 0x9FD3B8)
    static let brandContainer = Color(light: 0xD4E8DC, dark: 0x335145)
    static let onBrandContainer = Color(light: 0x0E2A1E, dark: 0xD4E8DC)
    static let waiverAmber = Color(light: 0xB45309, dark: 0xFCD34D)
    static let appealIndigo = Color(hex: 0x4338CA)
    static let relatedBackground = Color(light: 0xFEF3C7, dark: 0x3B2A06)
    static let relatedInk = Color(light: 0x78350F, dark: 0xFDE68A)
    static let slower = Color(light: 0xB91C1C, dark: 0xFCA5A5)
    static let faster = Color(light: 0x047857, dark: 0x6EE7B7)
}

/// How an outcome looks: its colour and its SF Symbol, the iOS stand-in for
/// the Android app's Material shape per outcome.
struct OutcomeStyle {
    var color: Color
    /// The deep fill behind a decided matter's header (white text on it).
    var fill: Color
    var symbol: String

    static func of(_ label: String?) -> OutcomeStyle {
        switch label {
        case Status.approved, Status.notOpposed, Status.approvedWithConditions:
            OutcomeStyle(color: Color(light: 0x047857, dark: 0x6EE7B7), fill: Color(hex: 0x047857), symbol: "checkmark.seal.fill")
        case Status.notApproved, Status.declined:
            OutcomeStyle(color: Color(light: 0xB91C1C, dark: 0xFCA5A5), fill: Color(hex: 0xB91C1C), symbol: "xmark.octagon.fill")
        case Status.referredToPhase2:
            OutcomeStyle(color: Color(light: 0xB45309, dark: 0xFCD34D), fill: Color(hex: 0xB45309), symbol: "arrow.up.forward.circle.fill")
        case Status.underAssessment:
            OutcomeStyle(color: .brand, fill: Color(hex: 0x335145), symbol: "hourglass.circle.fill")
        case Status.assessmentSuspended:
            OutcomeStyle(color: Color(light: 0xC2410C, dark: 0xFDBA74), fill: Color(hex: 0xC2410C), symbol: "pause.circle.fill")
        case Status.assessmentCeased:
            OutcomeStyle(color: Color(light: 0x7E22CE, dark: 0xD8B4FE), fill: Color(hex: 0x7E22CE), symbol: "stop.circle.fill")
        default:
            OutcomeStyle(color: Color(light: 0x4B5563, dark: 0xD1D5DB), fill: Color(hex: 0x4B5563), symbol: "circle.dashed")
        }
    }
}

/// The tile for an upcoming date, by the kind of date it is.
struct EventKindStyle {
    var symbol: String
    var color: Color

    static func of(_ kind: EventKind) -> EventKindStyle {
        switch kind {
        case .determination: EventKindStyle(symbol: "checkmark.seal.fill", color: Color(light: 0x2563EB, dark: 0x93C5FD))
        case .consultation: EventKindStyle(symbol: "bubble.left.and.bubble.right.fill", color: Color(light: 0x0F766E, dark: 0x5EEAD4))
        case .concerns: EventKindStyle(symbol: "exclamationmark.triangle.fill", color: Color(light: 0xB45309, dark: 0xFCD34D))
        case .publicBenefit: EventKindStyle(symbol: "scalemass.fill", color: Color(light: 0x9333EA, dark: 0xD8B4FE))
        case .hearing: EventKindStyle(symbol: "building.columns.fill", color: Color(light: 0xE11D48, dark: 0xFDA4AF))
        case .other: EventKindStyle(symbol: "calendar", color: Color(light: 0x4B5563, dark: 0xD1D5DB))
        }
    }

    static func of(type: String?) -> EventKindStyle { of(EventKind.of(type)) }
}

extension RecentEventType {
    var symbol: String {
        switch self {
        case .tribunal: "building.columns.fill"
        case .federalCourt: "scale.3d"
        case .phase2Determination, .phase1Determination, .waiverDetermination: "checkmark.seal.fill"
        case .reasons: "doc.text.fill"
        case .undertakingAccepted: "signature"
        case .ceased: "stop.circle.fill"
        case .phase2Referral: "arrow.up.forward.circle.fill"
        case .competitionConcerns: "exclamationmark.triangle.fill"
        case .publicBenefit: "scalemass.fill"
        case .remedyOffer: "wrench.and.screwdriver.fill"
        case .remedyQuestionnaire, .phase2Consultation, .questionnaire: "bubble.left.and.bubble.right.fill"
        case .materiallyIncomplete: "exclamationmark.circle.fill"
        case .notificationCompleted: "checkmark.circle.fill"
        case .timelineExtension: "clock.arrow.circlepath"
        case .notified: "tray.and.arrow.down.fill"
        case .other: "circle.fill"
        }
    }

    var color: Color {
        switch self {
        case .tribunal, .federalCourt: Color(light: 0x4338CA, dark: 0xA5B4FC)
        case .phase2Determination, .phase1Determination, .waiverDetermination, .undertakingAccepted: Color(light: 0x047857, dark: 0x6EE7B7)
        case .ceased: Color(light: 0x7E22CE, dark: 0xD8B4FE)
        case .phase2Referral, .competitionConcerns, .materiallyIncomplete: Color(light: 0xB45309, dark: 0xFCD34D)
        case .publicBenefit: Color(light: 0x9333EA, dark: 0xD8B4FE)
        case .remedyOffer, .remedyQuestionnaire: Color(light: 0xE11D48, dark: 0xFDA4AF)
        case .phase2Consultation, .questionnaire: Color(light: 0x0F766E, dark: 0x5EEAD4)
        case .timelineExtension, .notificationCompleted: Color(light: 0x2563EB, dark: 0x93C5FD)
        default: Color(light: 0x4B5563, dark: 0xD1D5DB)
        }
    }
}

extension DigestColor {
    var color: Color {
        switch self {
        case .newMerger: Color(light: 0x5B3758, dark: 0xE9B8E4)
        case .cleared: Color(light: 0x047857, dark: 0x6EE7B7)
        case .declined: Color(light: 0xC42A38, dark: 0xF49097)
        case .ceased: Color(light: 0x9333EA, dark: 0xD8B4FE)
        case .tribunalAppeal: Color(light: 0x2563EB, dark: 0x93C5FD)
        case .phase2Referral: Color(light: 0xB45309, dark: 0xFCD34D)
        case .phase1: Color(light: 0x8A6A3B, dark: 0xD9BC8C)
        case .phase2: Color(light: 0x52489C, dark: 0xB7AEF0)
        }
    }
}
