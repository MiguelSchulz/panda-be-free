import Foundation
@testable import PandaModels
import Testing

@Suite("Printer Command Payloads")
struct PrinterCommandTests {
    // MARK: - Print Commands

    @Test("Pause command")
    func pauseCommand() {
        let dict = deserialize(.pause)
        let printData = dict["print"] as? [String: Any]
        #expect(printData?["command"] as? String == "pause")
    }

    @Test("Resume command")
    func resumeCommand() {
        let dict = deserialize(.resume)
        let printData = dict["print"] as? [String: Any]
        #expect(printData?["command"] as? String == "resume")
    }

    @Test("Stop command")
    func stopCommand() {
        let dict = deserialize(.stop)
        let printData = dict["print"] as? [String: Any]
        #expect(printData?["command"] as? String == "stop")
    }

    // MARK: - Speed Levels

    @Test("Print speed command",
          arguments: PrinterCommand.SpeedLevel.allCases)
    func printSpeed(level: PrinterCommand.SpeedLevel) {
        let dict = deserialize(.printSpeed(level))
        let printData = dict["print"] as? [String: Any]
        #expect(printData?["command"] as? String == "print_speed")
        #expect(printData?["param"] as? String == "\(level.rawValue)")
    }

    @Test("SpeedLevel raw values")
    func speedLevelRawValues() {
        #expect(PrinterCommand.SpeedLevel.silent.rawValue == 1)
        #expect(PrinterCommand.SpeedLevel.standard.rawValue == 2)
        #expect(PrinterCommand.SpeedLevel.sport.rawValue == 3)
        #expect(PrinterCommand.SpeedLevel.ludicrous.rawValue == 4)
    }

    @Test("SpeedLevel labels",
          arguments: zip(
              PrinterCommand.SpeedLevel.allCases,
              ["Silent", "Standard", "Sport", "Ludicrous"]
          ))
    func speedLevelLabels(level: PrinterCommand.SpeedLevel, expected: String) {
        #expect(String(localized: level.label) == expected)
    }

    // MARK: - Chamber Light

    @Test("Chamber light on")
    func lightOn() {
        let dict = deserialize(.chamberLight(on: true))
        let sysData = dict["system"] as? [String: Any]
        #expect(sysData?["command"] as? String == "ledctrl")
        #expect(sysData?["led_mode"] as? String == "on")
        #expect(sysData?["led_node"] as? String == "chamber_light")
    }

    @Test("Chamber light off")
    func lightOff() {
        let dict = deserialize(.chamberLight(on: false))
        let sysData = dict["system"] as? [String: Any]
        #expect(sysData?["led_mode"] as? String == "off")
    }

    // MARK: - Airduct Mode

    @Test("Airduct mode command")
    func airductMode() {
        let dict = deserialize(.airductMode(mode: 1))
        let printData = dict["print"] as? [String: Any]
        #expect(printData?["command"] as? String == "set_airduct")
        #expect(printData?["modeId"] as? Int == 1)
    }

    // MARK: - G-code

    @Test("Gcode line appends newline")
    func gcodeNewline() {
        let dict = deserialize(.gcodeLine("M104 S220"))
        let printData = dict["print"] as? [String: Any]
        #expect(printData?["command"] as? String == "gcode_line")
        #expect(printData?["param"] as? String == "M104 S220\n")
    }

    // MARK: - PushAll

    @Test("PushAll uses 'pushing' key")
    func pushAll() {
        let dict = deserialize(.pushAll)
        #expect(dict["pushing"] != nil)
        #expect(dict["print"] == nil)
        let pushData = dict["pushing"] as? [String: Any]
        #expect(pushData?["command"] as? String == "pushall")
    }

    // MARK: - AMS Drying

    @Test("Start drying command")
    func startDrying() {
        let dict = deserialize(.startDrying(amsId: 0, temperature: 55, durationMinutes: 480, rotateTray: false))
        let printData = dict["print"] as? [String: Any]
        #expect(printData?["command"] as? String == "ams_filament_drying")
        #expect(printData?["ams_id"] as? Int == 0)
        #expect(printData?["temp"] as? Int == 55)
        #expect(printData?["duration"] as? Int == 480 / 60)
        #expect(printData?["rotate_tray"] as? Bool == false)
        #expect(printData?["cooling_temp"] as? Int == 45)
        #expect(printData?["mode"] as? Int == 1)
    }

    @Test("Stop drying command")
    func stopDrying() {
        let dict = deserialize(.stopDrying(amsId: 0))
        let printData = dict["print"] as? [String: Any]
        #expect(printData?["command"] as? String == "ams_filament_drying")
        #expect(printData?["mode"] as? Int == 0)
        #expect(printData?["ams_id"] as? Int == 0)
        #expect(printData?["temp"] as? Int == 0)
        #expect(printData?["duration"] as? Int == 0)
    }

    @Test("DryingPreset temperatures",
          arguments: zip(
              PrinterCommand.DryingPreset.allCases,
              [55, 80, 65, 55, 80, 55]
          ))
    func dryingPresetTemps(preset: PrinterCommand.DryingPreset, expected: Int) {
        #expect(preset.temperature == expected)
    }

    // MARK: - Print Error Replies

    @Test("Error replies carry the code as a decimal string and the job id",
          arguments: [("resume", 0), ("stop", 1), ("ignore", 2)])
    func errorReplies(command: String, index: Int) {
        let commands: [PrinterCommand] = [
            .resumeAfterError(code: 0x0500_8062, jobId: "123"),
            .stopAfterError(code: 0x0500_8062, jobId: "123"),
            .ignoreError(code: 0x0500_8062, jobId: "123"),
        ]
        let printData = deserialize(commands[index])["print"] as? [String: Any]
        #expect(printData?["command"] as? String == command)
        #expect(printData?["err"] as? String == "83918946")
        #expect(printData?["param"] as? String == "reserve")
        #expect(printData?["job_id"] as? String == "123")
    }

    @Test("Idle ignore command")
    func ignoreIdleError() {
        let printData = deserialize(.ignoreIdleError(code: 0x0500_8062))["print"] as? [String: Any]
        #expect(printData?["command"] as? String == "idle_ignore")
        #expect(printData?["err"] as? String == "83918946")
        #expect(printData?["type"] as? Int == 0)
    }

    @Test("Clean print error command")
    func cleanPrintError() {
        let printData = deserialize(.cleanPrintError(code: 0x0500_8062, subtaskId: "456"))["print"] as? [String: Any]
        #expect(printData?["command"] as? String == "clean_print_error")
        #expect(printData?["print_error"] as? Int == 0x0500_8062)
        #expect(printData?["subtask_id"] as? String == "456")
    }

    @Test("Close error dialog is a system uiop with the hex code")
    func closeErrorDialog() {
        let dict = deserialize(.closeErrorDialog(code: 0x0500_8062))
        #expect(dict["print"] == nil)
        let systemData = dict["system"] as? [String: Any]
        #expect(systemData?["command"] as? String == "uiop")
        #expect(systemData?["name"] as? String == "print_error")
        #expect(systemData?["action"] as? String == "close")
        #expect(systemData?["type"] as? String == "dialog")
        #expect(systemData?["source"] as? Int == 1)
        #expect(systemData?["err"] as? String == "05008062")
    }

    @Test("AMS control command")
    func amsControl() {
        let printData = deserialize(.amsControl(.done))["print"] as? [String: Any]
        #expect(printData?["command"] as? String == "ams_control")
        #expect(printData?["param"] as? String == "done")
        #expect(printData?["mc_remind_disable"] == nil)
    }

    @Test("AMS control command with reminder disabled")
    func amsControlRemindDisable() {
        let printData = deserialize(.amsControl(.resume, remindDisable: true))["print"] as? [String: Any]
        #expect(printData?["param"] as? String == "resume")
        #expect(printData?["mc_remind_disable"] as? Bool == true)
    }

    @Test("Parameterless dialog commands",
          arguments: [("refresh_nozzle", 0), ("buzzer_ctrl", 1), ("auto_stop_ams_dry", 2), ("close_air_filt", 3)])
    func parameterlessCommands(command: String, index: Int) {
        let commands: [PrinterCommand] = [.refreshNozzle, .stopBuzzer, .autoStopAMSDrying, .disableAirPurification]
        let printData = deserialize(commands[index])["print"] as? [String: Any]
        #expect(printData?["command"] as? String == command)
    }

    @Test("Stop buzzer turns the buzzer off")
    func stopBuzzerMode() {
        let printData = deserialize(.stopBuzzer)["print"] as? [String: Any]
        #expect(printData?["mode"] as? Int == 0)
    }

    // MARK: - Helpers

    private func deserialize(_ command: PrinterCommand) -> [String: Any] {
        let data = command.payload()
        return try! JSONSerialization.jsonObject(with: data) as! [String: Any]
    }
}
