import Foundation

/// A dialog the printer raises through `print_error` and waits on, e.g. "print plate marker not detected".
public struct PrintError: Equatable, Sendable {
    public enum Severity: Sendable {
        case error
        case warning
        case info
        case unknown

        public var title: LocalizedStringResource {
            switch self {
            case .error: "Printer Error"
            case .warning: "Printer Warning"
            case .info: "Printer Notice"
            case .unknown: "Printer Message"
            }
        }
    }

    public let code: Int
    /// nil when the code is not in the bundled catalog.
    public let message: String?
    public let actions: [PrintErrorAction]
    /// Bambu ships some codes with an empty text; Bambu Studio never shows those.
    public let isInternal: Bool

    public init(code: Int, message: String?, actions: [PrintErrorAction], isInternal: Bool = false) {
        self.code = code
        self.message = message
        self.actions = actions
        self.isInternal = isInternal
    }

    /// Format used by Bambu's wiki and the printer screen, e.g. "0500-8062".
    public var formattedCode: String {
        let hex = String(format: "%08X", code)
        return "\(hex.prefix(4))-\(hex.suffix(4))"
    }

    public var severity: Severity {
        switch (code & 0xF000) >> 12 {
        case 0x4: .error
        case 0x8: .warning
        case 0xC: .info
        default: .unknown
        }
    }
}

/// Dialog buttons. Raw values are Bambu's action ids from the HMS action dictionary;
/// ids this app can't carry out (open assistant, jump to rack, ...) are left out, like Bambu Studio does for unknown ids.
public enum PrintErrorAction: Int, CaseIterable, Identifiable, Sendable {
    case resumePrinting = 2
    case resumeDefectsAcceptable = 3
    case resumeProblemSolved = 4
    case stopPrinting = 5
    case filamentExtruded = 7
    case retryFilamentExtrusion = 8
    case finishedContinue = 9
    case ok = 11
    case filamentLoadedResume = 12
    case noReminderNextTime = 23
    case recheckNozzle = 24
    case ignoreDontRemind = 25
    case ignoreAndResume = 27
    case problemSolvedResume = 28
    case turnOffFireAlarm = 29
    case retryProblemSolved = 34
    case stopDrying = 35
    case abort = 51
    case disablePurification = 54
    case ignoreAMSDontRemind = 75

    public var id: Int {
        rawValue
    }

    public var label: LocalizedStringResource {
        switch self {
        case .resumePrinting: "Resume Printing"
        case .resumeDefectsAcceptable: "Resume (defects acceptable)"
        case .resumeProblemSolved: "Resume (problem solved)"
        case .stopPrinting: "Stop Printing"
        case .filamentExtruded: "Filament Extruded, Continue"
        case .retryFilamentExtrusion: "Not Extruded Yet, Retry"
        case .finishedContinue: "Finished, Continue"
        case .ok: "OK"
        case .filamentLoadedResume: "Filament Loaded, Resume"
        case .noReminderNextTime: "No Reminder Next Time"
        case .recheckNozzle: "Recheck"
        case .ignoreDontRemind, .ignoreAMSDontRemind: "Ignore. Don't Remind Next Time"
        case .ignoreAndResume: "Ignore this and Resume"
        case .problemSolvedResume: "Problem Solved and Resume"
        case .turnOffFireAlarm: "Got it, Turn off the Fire Alarm."
        case .retryProblemSolved: "Retry (problem solved)"
        case .stopDrying: "Stop Drying"
        case .abort: "Abort"
        case .disablePurification: "Disable Purification for This Print"
        }
    }

    public var isDestructive: Bool {
        self == .stopPrinting || self == .abort
    }

    /// Mirrors DeviceErrorDialog::on_button_click in Bambu Studio.
    public func command(for error: PrintError, jobId: String, subtaskId: String) -> PrinterCommand {
        switch self {
        case .resumePrinting, .resumeDefectsAcceptable, .resumeProblemSolved,
             .filamentLoadedResume, .problemSolvedResume:
            .resumeAfterError(code: error.code, jobId: jobId)
        case .stopPrinting:
            .stopAfterError(code: error.code, jobId: jobId)
        case .ignoreDontRemind, .ignoreAndResume:
            .ignoreError(code: error.code, jobId: jobId)
        case .noReminderNextTime:
            .ignoreIdleError(code: error.code)
        case .ok:
            .cleanPrintError(code: error.code, subtaskId: subtaskId)
        case .filamentExtruded:
            .amsControl(.done)
        case .retryFilamentExtrusion, .finishedContinue, .retryProblemSolved:
            .amsControl(.resume)
        case .ignoreAMSDontRemind:
            .amsControl(.resume, remindDisable: true)
        case .abort:
            .amsControl(.abort)
        case .recheckNozzle:
            .refreshNozzle
        case .turnOffFireAlarm:
            .stopBuzzer
        case .stopDrying:
            .autoStopAMSDrying
        case .disablePurification:
            .disableAirPurification
        }
    }
}

/// Texts and buttons for print errors, per printer model.
///
/// PrintErrors.json holds the `device_error` part of Bambu's HMS dictionaries
/// (e.bambulab.com `query.php` and `hms/GetActionImage.php`) for every supported model, in en and de.
public final class PrintErrorCatalog: Sendable {
    public static let shared = PrintErrorCatalog(data: catalogURL().flatMap { try? Data(contentsOf: $0) })

    // Not Bundle.module: it traps in package tests, where Xcode copies the resource bundle
    // into the .xctest instead of next to the PandaModels framework.
    private static func catalogURL() -> URL? {
        for bundle in [Bundle.main] + Bundle.allBundles {
            let resourceBundle = bundle.url(forResource: "PandaModules_PandaModels", withExtension: "bundle").flatMap(Bundle.init(url:))
            if let url = resourceBundle?.url(forResource: "PrintErrors", withExtension: "json") {
                return url
            }
        }
        return nil
    }

    private struct File: Decodable {
        let devices: [String: [String: Entry]]
        let messages: [Message]
    }

    private struct Entry: Decodable {
        let m: Int?
        let a: [Int]?
    }

    private struct Message: Decodable {
        let en: String
        let de: String
    }

    private let devices: [String: [String: Entry]]
    private let messages: [Message]

    init(data: Data?) {
        let file = data.flatMap { try? JSONDecoder().decode(File.self, from: $0) }
        if data != nil, file == nil {
            assertionFailure("PrintErrors.json does not decode")
        }
        devices = file?.devices ?? [:]
        messages = file?.messages ?? []
    }

    /// The serial prefix identifies the exact model; the picked model is the fallback when no serial was entered.
    public func error(
        code: Int,
        serial: String,
        model: BambuPrinter?,
        language: String = Bundle.main.preferredLocalizations.first ?? "en"
    ) -> PrintError {
        let serialPrefix = String(serial.prefix(3)).uppercased()
        let deviceType = devices[serialPrefix] != nil ? serialPrefix : model?.serialPrefix
        guard let deviceType, let entry = devices[deviceType]?[String(format: "%08X", code)] else {
            return PrintError(code: code, message: nil, actions: [])
        }

        let actions = (entry.a ?? []).compactMap(PrintErrorAction.init(rawValue:))
        guard let index = entry.m, messages.indices.contains(index) else {
            return PrintError(code: code, message: nil, actions: actions)
        }
        let text = language.hasPrefix("de") ? messages[index].de : messages[index].en
        return PrintError(code: code, message: text, actions: actions, isInternal: text.isEmpty)
    }
}
