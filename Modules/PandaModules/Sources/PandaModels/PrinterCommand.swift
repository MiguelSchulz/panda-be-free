import Foundation

public enum PrinterCommand {
    case pause
    case resume
    case stop
    case printSpeed(SpeedLevel)
    case chamberLight(on: Bool)
    case airductMode(mode: Int)
    case gcodeLine(String)
    case startDrying(amsId: Int, temperature: Int, durationMinutes: Int, rotateTray: Bool)
    case stopDrying(amsId: Int)
    case amsFilamentSetting(amsId: Int, trayId: Int, trayInfoIdx: String, trayType: String,
                            trayColor: String, nozzleTempMin: Int, nozzleTempMax: Int)
    case getVersion
    case pushAll
    // Replies to print error dialogs; payloads follow Bambu Studio's MachineObject::command_hms_* and friends.
    case resumeAfterError(code: Int, jobId: String)
    case stopAfterError(code: Int, jobId: String)
    case ignoreError(code: Int, jobId: String)
    case ignoreIdleError(code: Int)
    case cleanPrintError(code: Int, subtaskId: String)
    case closeErrorDialog(code: Int)
    case amsControl(AMSControlAction, remindDisable: Bool = false)
    case refreshNozzle
    case stopBuzzer
    case autoStopAMSDrying
    case disableAirPurification

    public enum AMSControlAction: String, Sendable {
        case resume
        case done
        case abort
    }

    public enum DryingPreset: String, CaseIterable, Identifiable, Sendable {
        case pla = "PLA"
        case abs = "ABS"
        case petg = "PETG"
        case tpu = "TPU"
        case pa = "PA"
        case custom = "Custom"

        public var id: String {
            rawValue
        }

        public var label: LocalizedStringResource {
            switch self {
            case .pla: "PLA"
            case .abs: "ABS"
            case .petg: "PETG"
            case .tpu: "TPU"
            case .pa: "PA"
            case .custom: "Custom"
            }
        }

        public var temperature: Int {
            switch self {
            case .pla: 55
            case .abs: 80
            case .petg: 65
            case .tpu: 55
            case .pa: 80
            case .custom: 55
            }
        }

        public var durationMinutes: Int {
            switch self {
            case .pla: 480
            case .abs: 480
            case .petg: 480
            case .tpu: 480
            case .pa: 720
            case .custom: 480
            }
        }
    }

    public enum SpeedLevel: Int, CaseIterable, Identifiable, Sendable {
        case silent = 1
        case standard = 2
        case sport = 3
        case ludicrous = 4

        public var id: Int {
            rawValue
        }

        public var label: LocalizedStringResource {
            switch self {
            case .silent: "Silent"
            case .standard: "Standard"
            case .sport: "Sport"
            case .ludicrous: "Ludicrous"
            }
        }
    }

    public func payload(sequenceId: String = "0") -> Data {
        let dict: [String: Any] = switch self {
        case .pause:
            ["print": ["sequence_id": sequenceId, "command": "pause", "param": ""]]
        case .resume:
            ["print": ["sequence_id": sequenceId, "command": "resume", "param": ""]]
        case .stop:
            ["print": ["sequence_id": sequenceId, "command": "stop", "param": ""]]
        case let .printSpeed(level):
            ["print": ["sequence_id": sequenceId, "command": "print_speed", "param": "\(level.rawValue)"]]
        case let .chamberLight(on):
            ["system": [
                "sequence_id": sequenceId,
                "command": "ledctrl",
                "led_node": "chamber_light",
                "led_mode": on ? "on" : "off",
                "led_on_time": 500,
                "led_off_time": 500,
                "loop_times": 1,
                "interval_time": 1000,
            ]]
        case let .airductMode(mode):
            ["print": [
                "sequence_id": sequenceId,
                "command": "set_airduct",
                "modeId": mode,
                "submode": -1,
            ]]
        case let .gcodeLine(gcode):
            ["print": [
                "sequence_id": sequenceId,
                "command": "gcode_line",
                "param": gcode + "\n",
            ]]
        case let .startDrying(amsId, temperature, durationMinutes, rotateTray):
            ["print": [
                "sequence_id": sequenceId,
                "command": "ams_filament_drying",
                "ams_id": amsId,
                "temp": temperature,
                "cooling_temp": 45,
                "duration": durationMinutes / 60,
                "humidity": 0,
                "mode": 1,
                "rotate_tray": rotateTray,
            ] as [String: Any]]
        case let .stopDrying(amsId):
            ["print": [
                "sequence_id": sequenceId,
                "command": "ams_filament_drying",
                "ams_id": amsId,
                "temp": 0,
                "cooling_temp": 45,
                "duration": 0,
                "humidity": 0,
                "mode": 0,
                "rotate_tray": false,
            ] as [String: Any]]
        case let .amsFilamentSetting(amsId, trayId, trayInfoIdx, trayType,
                                     trayColor, nozzleTempMin, nozzleTempMax):
            ["print": [
                "sequence_id": sequenceId,
                "command": "ams_filament_setting",
                "ams_id": amsId,
                "tray_id": trayId,
                "tray_info_idx": trayInfoIdx,
                "tray_type": trayType,
                "tray_color": trayColor,
                "nozzle_temp_min": nozzleTempMin,
                "nozzle_temp_max": nozzleTempMax,
            ] as [String: Any]]
        case .getVersion:
            ["info": ["sequence_id": sequenceId, "command": "get_version"]]
        case .pushAll:
            ["pushing": ["sequence_id": sequenceId, "command": "pushall"]]
        case let .resumeAfterError(code, jobId):
            errorReply(command: "resume", code: code, jobId: jobId, sequenceId: sequenceId)
        case let .stopAfterError(code, jobId):
            errorReply(command: "stop", code: code, jobId: jobId, sequenceId: sequenceId)
        case let .ignoreError(code, jobId):
            errorReply(command: "ignore", code: code, jobId: jobId, sequenceId: sequenceId)
        case let .ignoreIdleError(code):
            ["print": [
                "sequence_id": sequenceId,
                "command": "idle_ignore",
                "err": "\(code)",
                "type": 0,
            ] as [String: Any]]
        case let .cleanPrintError(code, subtaskId):
            ["print": [
                "sequence_id": sequenceId,
                "command": "clean_print_error",
                "subtask_id": subtaskId,
                "print_error": code,
            ] as [String: Any]]
        case let .closeErrorDialog(code):
            ["system": [
                "sequence_id": sequenceId,
                "command": "uiop",
                "name": "print_error",
                "action": "close",
                "source": 1,
                "type": "dialog",
                "err": String(format: "%08X", code),
            ] as [String: Any]]
        case let .amsControl(action, remindDisable):
            ["print": ([
                "sequence_id": sequenceId,
                "command": "ams_control",
                "param": action.rawValue,
            ] as [String: Any]).merging(remindDisable ? ["mc_remind_disable": true] : [:]) { $1 }]
        case .refreshNozzle:
            ["print": ["sequence_id": sequenceId, "command": "refresh_nozzle"]]
        case .stopBuzzer:
            ["print": ["sequence_id": sequenceId, "command": "buzzer_ctrl", "mode": 0] as [String: Any]]
        case .autoStopAMSDrying:
            ["print": ["sequence_id": sequenceId, "command": "auto_stop_ams_dry"]]
        case .disableAirPurification:
            ["print": ["sequence_id": sequenceId, "command": "close_air_filt"]]
        }

        return try! JSONSerialization.data(withJSONObject: dict)
    }

    /// A safe description for logging (no sensitive data).
    public var logDescription: String {
        switch self {
        case .pause: "pause"
        case .resume: "resume"
        case .stop: "stop"
        case let .printSpeed(level): "printSpeed(\(level))"
        case let .chamberLight(on): "chamberLight(\(on ? "on" : "off"))"
        case let .airductMode(mode): "airductMode(\(mode))"
        case let .gcodeLine(gcode): "gcode(\(gcode))"
        case let .startDrying(amsId, temperature, durationMinutes, _):
            "startDrying(ams: \(amsId), temp: \(temperature), duration: \(durationMinutes)m)"
        case let .stopDrying(amsId): "stopDrying(ams: \(amsId))"
        case let .amsFilamentSetting(amsId, trayId, _, trayType, _, _, _):
            "amsFilamentSetting(ams: \(amsId), tray: \(trayId), type: \(trayType))"
        case .getVersion: "getVersion"
        case .pushAll: "pushAll"
        case let .resumeAfterError(code, _): "resumeAfterError(\(code))"
        case let .stopAfterError(code, _): "stopAfterError(\(code))"
        case let .ignoreError(code, _): "ignoreError(\(code))"
        case let .ignoreIdleError(code): "ignoreIdleError(\(code))"
        case let .cleanPrintError(code, _): "cleanPrintError(\(code))"
        case let .closeErrorDialog(code): "closeErrorDialog(\(code))"
        case let .amsControl(action, remindDisable): "amsControl(\(action.rawValue), remindDisable: \(remindDisable))"
        case .refreshNozzle: "refreshNozzle"
        case .stopBuzzer: "stopBuzzer"
        case .autoStopAMSDrying: "autoStopAMSDrying"
        case .disableAirPurification: "disableAirPurification"
        }
    }

    // Bambu Studio sends the code as a decimal string here, unlike the hex one in uiop.
    private func errorReply(command: String, code: Int, jobId: String, sequenceId: String) -> [String: Any] {
        ["print": [
            "sequence_id": sequenceId,
            "command": command,
            "err": "\(code)",
            "param": "reserve",
            "job_id": jobId,
        ]]
    }
}
