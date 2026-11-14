import Foundation

/// DLL overrides that onwin adds by itself when it starts a Windows installer of a known kind. They go into
/// WINEDLLOVERRIDES of that process only, so its child processes get them too, while other programs of the
/// space are not affected. The space's own overrides and the caller's `extraOverrides` win.
///
/// Clean-room rule (see AGENTS.md): every entry names its public source or onwin's own test.
public enum InstallerQuirks {
    /// Bytes of the installer read to recognise it: the NSIS stub with its resources (manifest, version info)
    /// is a few hundred KB; the compressed payload comes after it.
    static let headerBytes = 1 << 20

    /// NSIS installers: Wine's PowerShell is a stub (programs/powershell/main.c) that ignores the command
    /// and exits with 0. electron-builder ≤ 26 (the NSIS installer of most Electron apps) asks PowerShell
    /// whether the app is running and takes that 0 for «yes»: «Приложение … запущено», then «Не удалось
    /// закрыть …» with «Повтор» forever. With powershell.exe disabled, starting it fails, the installer
    /// treats PowerShell as missing and checks with tasklist, which works under Wine.
    /// Sources: electron-builder PR #10442 «detect Wine PowerShell stub before checking processes»
    /// (https://github.com/electron-userland/electron-builder/pull/10442, in 27.0.0-alpha.12, not in 26.x);
    /// onwin test, 15.11.2026, Apple M5 / macOS 26.5.1: doplan-setup-0.4.0.exe (electron-builder 26.18.0)
    /// loops without the override and installs with it.
    static let nsisOverrides = ["powershell.exe": ""]

    /// Overrides for a Wine command line (`WineRunner.command(for:)`): only when it starts an .exe that is
    /// an NSIS installer.
    public static func overrides(forWineArguments arguments: [String]) -> [String: String] {
        guard let first = arguments.first, first.hasPrefix("/"),
              URL(fileURLWithPath: first).pathExtension.lowercased() == "exe" else { return [:] }
        return isNSISInstaller(URL(fileURLWithPath: first)) ? nsisOverrides : [:]
    }

    /// True when the exe's manifest names the NSIS stub (`Nullsoft.NSIS.exehead`, written by makensis
    /// into every installer it builds).
    public static func isNSISInstaller(_ file: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return false }
        defer { try? handle.close() }
        guard let head = try? handle.read(upToCount: headerBytes) else { return false }
        return head.range(of: Data("Nullsoft.NSIS.exehead".utf8)) != nil
    }
}

extension WineRunner {
    /// `InstallerQuirks` overrides for a command, minus the DLLs the space overrides itself.
    func installerOverrides(for wineArguments: [String]) -> [String: String] {
        InstallerQuirks.overrides(forWineArguments: wineArguments).filter { space.config.dllOverrides[$0.key] == nil }
    }
}
