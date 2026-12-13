import Foundation
@testable import PandaModels
import Testing

@Suite("Print Error")
struct PrintErrorTests {
    private let catalog = PrintErrorCatalog.shared
    private let plateMarkerCode = 0x0500_8062 // P2S/H2 only
    private let filamentRanOutCode = 0x0700_8011 // every model
    private let p2sSerial = "22E00A123456789"

    // MARK: - PrintError

    @Test("Formats code like the printer screen",
          arguments: [(0x0500_8062, "0500-8062"), (0x0300_400C, "0300-400C"), (0x0700_8011, "0700-8011")])
    func formattedCode(code: Int, expected: String) {
        #expect(PrintError(code: code, message: nil, actions: []).formattedCode == expected)
    }

    @Test("Severity comes from the level nibble",
          arguments: [
              (0x0300_4001, PrintError.Severity.error),
              (0x0500_8062, .warning),
              (0x0500_C011, .info),
              (0x0500_0001, .unknown),
          ])
    func severity(code: Int, expected: PrintError.Severity) {
        #expect(PrintError(code: code, message: nil, actions: []).severity == expected)
    }

    // MARK: - Catalog

    @Test("Finds the plate marker dialog by serial prefix")
    func lookupBySerial() {
        let error = catalog.error(code: plateMarkerCode, serial: p2sSerial, model: nil, language: "en")
        #expect(error.message?.hasPrefix("The print plate marker was not detected.") == true)
        #expect(error.actions == [.ignoreAndResume, .problemSolvedResume])
        #expect(error.isInternal == false)
    }

    @Test("Falls back to the picked model without a serial")
    func lookupByModel() {
        let error = catalog.error(code: plateMarkerCode, serial: "", model: .p2s, language: "en")
        #expect(error.message != nil)
    }

    @Test("Serial prefix wins over the picked model")
    func serialWinsOverModel() {
        let error = catalog.error(code: plateMarkerCode, serial: p2sSerial, model: .x1c, language: "en")
        #expect(error.message != nil)
    }

    @Test("Unknown serial prefix falls back to the picked model")
    func unknownSerialPrefix() {
        let error = catalog.error(code: plateMarkerCode, serial: "SERIAL", model: .p2s, language: "en")
        #expect(error.message != nil)
    }

    @Test("Returns German text for German language")
    func germanText() {
        let error = catalog.error(code: plateMarkerCode, serial: p2sSerial, model: nil, language: "de")
        #expect(error.message?.hasPrefix("Die Druckplattenmarkierung wurde nicht erkannt.") == true)
    }

    @Test("Unknown code has no message and no actions")
    func unknownCode() {
        let error = catalog.error(code: 0x0123_4567, serial: p2sSerial, model: .p2s, language: "en")
        #expect(error.message == nil)
        #expect(error.actions.isEmpty)
        #expect(error.isInternal == false)
    }

    @Test("Without serial and model nothing is found")
    func noPrinterInfo() {
        let error = catalog.error(code: plateMarkerCode, serial: "", model: nil, language: "en")
        #expect(error.message == nil)
    }

    @Test("Empty Bambu text marks the code internal")
    func internalCode() {
        let error = catalog.error(code: 0x0500_8030, serial: p2sSerial, model: nil, language: "en")
        #expect(error.isInternal == true)
    }

    @Test("Drops action ids the app can't perform")
    func dropsUnsupportedActions() {
        // 0700-8011 offers "Resume (problem solved)" (4) and "Check Assistant" (6)
        let error = catalog.error(code: filamentRanOutCode, serial: "", model: .x1c, language: "en")
        #expect(error.actions == [.resumeProblemSolved])
    }

    @Test("Every model has catalog data", arguments: BambuPrinter.allCases)
    func everyModelCovered(model: BambuPrinter) {
        let error = catalog.error(code: filamentRanOutCode, serial: "", model: model, language: "en")
        #expect(error.message?.isEmpty == false)
    }

    @Test("Missing catalog data yields unknown errors")
    func missingCatalog() {
        let error = PrintErrorCatalog(data: nil).error(code: plateMarkerCode, serial: p2sSerial, model: .p2s, language: "en")
        #expect(error.message == nil)
        #expect(error.actions.isEmpty)
    }

    // MARK: - Actions

    @Test("Resume actions reply with resume",
          arguments: [PrintErrorAction.resumePrinting, .resumeDefectsAcceptable, .resumeProblemSolved,
                      .filamentLoadedResume, .problemSolvedResume])
    func resumeActions(action: PrintErrorAction) {
        expectCommand(action, is: .resumeAfterError(code: plateMarkerCode, jobId: "job-1"))
    }

    @Test("Ignore actions reply with ignore", arguments: [PrintErrorAction.ignoreDontRemind, .ignoreAndResume])
    func ignoreActions(action: PrintErrorAction) {
        expectCommand(action, is: .ignoreError(code: plateMarkerCode, jobId: "job-1"))
    }

    @Test("AMS actions use ams_control")
    func amsActions() {
        expectCommand(.filamentExtruded, is: .amsControl(.done))
        expectCommand(.retryFilamentExtrusion, is: .amsControl(.resume))
        expectCommand(.finishedContinue, is: .amsControl(.resume))
        expectCommand(.retryProblemSolved, is: .amsControl(.resume))
        expectCommand(.ignoreAMSDontRemind, is: .amsControl(.resume, remindDisable: true))
        expectCommand(.abort, is: .amsControl(.abort))
    }

    @Test("Remaining actions map to their commands")
    func otherActions() {
        expectCommand(.stopPrinting, is: .stopAfterError(code: plateMarkerCode, jobId: "job-1"))
        expectCommand(.ok, is: .cleanPrintError(code: plateMarkerCode, subtaskId: "subtask-1"))
        expectCommand(.noReminderNextTime, is: .ignoreIdleError(code: plateMarkerCode))
        expectCommand(.recheckNozzle, is: .refreshNozzle)
        expectCommand(.turnOffFireAlarm, is: .stopBuzzer)
        expectCommand(.stopDrying, is: .autoStopAMSDrying)
        expectCommand(.disablePurification, is: .disableAirPurification)
    }

    @Test("Only stop and abort are destructive", arguments: PrintErrorAction.allCases)
    func destructive(action: PrintErrorAction) {
        #expect(action.isDestructive == (action == .stopPrinting || action == .abort))
    }

    // MARK: - Helpers

    private func expectCommand(_ action: PrintErrorAction, is expected: PrinterCommand,
                               sourceLocation: SourceLocation = #_sourceLocation)
    {
        let error = PrintError(code: plateMarkerCode, message: nil, actions: [action])
        let actual = action.command(for: error, jobId: "job-1", subtaskId: "subtask-1")
        let actualDict = try? JSONSerialization.jsonObject(with: actual.payload()) as? NSDictionary
        let expectedDict = try? JSONSerialization.jsonObject(with: expected.payload()) as? NSDictionary
        #expect(actualDict != nil, sourceLocation: sourceLocation)
        #expect(actualDict == expectedDict, sourceLocation: sourceLocation)
    }
}
