// ClaudeSwitcher: 前面の Terminal タブで動いている Claude Code のアカウントを
// メニューバーから切り替える。実際の処理は ~/.local/bin/ccx に委譲する。
import AppKit
import ServiceManagement

let ccxPath = NSHomeDirectory() + "/.local/bin/ccx"

struct CommandResult { let status: Int32; let output: String }

func runCcx(_ args: [String]) -> CommandResult {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/bin/zsh")
    p.arguments = [ccxPath] + args
    var env = ProcessInfo.processInfo.environment
    env["PATH"] = NSHomeDirectory() + "/.local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"
    p.environment = env
    let pipe = Pipe()
    p.standardOutput = pipe
    p.standardError = pipe
    do { try p.run() } catch { return CommandResult(status: -1, output: error.localizedDescription) }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    let out = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return CommandResult(status: p.terminationStatus, output: out)
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()
    private var current = ""
    /// 前面タブの状態（ccx status の結果: running / starting / none）
    private var state = "none"
    /// メニューを開いた時点の前面タブ（切替対象をこのタブに固定する）
    private var menuTty = ""
    /// 最後に前面タブで検出したアカウント（未検出なら `claude` = `ccx main` に合わせて main）
    private let lastKnownKey = "lastKnownAccount"
    private lazy var lastKnown = UserDefaults.standard.string(forKey: lastKnownKey) ?? "main"
    private var accounts: [(name: String, email: String)] = []
    private var timer: Timer?
    /// 前面タブの確認が実行中か（確認が重ならないようにする）
    private var refreshing = false
    /// 登録済みアカウント一覧を最後に取得した時刻（一覧はほぼ変わらないため間引いて取得する）
    private var accountsFetchedAt = Date.distantPast
    /// Terminal が前面にある間の確認間隔（タブ切替を素早く反映する）と、それ以外の間隔
    private let fastInterval: TimeInterval = 1
    private let slowInterval: TimeInterval = 5
    private let accountsInterval: TimeInterval = 30

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "person.crop.circle", accessibilityDescription: "Claude アカウント")
            image?.isTemplate = true
            button.image = image
            button.imagePosition = .imageLeading
            button.font = NSFont.menuBarFont(ofSize: 11)
        }
        menu.delegate = self
        statusItem.menu = menu
        refresh()
        // 1 秒ごとに起き、Terminal が前面なら毎回、それ以外は 5 秒ごとに確認する
        var elapsed: TimeInterval = 0
        timer = Timer.scheduledTimer(withTimeInterval: fastInterval, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            elapsed += self.fastInterval
            if Self.terminalIsFrontmost() || elapsed >= self.slowInterval {
                elapsed = 0
                self.refresh()
            }
        }
        timer?.tolerance = 0.2
        // アプリを切り替えた瞬間にも確認する（Terminal へ戻ったときなど）
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.refresh() }
    }

    private static func terminalIsFrontmost() -> Bool {
        return NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.Terminal"
    }

    /// 前面タブのアカウントと登録済みアカウントをバックグラウンドで取得してタイトルに反映する
    private func refresh(completion: (() -> Void)? = nil) {
        guard !refreshing else { completion?(); return }
        refreshing = true
        let needAccounts = accounts.isEmpty || Date().timeIntervalSince(accountsFetchedAt) >= accountsInterval
        DispatchQueue.global(qos: .utility).async {
            let status = Self.parseStatus(runCcx(["status"]))
            var parsed: [(String, String)]? = nil
            if needAccounts {
                let list = runCcx(["list", "--tsv"])
                parsed = list.output.split(separator: "\n").compactMap { line in
                    let cols = line.split(separator: "\t", maxSplits: 1).map(String.init)
                    return cols.count == 2 ? (cols[0], cols[1]) : nil
                }
            }
            DispatchQueue.main.async {
                if let parsed = parsed {
                    self.accounts = parsed.map { (name: $0.0, email: $0.1) }
                    self.accountsFetchedAt = Date()
                }
                self.apply(status)
                self.refreshing = false
                completion?()
            }
        }
    }

    /// `ccx status` の出力（tty \t 状態 \t アカウント）を解析する
    private static func parseStatus(_ r: CommandResult) -> (tty: String, state: String, account: String) {
        guard r.status == 0 else { return ("", "none", "") }
        // runCcx は前後の空白（タブを含む）を除去するため、空の列が欠けていても扱えるよう補う
        var cols = r.output.components(separatedBy: "\t")
        guard cols.count >= 2 else { return ("", "none", "") }
        while cols.count < 3 { cols.append("") }
        return (cols[0], cols[1], cols[2])
    }

    /// 取得した前面タブの状態をメニューバーの表示に反映する
    private func apply(_ status: (tty: String, state: String, account: String)) {
        state = status.state
        current = status.state == "running" ? status.account : ""
        if !current.isEmpty && current != lastKnown {
            lastKnown = current
            UserDefaults.standard.set(current, forKey: lastKnownKey)
        }
        switch state {
        case "running":
            statusItem.button?.title = " " + displayName(current)
        case "starting":
            // 起動中・フォルダの信頼確認中はアカウントを判定できないため、推測した名前は出さない
            statusItem.button?.title = " 確認中…"
        default:
            // 前面タブで Claude が動いていなくても、最後に検出したアカウント名を表示し続ける
            statusItem.button?.title = " " + displayName(lastKnown)
        }
    }

    /// メニューバー表示名（ccx の内部名は小文字。表記を変えたいものだけここで指定）
    /// Mac ごとに main のアカウントが異なる場合は UserDefaults で上書きする:
    ///   defaults write jp.co.withfox.ClaudeSwitcher displayNames -dict main WithFox
    private lazy var displayNames: [String: String] = {
        var names = ["main": "ALBONA", "withfox": "WithFox", "albona": "ALBONA"]
        if let overrides = UserDefaults.standard.dictionary(forKey: "displayNames") as? [String: String] {
            names.merge(overrides) { _, new in new }
        }
        return names
    }()

    private func displayName(_ name: String) -> String {
        return displayNames[name] ?? name.uppercased()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        // メニューを開いた時点の前面タブを取得して固定する（5 秒ごとの定期取得の結果は古い可能性がある）
        let status = Self.parseStatus(runCcx(["status"]))
        apply(status)
        menuTty = status.tty
        let header: String
        if state == "starting" {
            header = "前面のタブの Claude は起動中です（フォルダの信頼確認が表示されていないか確認してください）"
        } else if current.isEmpty {
            header = "前面の Terminal タブで Claude が動いていません（最後に使用: \(displayName(lastKnown))）"
        } else {
            let email = accounts.first { $0.name == current }?.email ?? ""
            header = "前面のタブ: \(displayName(current))（\(email)）"
        }
        let headerItem = NSMenuItem(title: header, action: nil, keyEquivalent: "")
        headerItem.isEnabled = false
        menu.addItem(headerItem)
        menu.addItem(.separator())

        for account in accounts where account.name != current {
            let item = NSMenuItem(title: "\(displayName(account.name)) に切り替え（\(account.email)）",
                                  action: current.isEmpty ? nil : #selector(switchAccount(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = account.name
            menu.addItem(item)
        }

        menu.addItem(.separator())
        let login = NSMenuItem(title: "ログイン時に起動", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        let quit = NSMenuItem(title: "終了", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)
    }

    @objc private func switchAccount(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String, !menuTty.isEmpty else { return }
        let tty = menuTty
        DispatchQueue.global(qos: .userInitiated).async {
            let result = runCcx(["tab-switch", "--tty", tty, name])
            DispatchQueue.main.async {
                if result.status != 0 { self.showError(result.output) }
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) { self.refresh() }
            }
        }
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            showError("ログイン項目の設定に失敗しました: \(error.localizedDescription)")
        }
    }

    private func showError(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "アカウントを切り替えできませんでした"
        alert.informativeText = message.replacingOccurrences(of: "ccx: ", with: "")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
