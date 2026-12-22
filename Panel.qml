import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Panel {
  id: root
  moduleName: "io.github.tonciz.agents-budget"
  ipcTarget: "io.github.tonciz.agents-budget"
  manageIpc: false

  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property color barBackground: bar ? bar.background : Commons.Color.bar.background
  readonly property color warning: Commons.Color.warning !== undefined ? Commons.Color.warning : fileWarning
  property color fileWarning: "#c8b45a"
  FileView {
    path: Commons.Color.currentThemePath + "/colors.toml"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      var match = text().match(/^\s*(?:yellow|color3)\s*=\s*["']?(#[0-9A-Fa-f]{6})/m)
      if (match) root.fileWarning = match[1]
    }
  }
  readonly property color surface: Commons.Color.popups.background
  readonly property color track: Style.selectedFillFor(foreground, Commons.Color.accent)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property int widthAnim: typeof Style.duration === "function" ? Style.duration(160) : 160

  readonly property var providers: usage.enabledProviders
  property string selectedProviderId: ""
  readonly property int providerIndex: {
    for (var i = 0; i < providers.length; i++)
      if (providers[i].providerId === selectedProviderId) return i
    return 0
  }
  readonly property var provider: providers.length > 0 ? providers[providerIndex] : null

  property string kbKey: ""
  property string kbDay: ""
  property bool kbRefused: false
  property bool kbHeld: false
  readonly property var kbStops: {
    var out = []
    if (providers.length > 1) out.push("prov")
    if (defaultIdFor(provider) !== "") out.push("star")
    if (budgetSection.visible) {
      out.push("graph", "days", "battery")
      if (batteryView) out.push("scaled")
      out.push("notify")
    }
    return out
  }
  readonly property var kbDays: panelTrack.budgetDays.filter(function(d) { return d.today || d.future })
  readonly property var kbDayRow: {
    for (var i = 0; i < kbDays.length; i++)
      if (kbDays[i].key === kbDay) return kbDays[i]
    return kbDays.length > 0 ? kbDays[0] : null
  }
  onKbStopsChanged: if (kbKey !== "" && kbStops.indexOf(kbKey) < 0)
    kbKey = kbKey === "scaled" && kbStops.indexOf("battery") >= 0 ? "battery" : ""

  function moveCursor(direction) {
    kbRefused = false
    if (kbStops.length === 0) { switchPanel(direction); return }
    var at = kbStops.indexOf(kbKey)
    kbKey = kbStops[at < 0 ? (direction > 0 ? 0 : kbStops.length - 1)
                           : (at + direction + kbStops.length) % kbStops.length]
    revealCursor()
  }

  function moveDay(direction) {
    kbRefused = false
    var at = 0
    for (var i = 0; i < kbDays.length; i++)
      if (kbDayRow && kbDays[i].key === kbDayRow.key) at = i
    if (kbDays.length > 0) kbDay = kbDays[clamp(at + direction, 0, kbDays.length - 1)].key
  }

  function toggleCursorDay() {
    if (kbDayRow) kbRefused = !panelTrack.toggleDayOff(kbDayRow)
  }

  function pressKey(action) {
    if (kbHeld) return
    kbHeld = true
    action()
  }

  function pressCursor() {
    if (kbKey === "star") makeDefault(provider)
    else if (kbKey === "graph") setGraphBalance(!graphBalance)
    else if (kbKey === "days") toggleCursorDay()
    else if (kbKey === "battery") setView(!batteryView, batteryScaled)
    else if (kbKey === "scaled") setView(batteryView, !batteryScaled)
    else if (kbKey === "notify") setNotifyBack(!notifyBack)
    else refreshNow()
  }

  function revealCursor() {
    var item = kbKey === "prov" ? providerSwitch : kbKey === "star" ? hero : kbKey === "battery" ? batteryToggle
      : kbKey === "notify" ? notifyToggle : kbKey === "scaled" ? scaledToggle : budgetGraph
    var top = item.mapToItem(column, 0, 0).y
    var max = Math.max(0, panelFlick.contentHeight - panelFlick.height)
    if (top < panelFlick.contentY) panelFlick.contentY = clamp(top - Style.space(8), 0, max)
    else if (top + item.height > panelFlick.contentY + panelFlick.height)
      panelFlick.contentY = clamp(top + item.height + Style.space(8) - panelFlick.height, 0, max)
  }

  property double nowMs: Date.now()

  readonly property var limits: limitWindows(provider)
  readonly property var models: modelRows(provider)
  readonly property var headline: bindingWindow(provider)
  readonly property var balance: provider ? (provider.balance || null) : null
  readonly property bool balanceAlarming: !!balance && balance.funded > 0
    && balance.remaining / balance.funded <= 0.1
  readonly property bool alarming: limits.some(function(w) { return !isModelScoped(w) && limitLevel(w) === 2 }) || balanceAlarming

  function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)) }
  function alpha(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }

  function selectProvider(index) {
    if (providers.length === 0) return
    var wrapped = ((index % providers.length) + providers.length) % providers.length
    selectedProviderId = providers[wrapped].providerId
  }

  function refreshNow() {
    usage.refreshAll(true)
  }

  function launchAgent() {
    if (root.bar) root.bar.run("omarchy-agent --pick")
    root.close()
  }

  function windowIsLong(text) {
    return text.indexOf("week") >= 0 || text.indexOf("7-day") >= 0 || text.indexOf("seven") >= 0
      || text.indexOf("month") >= 0 || text.indexOf("30-day") >= 0
  }

  function windowSpanMs(label) {
    var text = String(label || "").toLowerCase()
    if (text.indexOf("month") >= 0 || text.indexOf("30-day") >= 0) return 30 * 24 * 3600 * 1000
    if (windowIsLong(text)) return 7 * 24 * 3600 * 1000
    var hours = text.match(/(\d+)\s*-?\s*h(?:our)?\b/)
    if (hours) return Number(hours[1]) * 3600 * 1000
    var minutes = text.match(/(\d+)\s*-?\s*m(?:in(?:ute)?s?)?\b/)
    if (minutes) return Number(minutes[1]) * 60 * 1000
    return 0
  }

  function windowTitle(label) {
    var text = String(label || "").toLowerCase()
    if (text.indexOf("month") >= 0) return "Monthly"
    if (windowIsLong(text)) return "Weekly"
    if (text.indexOf("session") >= 0 || windowSpanMs(label) > 0) return "Session"
    var plain = String(label || "").replace(/\s*\(.*\)\s*/, "").trim()
    return plain === "" ? "Limit" : plain
  }

  function limitWindow(label, percent, resetAt, title) {
    var reset = new Date(String(resetAt || "")).getTime()
    var expired = isFinite(reset) && reset <= root.nowMs
    return {
      title: String(title || "") !== "" ? String(title) : windowTitle(label),
      percent: expired ? 0 : Number(percent),
      resetAt: expired ? "" : String(resetAt || ""),
      spanMs: windowSpanMs(label)
    }
  }

  function limitWindows(p) {
    if (!p) return []
    var out = []
    var list = p.limits || []
    for (var i = 0; i < list.length; i++) {
      var entry = list[i] || {}
      var percent = Number(entry.percent)
      if (percent >= 0) out.push(limitWindow(entry.label, percent, entry.resetsAt, entry.title))
    }
    return out
  }

  function isModelScoped(w) {
    if (!w) return false
    var t = w.title
    return t !== "Session" && t !== "Weekly" && t !== "Monthly" && t !== "Limit"
  }

  function bindingWindow(p) {
    var windows = limitWindows(p)
    var best = null
    for (var pass = 0; pass < 2 && !best; pass++) {
      for (var i = 0; i < windows.length; i++) {
        if (pass === 0 && isModelScoped(windows[i])) continue
        if (!best || windows[i].percent > best.percent) best = windows[i]
      }
    }
    return best
  }

  function cappedScoped(p) {
    return limitWindows(p).filter(function(w) { return isModelScoped(w) && limitLevel(w) >= 1 })
  }

  function scopedName(w) {
    return String(w.title).replace(/\s+(Weekly|Monthly|Session)$/, "")
  }

  function limitLevel(w) {
    if (!w || !(w.percent >= 0)) return 0
    var session = w.title === "Session"
    if (w.percent >= (session ? 0.8 : 0.9)) return 2
    if (w.percent >= (session ? 0.7 : 0.85)) return 1
    return 0
  }

  function limitColor(w, normal) {
    var level = limitLevel(w)
    return level === 2 ? root.urgent : level === 1 ? root.warning : normal
  }

  readonly property string budgetDir: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy/agents/"

  onClaudeProviderChanged: {
    budgetAll.recordBudget()
    budgetScoped.recordBudget()
    claudeSettings.reload()
    agentFile.reload()
  }
  onCodexProviderChanged: budgetCodex.recordBudget()

  WeekHistory { id: claudeHistory; path: root.budgetDir + "budget-history.json" }
  WeekHistory { id: codexHistory; path: root.budgetDir + "budget-codex-history.json" }

  function pastWeekLabel(week, track) {
    var lastReset = new Date(track.budgetState.reset).getTime() - 7 * 86400000
    var at = new Date(week.reset).getTime()
    if (Math.abs(at - lastReset) <= 86400000) return "Last week"
    var d = new Date(at)
    return "Week to " + ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"][d.getMonth()] + " " + d.getDate()
  }

  BudgetTrack {
    id: budgetAll
    onWeekEnded: function(week) { claudeHistory.keep(week) }
    source: root.claudeWeekly
    planLabel: root.claudePlan
    planAt: root.claudePlanAt
    path: root.budgetDir + "budget" + root.claudeAccountTag + ".json"
  }

  BudgetTrack {
    id: budgetScoped
    source: root.scopedWindow
    planLabel: root.claudePlan
    planAt: root.claudePlanAt
    path: root.scopedSlug !== "" ? root.budgetDir + "budget-" + root.scopedSlug.replace(/[^a-z0-9]+/g, "-") + root.claudeAccountTag + ".json" : ""
  }

  BudgetTrack {
    id: budgetCodex
    onWeekEnded: function(week) { codexHistory.keep(week) }
    source: root.codexWeekly
    planLabel: root.codexProvider ? String(root.codexProvider.tierLabel || "") : ""
    planAt: root.codexProvider ? String(root.codexProvider.updatedAt || "") : ""
    path: root.budgetDir + "budget-codex" + root.codexAccountTag + ".json"
  }

  readonly property string claudeAccountTag: claudeProvider && claudeProvider.accountTag ? "-account-" + claudeProvider.accountTag : ""
  readonly property string codexAccountTag: codexProvider && codexProvider.accountTag ? "-account-" + codexProvider.accountTag : ""
  readonly property string claudePlan: claudeProvider ? String(claudeProvider.tierLabel || "") : ""
  readonly property string claudePlanAt: claudeProvider ? String(claudeProvider.updatedAt || "") : ""

  readonly property string claudeSettingsPath: (Quickshell.env("CLAUDE_CONFIG_DIR") || Quickshell.env("HOME") + "/.claude") + "/settings.json"
  property string defaultModel: ""

  FileView {
    id: claudeSettings
    path: root.claudeSettingsPath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try { root.defaultModel = String(JSON.parse(text()).model || "") } catch (e) {}
    }
  }

  readonly property bool useScoped: !!scopedWindow && scopedSlug !== ""
    && defaultModel.toLowerCase().indexOf(scopedSlug) >= 0
  readonly property var claudeTrack: useScoped ? budgetScoped : budgetAll
  function trackFor(id) { return id === "codex" ? budgetCodex : id === "claude" ? claudeTrack : null }

  readonly property bool pillScoped: pillId === "claude" && useScoped
  readonly property var activeWeekly: pillScoped ? scopedWindow : weeklyWindow
  readonly property var budgetToday: trackFor(pillId).budgetToday

  readonly property string panelId: provider ? provider.providerId : ""
  readonly property var panelTrack: trackFor(panelId) || budgetAll
  readonly property var panelToday: trackFor(panelId) ? panelTrack.budgetToday : null
  readonly property bool panelScoped: panelId === "claude" && useScoped
  readonly property var panelHistory: panelId === "codex" ? codexHistory : claudeHistory
  readonly property var panelBaseTrack: panelId === "codex" ? budgetCodex : budgetAll

  function dateKey(ms) {
    var d = new Date(ms)
    return d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-" + String(d.getDate()).padStart(2, "0")
  }

  function budgetBounds(resetMs) {
    var out = [resetMs]
    for (var i = 1; i <= 7; i++) {
      var d = new Date(resetMs)
      d.setDate(d.getDate() - i)
      out.unshift(d.getTime())
    }
    return out
  }

  function budgetIndex(bounds, ms) {
    for (var i = 0; i < 7; i++)
      if (ms < bounds[i + 1]) return i
    return 6
  }

  function budgetKey(bounds, index) {
    var reset = new Date(Math.round(bounds[7] / 60000) * 60000)
    var late = reset.getHours() * 60 + reset.getMinutes() >= 12 * 60
    var back = (late ? 0 : 1) + 6 - index
    return dateKey(new Date(reset.getFullYear(), reset.getMonth(), reset.getDate() - back, 12).getTime())
  }

  function budgetPercent(fraction) {
    var v = Math.round(fraction * 1000) / 10
    return (v % 1 === 0 ? v.toFixed(0) : v.toFixed(1)) + "%"
  }

  function resetMsFor(w) {
    if (!w || w.resetAt === "") return -1
    var ms = new Date(w.resetAt).getTime()
    return isFinite(ms) ? ms - root.nowMs : -1
  }

  function clockTime(ms) {
    var d = new Date(Math.round(ms / 60000) * 60000)
    var day = dateKey(d.getTime())
    return (day === dateKey(root.nowMs) ? "" : dayName(day) + " ")
      + String(d.getHours()).padStart(2, "0") + ":" + String(d.getMinutes()).padStart(2, "0")
  }

  function elapsedFor(w) {
    if (!w || isModelScoped(w) || !(w.spanMs > 0)) return -1
    var left = resetMsFor(w)
    return left > 0 ? clamp(1 - left / w.spanMs, 0, 1) : -1
  }

  function formatDuration(ms) {
    if (!(ms > 0)) return "now"
    var minutes = Math.floor(ms / 60000)
    var hours = Math.floor(minutes / 60)
    var days = Math.floor(hours / 24)
    if (days > 0) return days + "d " + (hours % 24) + "h"
    if (hours > 0) return hours + "h " + (minutes % 60) + "m"
    return Math.max(1, minutes) + "m"
  }

  function pillDuration(ms) {
    var m = Math.max(0, Math.floor(ms / 60000))
    return Math.floor(m / 60) + "h" + String(m % 60).padStart(2, "0")
  }

  function currencyPrefix(currency) {
    var code = String(currency || "USD").toUpperCase()
    if (code === "USD") return "$"
    if (code === "EUR") return "€"
    if (code === "GBP") return "£"
    return code + " "
  }

  function formatMoney(value, currency) {
    var amount = Number(value)
    if (!isFinite(amount)) amount = 0
    return currencyPrefix(currency) + amount.toFixed(2)
  }

  function balanceDetailText(b) {
    if (!b || !(b.funded > 0)) return ""
    var text = formatMoney(b.spent, b.currency) + " spent of " + formatMoney(b.funded, b.currency) + " funded"
    if (b.estimated) text += " · estimated"
    return text
  }

  function heroMeta(p) {
    if (!p) return ""
    if (String(p.usageStatusText || "") !== "") return p.usageStatusText
    var tier = String(p.tierLabel || "")
    if (tier === "") return "Subscription"
    return tier.charAt(0).toUpperCase() + tier.slice(1)
  }

  function todayDate() {
    var now = new Date(root.nowMs)
    return now.getFullYear()
      + "-" + String(now.getMonth() + 1).padStart(2, "0")
      + "-" + String(now.getDate()).padStart(2, "0")
  }

  function dayName(date) {
    var parsed = new Date(String(date || "") + "T00:00:00")
    if (isNaN(parsed.getTime())) return String(date || "")
    return ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][parsed.getDay()]
  }

  function dayLabel(date, today) {
    if (today) return "Today"
    return dayName(date)
  }

  function dayTooltip(day, today) {
    if (!day) return ""
    var parsed = new Date(String(day.date) + "T00:00:00")
    var label = isNaN(parsed.getTime())
      ? String(day.date)
      : dayName(day.date) + " " + (parsed.getMonth() + 1) + "/" + parsed.getDate()
    var text = label + " · " + usage.formatTokenCount(Number(day.messageCount || 0)) + " tokens"
    if (today && provider && provider.hasPromptStats !== false)
      text += " · " + Number(provider.todayPrompts || 0) + " prompts · "
        + Number(provider.todaySessions || 0) + " sessions"
    return text
  }

  function weekPeak(p) {
    var days = p ? (p.recentDays || []) : []
    var peak = 0
    for (var i = 0; i < days.length; i++) peak = Math.max(peak, Number(days[i].messageCount || 0))
    return peak
  }

  function modelRows(p) {
    var usageByModel = p ? (p.modelUsage || {}) : {}
    var rows = []
    for (var id in usageByModel) {
      var bucket = usageByModel[id] || {}
      var input = Number(bucket.inputTokens || 0)
      var output = Number(bucket.outputTokens || 0)
      var cacheRead = Number(bucket.cacheReadInputTokens || 0)
      var cacheWrite = Number(bucket.cacheCreationInputTokens || 0)
      rows.push({
        name: usage.friendlyModelName(id),
        total: input + output + cacheRead + cacheWrite,
        input: input,
        output: output,
        cacheRead: cacheRead,
        cacheWrite: cacheWrite
      })
    }
    rows.sort(function(a, b) { return b.total - a.total })
    return rows.slice(0, 4)
  }

  function modelTooltip(row) {
    if (!row) return ""
    return "In " + usage.formatTokenCount(row.input)
      + " · out " + usage.formatTokenCount(row.output)
      + " · cache read " + usage.formatTokenCount(row.cacheRead)
      + " · cache write " + usage.formatTokenCount(row.cacheWrite)
  }

  function footerText() {
    if (usage.syncStatusText !== "") return usage.syncStatusText
    if (provider && provider.syncEnabled && provider.syncDeviceCount > 0)
      return "Merged from " + provider.syncDeviceCount + " device" + (provider.syncDeviceCount === 1 ? "" : "s")
    return ""
  }

  function colorChannelLuminance(value) {
    var channel = Number(value)
    if (!isFinite(channel)) return 0
    return channel <= 0.03928 ? channel / 12.92 : Math.pow((channel + 0.055) / 1.055, 2.4)
  }

  function colorLuminance(color) {
    return 0.2126 * colorChannelLuminance(color.r)
      + 0.7152 * colorChannelLuminance(color.g)
      + 0.0722 * colorChannelLuminance(color.b)
  }

  function iconCandidatesForProvider(p, surfaceColor) {
    if (!p) return []
    var candidates = []
    if (colorLuminance(surfaceColor || Commons.Color.background) >= 0.5)
      candidates.push(Qt.resolvedUrl("assets/" + p.providerId + "-light.svg"))
    candidates.push(Qt.resolvedUrl("assets/" + p.providerId + ".svg"))
    return candidates
  }

  visible: providers.length > 0
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onProviderIndexChanged: if (panelFlick) panelFlick.contentY = 0
  onOpenedChanged: if (opened) {
    kbKey = ""
    kbDay = ""
    kbRefused = false
    kbHeld = false
    nowMs = Date.now()
    if (panelFlick) panelFlick.contentY = 0
    openRefresh.restart()
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  Timer {
    id: openRefresh
    interval: typeof Style.duration === "function" ? Math.max(16, Style.duration(220)) : 220
    onTriggered: if (root.opened) usage.refreshLimits()
  }

  Main {
    id: usage
    settings: root.settings
  }

  IpcHandler {
    target: root.ipcTarget
    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    function refresh(): string { root.refreshNow(); return "ok" }
    function next(): string { root.selectProvider(root.providerIndex + 1); return "ok" }
  }

  function providerById(id) {
    for (var i = 0; i < providers.length; i++)
      if (providers[i].providerId === id) return providers[i]
    return null
  }
  readonly property var claudeProvider: providerById("claude")
  readonly property var codexProvider: providerById("codex")
  readonly property var claudeLimits: limitWindows(claudeProvider)
  readonly property var codexLimits: limitWindows(codexProvider)

  readonly property string agentDefaultPath: Quickshell.env("HOME") + "/.config/omarchy/defaults/agent"
  property string defaultAgent: ""
  FileView {
    id: agentFile
    path: root.agentDefaultPath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.defaultAgent = text().trim()
    onLoadFailed: root.defaultAgent = ""
  }
  readonly property string pillId: defaultAgent === "codex" ? "codex" : "claude"

  function defaultIdFor(p) {
    var id = p ? String(p.providerId || "") : ""
    return ["claude", "codex", "opencode"].indexOf(id) >= 0 ? id : ""
  }
  function makeDefault(p) {
    var id = defaultIdFor(p)
    if (id === "" || defaultAgent === id || selectDefault.running) return
    defaultAgent = id
    selectDefault.command = ["sh", "-c",
      'b=$(command -v omarchy-default-agent) && grep -q -e "--select" "$b" && exec "$b" --select "$1"; '
      + 'd="$HOME/.config/omarchy/defaults"; mkdir -p "$d" && printf "%s\\n" "$1" > "$d/agent"', "sh", id]
    selectDefault.running = true
  }
  Process {
    id: selectDefault
    onExited: agentFile.reload()
  }
  readonly property string pillName: pillId === "codex" ? "Codex" : "Claude"
  readonly property var pillProvider: pillId === "codex" ? codexProvider : claudeProvider
  readonly property var pillLimits: pillId === "codex" ? codexLimits : claudeLimits

  function findWindow(list, title) {
    for (var i = 0; i < list.length; i++)
      if (list[i].title === title) return list[i]
    return null
  }

  readonly property var sessionWindow: findWindow(pillLimits, "Session")
  readonly property var weeklyWindow: findWindow(pillLimits, "Weekly")
  readonly property var claudeWeekly: findWindow(claudeLimits, "Weekly")
  readonly property var codexWeekly: findWindow(codexLimits, "Weekly")
  readonly property var scopedWindow: {
    for (var i = 0; i < claudeLimits.length; i++)
      if (isModelScoped(claudeLimits[i])) return claudeLimits[i]
    return null
  }
  readonly property string scopedSlug: scopedWindow ? scopedName(scopedWindow).toLowerCase() : ""
  function noticeFor(p) {
    var status = p ? String(p.usageStatusText || "") : ""
    if (status === "Limits paused") return "paused"
    if (status === "Sign-in expired" || status === "Waiting for auth") return "sign in"
    return ""
  }
  readonly property string authNotice: noticeFor(pillProvider)
  function isOut(w) { return !!w && !isModelScoped(w) && w.percent >= 0.995 }
  readonly property bool usageOut: pillLimits.some(function(w) { return root.isOut(w) })
  function pillColor(w, normal) {
    return isOut(w) ? root.urgent : limitLevel(w) >= 1 ? root.warning : normal
  }
  readonly property bool showGlance: !button.vertical && (!!sessionWindow || !!activeWeekly || authNotice !== "")

  readonly property string viewPath: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy/agents/view.json"
  property bool batteryView: false
  property bool batteryScaled: false
  property bool notifyBack: false
  property bool viewRead: false

  FileView {
    id: viewFile
    path: root.viewPath
    watchChanges: true
    atomicWrites: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try {
        var parsed = JSON.parse(text())
        if (!root.viewRead) {
          root.batteryView = !!parsed.battery
          root.batteryScaled = !!parsed.scaled
          root.graphBalance = parsed.graph === "balance"
        }
        root.notifyBack = parsed.notifyBack === true
        root.viewRead = true
      } catch (e) {}
    }
  }

  property bool graphBalance: false

  function setView(battery, scaled) {
    batteryView = battery
    batteryScaled = scaled
    writeView()
  }

  function setGraphBalance(on) {
    graphBalance = on
    writeView()
  }

  function setNotifyBack(on) {
    notifyBack = on
    writeView()
  }

  property var outWindows: ({})
  readonly property bool waitingBack: Object.keys(outWindows).length > 0
  onClaudeLimitsChanged: checkBack()
  onCodexLimitsChanged: checkBack()
  onAuthNoticeChanged: checkBack()

  function checkBack() {
    var out = {}
    for (var t in outWindows) out[t] = outWindows[t]
    var sent = []
    var agents = [{ id: "claude", name: "Claude", list: claudeLimits, p: claudeProvider },
                  { id: "codex", name: "Codex", list: codexLimits, p: codexProvider }]
    for (var a = 0; a < agents.length; a++) {
      var ag = agents[a]
      for (var i = 0; i < ag.list.length; i++)
        if (isOut(ag.list[i])) out[ag.id + "|" + ag.list[i].title] = new Date(ag.list[i].resetAt).getTime()
      if (noticeFor(ag.p) === "sign in") continue
      var keys = Object.keys(out).filter(function(k) { return k.indexOf(ag.id + "|") === 0 })
      if (keys.length === 0) continue
      var list = ag.list
      var back = keys.every(function(k) {
        var w = root.findWindow(list, k.slice(k.indexOf("|") + 1))
        return w ? !root.isOut(w) : out[k] <= root.nowMs
      })
      if (!back) continue
      keys.forEach(function(k) { delete out[k] })
      sent.push({ name: ag.name, titles: keys.map(function(k) { return k.slice(k.indexOf("|") + 1) }) })
    }
    outWindows = out
    if (sent.length === 0 || !notifyBack || (root.QsWindow.window && root.QsWindow.window.screen !== Quickshell.screens[0])) return
    sent.forEach(function(s) {
      var titles = s.titles
      Quickshell.execDetached(["notify-send", "-a", "Agents", s.name + " is back",
        titles.length > 1 ? titles.slice(0, -1).join(", ") + " and " + titles[titles.length - 1] + " limits have reset"
                          : titles[0] + " limit has reset"])
    })
  }

  function writeView() {
    viewFile.setText(JSON.stringify({ battery: batteryView, scaled: batteryScaled,
                                      graph: graphBalance ? "balance" : "today", notifyBack: notifyBack }, null, 2) + "\n")
  }

  readonly property bool showBattery: batteryView && !!budgetToday
  readonly property bool batteryOver: !!budgetToday && budgetToday.over
  readonly property real batteryLeft: budgetToday ? budgetToday.cap - budgetToday.total : 0
  readonly property real batteryFraction: budgetToday && budgetToday.budget > 0
    ? clamp(batteryLeft / budgetToday.budget, 0, 1) : 0
  readonly property string batteryText: !budgetToday ? ""
    : batteryOver ? budgetPercent(-batteryLeft)
    : batteryScaled ? String(Math.round(batteryFraction * 100))
    : budgetPercent(batteryLeft)

  readonly property real sessionSpanMs: 5 * 3600 * 1000
  readonly property bool showSessionStrip: showBattery && !!sessionWindow && sessionWindow.resetAt !== ""
  readonly property real sessionElapsed: {
    var ms = resetMsFor(sessionWindow)
    return ms > 0 ? clamp(1 - ms / sessionSpanMs, 0, 1) : 0
  }

  property var sessionSamples: []
  readonly property real burnSpanMs: 15 * 60 * 1000

  onSessionWindowChanged: {
    var w = sessionWindow
    if (!w || w.resetAt === "") { sessionSamples = []; return }
    var list = sessionSamples
    var last = list.length > 0 ? list[list.length - 1] : null
    if (last && last.id !== pillId) { list = []; last = null }
    if (last && w.percent < last.p) list = []
    else if (last && w.percent === last.p && nowMs - last.t < 20000) return
    list = list.filter(function(s) { return nowMs - s.t <= burnSpanMs })
    list.push({ t: nowMs, p: w.percent, id: pillId })
    sessionSamples = list
  }

  readonly property int burnLevel: {
    var list = sessionSamples
    if (list.length < 2) return 0
    var first = list[0], last = list[list.length - 1]
    if (last.t - first.t < 5 * 60 * 1000) return 0
    var rate = Math.max(0, last.p - first.p) / (last.t - first.t)
    var left = resetMsFor(sessionWindow)
    if (left <= 0 || last.p >= 1) return rate > 0 ? 3 : 0
    var ratio = rate / ((1 - last.p) / left)
    return ratio >= 2 ? 3 : ratio >= 1.4 ? 2 : ratio >= 1.1 ? 1
      : ratio >= 0.8 ? 0 : ratio >= 0.5 ? -1 : ratio >= 0.2 ? -2 : -3
  }
  readonly property int stripLevel: Math.max(isOut(sessionWindow) ? 2 : Math.min(1, limitLevel(sessionWindow)), burnLevel >= 3 ? 2 : burnLevel === 2 ? 1 : 0)
  readonly property color stripColor: stripLevel === 2 ? urgent : stripLevel === 1 ? warning : button.foreground

  Timer {
    interval: 30000
    running: root.opened || root.showGlance || root.waitingBack
    repeat: true
    onTriggered: { root.nowMs = Date.now(); agentFile.reload() }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󱚣"
    labelVisible: !root.showGlance
    fontSize: Style.bar.iconFont
    fixedWidth: root.showGlance ? pillMark.width + Style.space(4) + pill.width + Style.space(10) : (vertical ? -1 : Style.bar.iconSlot)
    fixedHeight: vertical ? Style.bar.iconSlot : -1
    active: root.alarming
    tooltipText: !root.showGlance ? "" : root.pillName + (root.authNotice !== "" ? "" : " · "
      + (!root.budgetToday ? ""
        : root.batteryOver ? root.budgetPercent(-root.batteryLeft) + " over today's budget · "
        : root.showBattery && root.batteryScaled ? root.batteryText + " of 100 left of today's budget ("
          + root.budgetPercent(Math.max(0, root.batteryLeft)) + " of the week) · "
        : root.budgetPercent(Math.max(0, root.batteryLeft)) + " left today · ")
        + "middle click: " + (root.showBattery ? "5h and week" : "today's budget"))
    onPressed: function(buttonCode) {
      if (buttonCode === Qt.RightButton) root.launchAgent()
      else if (buttonCode === Qt.MiddleButton) root.setView(!root.batteryView, root.batteryScaled)
      else root.toggle()
    }

    Item {
      id: pillMark
      visible: root.showGlance
      readonly property var candidates: root.iconCandidatesForProvider(root.pillProvider, root.barBackground)
      property string candidatesKey: candidates.join("\n")
      property int candidateIndex: 0
      onCandidatesKeyChanged: candidateIndex = 0
      width: Style.space(14)
      height: width
      anchors.verticalCenter: parent.verticalCenter
      anchors.right: pill.left
      anchors.rightMargin: Style.space(4)

      Image {
        anchors.fill: parent
        source: pillMark.candidateIndex < pillMark.candidates.length ? pillMark.candidates[pillMark.candidateIndex] : ""
        sourceSize.width: pillMark.width * 2
        sourceSize.height: pillMark.height * 2
        fillMode: Image.PreserveAspectFit
        onStatusChanged: if (status === Image.Error && pillMark.candidateIndex < pillMark.candidates.length)
          Qt.callLater(function() { pillMark.candidateIndex++ })
      }
    }

    Item {
      id: pill
      visible: root.showGlance
      anchors.verticalCenter: parent.verticalCenter
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.horizontalCenterOffset: (pillMark.width + Style.space(4)) / 2
      width: Style.space(112)
      height: root.pillHalfHeight * 2 + pillDivider.height
      layer.enabled: true
      layer.effect: MultiEffect {
        maskEnabled: true
        maskSource: pillMask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1.0
      }

      Column {
        anchors.fill: parent
        visible: !root.showBattery && root.authNotice === ""

        PillHalf {
          window: root.sessionWindow
          label: { var ms = root.resetMsFor(root.sessionWindow); return ms > 0 ? root.pillDuration(ms) : "5h" }
        }
        Rectangle {
          id: pillDivider
          width: pill.width
          height: 1
          color: root.barBackground
        }
        PillHalf { window: root.activeWeekly; label: root.pillScoped ? root.scopedSlug : "week" }
      }

      Item {
        id: battery
        width: parent.width
        height: parent.height - (root.showSessionStrip ? sessionStrip.height + 1 : 0)
        visible: root.showBattery && root.authNotice === ""
        readonly property string label: root.batteryOver ? "+" + root.batteryText : root.batteryText

        Rectangle {
          anchors.fill: parent
          color: root.track
        }

        BatteryText { color: (root.batteryOver && !root.pillScoped) || root.usageOut ? root.urgent : button.foreground }

        Item {
          id: batteryFill
          height: parent.height
          width: parent.width * root.batteryFraction
          x: parent.width - width
          clip: true

          Behavior on width {
            NumberAnimation { duration: root.widthAnim; easing.type: Easing.OutCubic }
          }

          Item {
            x: -batteryFill.x
            width: battery.width
            height: battery.height

            Rectangle {
              anchors.fill: parent
              color: button.foreground
            }

            BatteryText { color: root.usageOut ? root.urgent : root.barBackground }
          }
        }
      }

      Rectangle {
        id: sessionStrip
        visible: root.showSessionStrip && root.authNotice === ""
        anchors.bottom: parent.bottom
        width: parent.width
        height: Style.space(6)
        color: root.track

        Canvas {
          id: sessionFill
          anchors.fill: parent
          readonly property int count: Math.abs(root.burnLevel)
          readonly property real depth: height * 0.45
          readonly property real step: height * 0.8
          property real head: width * root.clamp(root.sessionWindow ? root.sessionWindow.percent : 0, 0, 1)

          Behavior on head {
            NumberAnimation { duration: root.widthAnim; easing.type: Easing.OutCubic }
          }

          onHeadChanged: requestPaint()
          onWidthChanged: requestPaint()
          Connections {
            target: root
            function onBurnLevelChanged() { sessionFill.requestPaint() }
            function onStripColorChanged() { sessionFill.requestPaint() }
            function onBarBackgroundChanged() { sessionFill.requestPaint() }
          }

          onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            var h = height, half = h / 2, d = depth
            var dir = root.burnLevel > 0 ? 1 : root.burnLevel < 0 ? -1 : 0
            var end = dir === 0 ? sessionFill.head : Math.max(sessionFill.head, Style.space(7) + d + count * step)
            if (end <= 0) return

            ctx.fillStyle = root.stripColor
            ctx.beginPath()
            ctx.moveTo(0, 0)
            if (dir > 0) { ctx.lineTo(end - d, 0); ctx.lineTo(end, half); ctx.lineTo(end - d, h) }
            else if (dir < 0) { ctx.lineTo(end, 0); ctx.lineTo(end - d, half); ctx.lineTo(end, h) }
            else { ctx.lineTo(end, 0); ctx.lineTo(end, h) }
            ctx.lineTo(0, h)
            ctx.closePath()
            ctx.fill()

            ctx.strokeStyle = root.barBackground
            ctx.lineWidth = 1.5
            for (var i = 1; i <= count; i++) {
              var o = end - i * step
              ctx.beginPath()
              if (dir > 0) { ctx.moveTo(o - d, 0); ctx.lineTo(o, half); ctx.lineTo(o - d, h) }
              else { ctx.moveTo(o, 0); ctx.lineTo(o - d, half); ctx.lineTo(o, h) }
              ctx.stroke()
            }
          }
        }

        Rectangle {
          visible: root.burnLevel === 0
          x: Math.round(parent.width * root.sessionElapsed) - 1
          width: 2
          height: parent.height
          color: root.barBackground
        }
      }

      Rectangle {
        anchors.fill: parent
        visible: root.authNotice !== ""
        color: root.track

        Text {
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: "󱦃 " + root.authNotice
          color: root.warning
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: true
        }
      }

      Rectangle {
        id: pillMask
        anchors.fill: parent
        radius: height / 2
        visible: false
        layer.enabled: true
      }
    }
  }

  readonly property int pillHalfHeight: Style.space(9)
  readonly property int pillPadding: Style.space(9)

  component BudgetTrack: Item {
    id: track
    property var source: null
    property string path: ""
    property string planLabel: ""
    property string planAt: ""

    property var budgetState: ({ reset: "", days: {}, off: [] })
    property bool budgetLoaded: false
    signal weekEnded(var week)

    function weekSummary(now) {
      var end = new Date(budgetState.reset).getTime()
      if (!isFinite(end) || end > now) return null
      var bounds = root.budgetBounds(end)
      var shares = budgetShares(bounds)
      var used = -1, over = 0
      for (var i = 0; i < 7; i++) {
        var entry = budgetState.days[root.budgetKey(bounds, i)]
        if (!entry) continue
        used = Math.max(used, entry.last)
        if (entry.last - entry.start > shares[i] + 0.0005) over++
      }
      return used < 0 ? null : { reset: budgetState.reset, used: used, over: over,
                                 off: (budgetState.off || []).length, plan: String(budgetState.plan || "") }
    }

    FileView {
      id: budgetFile
      path: track.path
      watchChanges: true
      onFileChanged: reload()
      atomicWrites: true
      printErrors: false
      onLoaded: {
        var raw = text()
        var good = false
        try {
          var parsed = JSON.parse(raw)
          if (parsed && parsed.days && typeof parsed.days === "object" && Array.isArray(parsed.off || [])) { track.budgetState = parsed; good = true }
        } catch (e) {}
        if (!good && raw.trim() !== "") damagedFile.setText(raw)
        if (track.budgetLoaded) return
        track.budgetLoaded = true
        track.recordBudget()
      }
      onLoadFailed: function(error) {
        if (error !== FileViewError.FileNotFound) return
        track.budgetLoaded = true
        track.recordBudget()
      }
    }

    FileView {
      id: damagedFile
      path: track.path === "" ? "" : track.path + ".bad"
      preload: false
      watchChanges: false
      atomicWrites: true
      printErrors: false
    }

    onSourceChanged: Qt.callLater(recordBudget)
    onPathChanged: { budgetLoaded = false; budgetState = { reset: "", days: {}, off: [] } }

    function recordBudget() {
      var w = track.source
      if (!budgetLoaded || !w || w.resetAt === "") return
      var reset = new Date(w.resetAt).getTime()
      if (!isFinite(reset)) return
      var bounds = root.budgetBounds(reset)
      var now = Date.now()
      var index = root.budgetIndex(bounds, now)
      var fresh = !budgetState.reset || Math.abs(new Date(budgetState.reset).getTime() - reset) > 3600000
      var ended = fresh ? weekSummary(now) : null
      if (ended) weekEnded(ended)
      var days = {}
      if (!fresh) {
        for (var i = 0; i < 7; i++) {
          var k = root.budgetKey(bounds, i)
          if (budgetState.days[k]) days[k] = budgetState.days[k]
        }
      }
      var weekKeys = []
      for (var wk = 0; wk < 7; wk++) weekKeys.push(root.budgetKey(bounds, wk))
      var off = (budgetState.off || []).filter(function(k) { return weekKeys.indexOf(k) >= 0 })
      var key = root.budgetKey(bounds, index)
      var storedPlan = String(budgetState.plan || "")
      var pending = String(budgetState.planNext || "")
      var pendingAt = String(budgetState.planNextAt || "")
      var plan = track.planLabel || storedPlan
      var rebase = fresh ? null : (budgetState.rebase || null)
      var changed = !fresh && storedPlan !== "" && plan !== storedPlan
      var switched = changed && pending === plan && pendingAt !== "" && pendingAt !== track.planAt
      var planNext = changed && !switched ? plan : ""
      var planNextAt = changed && !switched ? (pending === plan && pendingAt !== "" ? pendingAt : track.planAt) : ""
      if (changed && !switched) plan = storedPlan
      if (switched) {
        days = {}
        rebase = { key: key, start: w.percent }
        off = off.filter(function(k) { return k >= key })
      }
      var day = days[key]
      if (switched) {
        day = { start: w.percent, last: w.percent }
      } else if (!day) {
        var previous = ""
        for (var k2 in days)
          if (k2 < key && k2 > previous) previous = k2
        var start = previous !== "" ? days[previous].last : (index === 0 ? 0 : w.percent)
        day = { start: Math.min(start, w.percent), last: w.percent }
      } else if (!fresh && day.last === w.percent && off.length === (budgetState.off || []).length
                 && plan === storedPlan && planNext === pending && planNextAt === pendingAt) {
        return
      } else {
        day = { start: Math.min(day.start, w.percent), last: w.percent }
      }
      days[key] = day
      budgetState = budgetStateWith({ reset: w.resetAt, days: days, off: off, plan: plan, rebase: rebase,
                                      planNext: planNext, planNextAt: planNextAt })
      budgetFile.setText(JSON.stringify(budgetState, null, 2) + "\n")
    }

    function budgetStateWith(s) {
      var out = { reset: s.reset, days: s.days || {}, off: s.off || [] }
      if (s.plan) out.plan = s.plan
      if (s.rebase) out.rebase = s.rebase
      if (s.planNext) out.planNext = s.planNext
      if (s.planNextAt) out.planNextAt = s.planNextAt
      return out
    }


    readonly property var budgetRebase: budgetState.rebase || null
    function budgetBeforeRebase(key) { return !!budgetRebase && key < budgetRebase.key }

    function isDayOff(key) { return (budgetState.off || []).indexOf(key) >= 0 }

    function toggleDayOff(row) {
      if (!budgetLoaded) return false
      if (!row || (!row.today && !row.future)) return false
      var off = (budgetState.off || []).slice()
      var at = off.indexOf(row.key)
      if (at >= 0) off.splice(at, 1)
      else if (budgetOnDays() > 1) off.push(row.key)
      else return false
      budgetState = budgetStateWith({ reset: budgetState.reset, days: budgetState.days, off: off,
                                      plan: budgetState.plan, rebase: budgetState.rebase,
                                      planNext: budgetState.planNext, planNextAt: budgetState.planNextAt })
      budgetFile.setText(JSON.stringify(budgetState, null, 2) + "\n")
      return true
    }

    function budgetShares(bounds) {
      var on = []
      var live = []
      var count = 0
      for (var i = 0; i < 7; i++) {
        var k = root.budgetKey(bounds, i)
        live.push(!budgetBeforeRebase(k))
        on.push(live[i] && !isDayOff(k))
        if (on[i]) count++
      }
      if (count === 0) { on = live; count = live.filter(function(x) { return x }).length }
      var pool = 1 - (budgetRebase ? budgetRebase.start : 0)
      return on.map(function(x) { return x ? pool / count : 0 })
    }

    function budgetOnDays() {
      var w = track.source
      if (!w || w.resetAt === "") return 0
      var bounds = root.budgetBounds(new Date(w.resetAt).getTime())
      var n = 0
      for (var i = 0; i < 7; i++) {
        var k = root.budgetKey(bounds, i)
        if (!budgetBeforeRebase(k) && !isDayOff(k)) n++
      }
      return n
    }

    function budgetCapFrom(shares, index) {
      var sum = budgetRebase ? budgetRebase.start : 0
      for (var i = 0; i <= index && i < shares.length; i++) sum += shares[i]
      return index >= 6 ? 1 : Math.min(1, sum)
    }

    readonly property var budgetDays: {
      var w = track.source
      if (!w || w.resetAt === "") return []
      var reset = new Date(w.resetAt).getTime()
      if (!isFinite(reset)) return []
      var bounds = root.budgetBounds(reset)
      var stored = budgetState.days || {}
      var todayIndex = root.budgetIndex(bounds, root.nowMs)
      var shares = budgetShares(bounds)
      function budgetCap(i) { return budgetCapFrom(shares, i) }
      var out = []
      for (var index = 0; index < 7; index++) {
        var key = root.budgetKey(bounds, index)
        var cap = budgetCap(index)
        var row = { key: key, label: root.dayName(key), today: index === todayIndex, future: index > todayIndex,
                    cap: cap, budget: -1, used: -1, over: false, endMs: bounds[index + 1],
                    balance: 0, hasBalance: false, carried: 0, share: shares[index], off: isDayOff(key) }
        var entry = stored[key]
        if (row.future) {
          row.budget = cap - (index > 0 ? budgetCap(index - 1) : 0)
        } else if (row.today) {
          var start = entry ? entry.start : w.percent
          row.budget = cap - start
          row.used = w.percent - start
          row.over = w.percent > cap
          row.total = w.percent
          row.carried = (index > 0 ? budgetCap(index - 1) : 0) - start
          row.balance = cap - w.percent
          row.hasBalance = true
        } else if (entry) {
          row.budget = shares[index]
          row.used = Math.max(0, entry.last - entry.start)
          row.over = row.used > shares[index] + 0.0005
          row.balance = cap - entry.last
          row.hasBalance = true
        }
        out.push(row)
      }
      return out
    }

    readonly property var budgetToday: {
      for (var i = 0; i < budgetDays.length; i++)
        if (budgetDays[i].today) return budgetDays[i]
      return null
    }
  }

  component WeekHistory: Item {
    id: hist
    property string path: ""
    property var weeks: []
    property bool ready: false
    property var pending: null

    function keep(week) {
      if (!ready) { pending = week; return }
      pending = null
      var at = new Date(week.reset).getTime()
      if (weeks.some(function(w) { return Math.abs(new Date(w.reset).getTime() - at) <= 3600000 })) return
      weeks = weeks.concat([week]).slice(-8)
      histFile.setText(JSON.stringify({ weeks: weeks }, null, 2) + "\n")
    }

    FileView {
      id: histFile
      path: hist.path
      watchChanges: false
      atomicWrites: true
      printErrors: false
      onLoaded: {
        try {
          var parsed = JSON.parse(text())
          if (!parsed || !Array.isArray(parsed.weeks)) return
          hist.weeks = parsed.weeks.filter(function(w) { return w && Number(w.used) >= 0 })
        } catch (e) { return }
        hist.ready = true
        if (hist.pending) hist.keep(hist.pending)
      }
      onLoadFailed: function(error) {
        if (error !== FileViewError.FileNotFound) return
        hist.ready = true
        if (hist.pending) hist.keep(hist.pending)
      }
    }
  }

  component PillHalf: Item {
    id: half
    property var window: null
    property string label: ""
    readonly property real percent: window ? window.percent : 0
    readonly property string percentText: (window ? Math.round(window.percent * 100) + "%" : "—")

    width: pill.width
    height: root.pillHalfHeight

    Rectangle {
      anchors.fill: parent
      color: root.track
    }

    PillText { text: half.label; color: root.usageOut ? root.urgent : button.foreground }
    PillText { text: half.percentText; color: button.foreground; alignRight: true }

    Item {
      height: parent.height
      width: parent.width * root.clamp(half.percent, 0, 1)
      clip: true

      Behavior on width {
        NumberAnimation { duration: root.widthAnim; easing.type: Easing.OutCubic }
      }

      Rectangle {
        width: half.width
        height: half.height
        color: root.pillColor(half.window, button.foreground)
      }

      PillText { text: half.label; color: root.usageOut && !root.isOut(half.window) ? root.urgent : root.barBackground }
      PillText { text: half.percentText; color: root.barBackground; alignRight: true }
    }
  }

  component CursorRing: Rectangle {
    anchors.fill: parent
    color: "transparent"
    radius: Style.cornerRadius
    border.width: 2
    border.color: root.foreground
    z: 1
  }

  component BatteryText: Text {
    textFormat: Text.PlainText
    text: battery.label
    anchors.centerIn: parent
    font.family: root.fontFamily
    font.pixelSize: Style.font.heading
    font.bold: true
  }

  component PillText: Text {
    property bool alignRight: false
    textFormat: Text.PlainText
    x: alignRight ? pill.width - root.pillPadding - implicitWidth : root.pillPadding
    height: root.pillHalfHeight
    verticalAlignment: Text.AlignVCenter
    font.family: root.fontFamily
    font.pixelSize: Style.font.caption - 1
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(380))
    contentHeight: panel.fittedContentHeight(column.implicitHeight, Style.space(900))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent

      onMoveRequested: function(dx, dy) {
        if (dx !== 0) {
          if (root.kbKey === "days") { root.moveDay(dx); return }
          if (root.providers.length > 1) root.kbKey = "prov"
          root.selectProvider(root.providerIndex + dx)
        }
        if (dy !== 0)
          panelFlick.contentY = root.clamp(panelFlick.contentY + dy * Style.space(56), 0,
                                           Math.max(0, panelFlick.contentHeight - panelFlick.height))
      }
      onActivateRequested: root.pressKey(root.pressCursor)
      onDeleteRequested: if (root.kbKey === "days") root.pressKey(root.toggleCursorDay)
      Keys.onReleased: function(event) {
        if (!event.isAutoRepeat && [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space, Qt.Key_Delete, Qt.Key_X].indexOf(event.key) >= 0)
          root.kbHeld = false
      }
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.moveCursor(direction) }
      onTextKey: function(t) { if (t === "r" || t === "R") root.refreshNow() }

      Flickable {
        id: panelFlick
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
          id: column
          width: panelFlick.width
          spacing: Style.space(8)

          PanelHero {
            id: hero
            visible: !!root.provider
            width: parent.width
            title: root.provider ? root.provider.providerName : ""
            meta: root.heroMeta(root.provider)
            foreground: root.foreground
            fontFamily: root.fontFamily

            trailingControl: Component {
              PanelActionButton {
                readonly property bool on: root.defaultIdFor(root.provider) !== "" && root.defaultIdFor(root.provider) === root.defaultAgent
                visible: root.defaultIdFor(root.provider) !== ""
                iconText: on ? "󰓎" : "󰓒"
                tooltipText: on ? "Default agent: the bar pill and right click use it"
                  : "Make " + (root.provider ? root.provider.providerName : "") + " the default agent"
                foreground: on ? Commons.Color.accent : root.foreground
                fontFamily: root.fontFamily
                hasCursor: root.kbKey === "star"
                onClicked: root.makeDefault(root.provider)
              }
            }

            iconComponent: Component {
              Item {
                id: heroMark
                property var candidates: root.iconCandidatesForProvider(root.provider, root.surface)
                property string candidatesKey: candidates.join("\n")
                property int candidateIndex: 0
                onCandidatesKeyChanged: candidateIndex = 0

                width: Style.font.display
                height: Style.font.display

                Image {
                  id: heroMarkImage
                  anchors.fill: parent
                  source: heroMark.candidateIndex < heroMark.candidates.length ? heroMark.candidates[heroMark.candidateIndex] : ""
                  sourceSize.width: Style.font.display * 2
                  sourceSize.height: Style.font.display * 2
                  fillMode: Image.PreserveAspectFit
                  onStatusChanged: if (status === Image.Error && heroMark.candidateIndex < heroMark.candidates.length)
                    Qt.callLater(function() { heroMark.candidateIndex++ })
                }

                Text {
                  textFormat: Text.PlainText
                  anchors.centerIn: parent
                  visible: heroMarkImage.status !== Image.Ready
                  text: button.text
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.display
                }
              }
            }
          }

          Text {
            visible: root.providers.length === 0
            width: parent.width
            topPadding: Style.space(24)
            text: "No AI coding subscriptions found.\nAgents show up here once you've used them."
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
          }

          Row {
            id: providerSwitch
            visible: root.providers.length > 1
            width: parent.width
            spacing: Style.spacing.md

            readonly property real cellWidth: root.providers.length > 0
              ? (width - spacing * (root.providers.length - 1)) / root.providers.length
              : 0

            Repeater {
              model: root.providers

              Button {
                required property var modelData
                required property int index

                width: providerSwitch.cellWidth
                text: modelData.providerName
                selected: index === root.providerIndex
                CursorRing { visible: root.kbKey === "prov" && index === root.providerIndex }
                bordered: true
                foreground: root.foreground
                fontFamily: root.fontFamily
                fontSize: Style.font.bodySmall
                verticalPadding: Style.spacing.controlPaddingY
                onClicked: root.selectProvider(index)
              }
            }
          }

          BorderSurface {
            id: statusCard
            readonly property string status: root.provider ? String(root.provider.usageStatusText || "") : ""
            readonly property bool stale: !!root.provider && root.provider.limitsStale && String(root.provider.authHelpText || "") !== ""
            readonly property color tint: (status === "" || status === "Limits paused") ? root.warning : root.urgent
            visible: !!root.provider && (status !== "" || stale)
            width: parent.width
            implicitHeight: statusText.implicitHeight + Style.spacing.xl * 2
            color: root.alpha(tint, 0.10)
            borderSpec: Border.flat(root.alpha(tint, 0.35), 1)
            radius: Style.cornerRadius

            Text {
              id: statusText
              textFormat: Text.PlainText
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.leftMargin: Style.space(12)
              anchors.rightMargin: Style.space(12)
              text: !root.provider ? ""
                : (statusCard.status === "" ? "Limits not updated. " : "") + String(root.provider.authHelpText || "")
                  + (root.provider.limitsStale && root.provider.limitsFetchedAt > 0
                     ? " Limits last checked " + root.formatDuration(root.nowMs - root.provider.limitsFetchedAt) + " ago." : "")
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              wrapMode: Text.WordWrap
            }
          }

          PanelSeparator {
            visible: budgetSection.visible
            foreground: root.foreground
          }

          Column {
            id: budgetSection
            visible: !!root.panelToday
            width: parent.width
            spacing: Style.space(4)

            readonly property var today: root.panelToday
            readonly property bool over: !!today && today.over

            PanelSectionHeader {
              width: parent.width
              text: root.panelScoped ? "DAILY BUDGET · " + root.scopedSlug.toUpperCase() : "DAILY BUDGET"
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            Item {
              width: parent.width
              implicitHeight: budgetLeft.implicitHeight

              Text {
                id: budgetLeft
                textFormat: Text.PlainText
                text: !budgetSection.today ? ""
                  : root.budgetPercent(Math.abs(budgetSection.today.cap - budgetSection.today.total))
                color: budgetSection.over ? root.urgent : root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.display
                font.bold: true
                anchors.left: parent.left
              }

              Text {
                textFormat: Text.PlainText
                text: budgetSection.over ? "over budget" : "left today"
                color: budgetSection.over ? root.urgent : root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                anchors.left: budgetLeft.right
                anchors.leftMargin: Style.space(6)
                anchors.baseline: budgetLeft.baseline
              }

              Text {
                textFormat: Text.PlainText
                text: budgetSection.today
                  ? "week " + root.budgetPercent(budgetSection.today.total) + " of " + root.budgetPercent(budgetSection.today.cap) + " by tonight"
                  : ""
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                anchors.right: parent.right
                anchors.baseline: budgetLeft.baseline
              }
            }

            Meter {
              width: parent.width
              value: budgetSection.today ? budgetSection.today.total / budgetSection.today.cap : -1
              fillColor: budgetSection.over ? root.urgent : root.foreground
            }

            Text {
              textFormat: Text.PlainText
              width: parent.width
              text: {
                if (!budgetSection.today) return ""
                var end = new Date(Math.round(budgetSection.today.endMs / 60000) * 60000)
                return "Day resets in " + root.formatDuration(budgetSection.today.endMs - root.nowMs)
                  + " · " + root.dayName(root.dateKey(end.getTime())) + " "
                  + String(end.getHours()).padStart(2, "0") + ":" + String(end.getMinutes()).padStart(2, "0")
              }
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }

            Item { width: 1; height: Style.space(2) }

            BudgetGraph {
              id: budgetGraph
              cursor: root.kbKey === "graph" || root.kbKey === "days" ? root.kbKey : ""
              cursorDay: root.kbDayRow
              refused: root.kbRefused
              width: parent.width
              days: root.panelTrack.budgetDays
              balanceView: root.graphBalance
              onToggled: root.setGraphBalance(!root.graphBalance)
              onDayOffToggled: function(row) { root.panelTrack.toggleDayOff(row) }
            }

            Item { width: 1; height: Style.space(2) }

            Toggle {
              id: batteryToggle
              CursorRing { visible: root.kbKey === "battery" }
              width: parent.width
              label: "Left today in the bar"
              implicitHeight: Style.spacing.controlHeight
              titleSize: Style.font.body
              checked: root.batteryView
              foreground: root.foreground
              fontFamily: root.fontFamily
              rounded: false
              onClicked: root.setView(!root.batteryView, root.batteryScaled)
            }

            Toggle {
              id: scaledToggle
              CursorRing { visible: root.kbKey === "scaled" }
              width: parent.width
              label: "Count today from 100"
              implicitHeight: Style.spacing.controlHeight
              titleSize: Style.font.body
              enabled: root.batteryView
              opacity: enabled ? 1 : 0.4
              checked: root.batteryScaled
              foreground: root.foreground
              fontFamily: root.fontFamily
              rounded: false
              onClicked: root.setView(root.batteryView, !root.batteryScaled)
            }

            Toggle {
              id: notifyToggle
              CursorRing { visible: root.kbKey === "notify" }
              width: parent.width
              label: root.codexProvider && root.claudeProvider ? "Tell me when Claude or Codex is back"
                : root.codexProvider ? "Tell me when Codex is back" : "Tell me when Claude is back"
              implicitHeight: Style.spacing.controlHeight
              titleSize: Style.font.body
              checked: root.notifyBack
              foreground: root.foreground
              fontFamily: root.fontFamily
              rounded: false
              onClicked: root.setNotifyBack(!root.notifyBack)
            }
          }

          PanelSeparator {
            visible: balanceSection.visible || limitsSection.visible
            foreground: root.foreground
          }

          Column {
            id: balanceSection
            visible: !!root.balance
            width: parent.width
            spacing: Style.space(10)

            readonly property real ratio: root.balance && root.balance.funded > 0
              ? root.clamp(root.balance.remaining / root.balance.funded, 0, 1)
              : -1

            PanelSectionHeader {
              width: parent.width
              text: "BALANCE"
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            Item {
              width: parent.width
              implicitHeight: Math.max(balanceLabel.implicitHeight, balanceValue.implicitHeight)

              Text {
                id: balanceLabel
                text: "Prepaid credits"
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
              }

              Text {
                id: balanceValue
                textFormat: Text.PlainText
                text: root.balance ? root.formatMoney(root.balance.remaining, root.balance.currency) : ""
                color: root.balanceAlarming ? root.urgent : root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
              }
            }

            Meter {
              visible: balanceSection.ratio >= 0
              width: parent.width
              value: balanceSection.ratio
              alarming: root.balanceAlarming
            }

            Text {
              textFormat: Text.PlainText
              visible: text !== ""
              width: parent.width
              text: root.balanceDetailText(root.balance)
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }
          }

          Column {
            id: limitsSection
            visible: root.limits.length > 0
            width: parent.width
            spacing: Style.space(6)

            PanelSectionHeader {
              text: "LIMITS"
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            Text {
              readonly property var closest: root.bindingWindow(root.provider)
              textFormat: Text.PlainText
              visible: root.limits.length > 1 && !!closest
              width: parent.width
              text: closest ? "Closest to limit: " + closest.title + ", " + Math.round((1 - closest.percent) * 100) + "% left" : ""
              color: root.limitColor(closest, root.dim)
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }

            Repeater {
              model: root.cappedScoped(root.provider)

              Text {
                required property var modelData
                textFormat: Text.PlainText
                width: limitsSection.width
                wrapMode: Text.WordWrap
                readonly property real resetMs: root.resetMsFor(modelData)
                text: root.scopedName(modelData) + " " + (modelData.percent >= 0.995 ? "capped" : "nearly capped")
                  + " (" + Math.round(modelData.percent * 100) + "%), switch model"
                  + (resetMs > 0 ? " for " + root.formatDuration(resetMs) : "")
                color: root.limitColor(modelData, root.dim)
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }
            }

            Repeater {
              model: root.limits

              LimitRow {
                required property var modelData
                width: limitsSection.width
                window: modelData
              }
            }
          }

          PanelSeparator {
            visible: usageSection.visible
            foreground: root.foreground
          }

          Column {
            id: usageSection
            visible: !!root.provider && root.provider.recentDays && root.provider.recentDays.length > 0
            width: parent.width
            spacing: Style.space(4)

            readonly property var days: root.provider ? (root.provider.recentDays || []) : []
            readonly property real peak: Math.max(1, root.weekPeak(root.provider))

            PanelSectionHeader {
              width: parent.width
              text: "TOKENS BY DAY"
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            Repeater {
              model: usageSection.days

              DayRow {
                required property var modelData
                required property int index

                width: usageSection.width
                day: modelData
                ratio: Number(modelData.messageCount || 0) / usageSection.peak
                today: String(modelData.date || "") === root.todayDate()
              }
            }
          }

          PanelSeparator {
            visible: modelSection.visible
            foreground: root.foreground
          }

          Column {
            id: modelSection
            visible: root.models.length > 0
            width: parent.width
            spacing: Style.spacing.md

            PanelSectionHeader {
              width: parent.width
              text: "TOKENS BY MODEL"
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            Repeater {
              model: root.models

              ModelRow {
                required property var modelData
                width: modelSection.width
                row: modelData
                share: modelData.total / Math.max(1, root.models[0].total)
              }
            }
          }

          Text {
            textFormat: Text.PlainText
            visible: text !== ""
            width: parent.width
            topPadding: Style.space(2)
            text: root.footerText()
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
          }
        }
      }
    }
  }

  component LimitRow: Column {
    id: limitRow
    property var window: null

    readonly property color levelColor: root.limitColor(window, root.foreground)

    spacing: Style.space(6)

    Item {
      width: parent.width
      implicitHeight: Math.max(limitLabel.implicitHeight, limitValue.implicitHeight)

      Text {
        id: limitLabel
        textFormat: Text.PlainText
        text: limitRow.window ? limitRow.window.title : ""
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        elide: Text.ElideRight
        anchors.left: parent.left
        anchors.right: limitValue.left
        anchors.rightMargin: Style.spacing.sm
        anchors.verticalCenter: parent.verticalCenter
      }

      Text {
        id: limitValue
        textFormat: Text.PlainText
        text: limitRow.window && limitRow.window.percent >= 0
          ? Math.round(limitRow.window.percent * 100) + "%"
          : "—"
        color: limitRow.levelColor
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
      }
    }

    Meter {
      width: parent.width
      value: limitRow.window ? limitRow.window.percent : -1
      fillColor: limitRow.levelColor
      mark: root.elapsedFor(limitRow.window)
    }

    Text {
      id: resetText
      textFormat: Text.PlainText
      width: parent.width
      text: {
        var remainingMs = root.resetMsFor(limitRow.window)
        return remainingMs > 0 ? "Resets in " + root.formatDuration(remainingMs)
          + " · " + root.clockTime(root.nowMs + remainingMs) : "Reset time unknown"
      }
      color: root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
    }
  }

  component Meter: Item {
    id: meter
    property real value: -1
    property real mark: -1
    property bool alarming: false
    property color fillColor: alarming ? root.urgent : root.foreground
    property real thickness: Math.max(Style.space(4), Math.round(Style.spacing.controlHeight * 0.14))

    implicitHeight: thickness

    Rectangle {
      id: meterTrack
      anchors.fill: parent
      radius: height / 2
      color: root.track
    }

    Rectangle {
      anchors.left: meterTrack.left
      anchors.verticalCenter: meterTrack.verticalCenter
      height: meterTrack.height
      radius: meterTrack.radius
      width: meterTrack.width * root.clamp(meter.value, 0, 1)
      color: meter.fillColor

      Behavior on width {
        NumberAnimation { duration: root.widthAnim; easing.type: Easing.OutCubic }
      }
    }

    Rectangle {
      visible: meter.mark >= 0
      anchors.verticalCenter: meterTrack.verticalCenter
      x: Math.round(root.clamp(meter.width * meter.mark - width / 2, 0, meter.width - width))
      width: Style.space(6)
      height: meter.thickness + Style.space(6)
      color: root.surface

      Rectangle {
        anchors.centerIn: parent
        width: 2
        height: parent.height
        color: root.foreground
      }
    }
  }

  component BudgetGraph: Item {
    id: graph
    property var days: []
    property bool balanceView: false
    property string cursor: ""
    property var cursorDay: null
    property bool refused: false
    signal toggled()
    signal dayOffToggled(var row)

    readonly property real gap: Style.space(4)
    readonly property real columnWidth: (width - gap * Math.max(0, days.length - 1)) / Math.max(1, days.length)
    readonly property real share: 1 / 7
    readonly property real peak: {
      var m = 0.01
      for (var i = 0; i < days.length; i++) {
        m = Math.max(m, days[i].used, days[i].budget)
        if (days[i].today) m = Math.max(m, days[i].share, days[i].share + days[i].carried)
      }
      return m * 1.1
    }
    readonly property real balancePeak: {
      var m = share / 2
      for (var i = 0; i < days.length; i++)
        if (days[i].hasBalance) m = Math.max(m, Math.abs(days[i].balance))
      return m * 1.15
    }
    readonly property var todayRow: {
      for (var i = 0; i < days.length; i++)
        if (days[i].today) return days[i]
      return null
    }

    implicitHeight: graphColumn.implicitHeight

    readonly property var statRows: {
      var t = todayRow
      if (!t) return []
      var rows = []
      var off = []
      for (var i = 0; i < days.length; i++)
        if (days[i].off) off.push(days[i].label)
      if (balanceView) {
        rows.push({ label: "Week balance if you stop now", value: signedPercent(t.balance) + "%",
                    alarm: t.balance < -0.0005, bold: true })
      } else {
        rows.push({ label: t.off ? "Today's share (day off)" : "Today's share",
                    value: root.budgetPercent(t.share) })
        if (t.carried < -0.0005)
          rows.push({ label: "Owed from earlier days", value: "−" + root.budgetPercent(-t.carried), alarm: true })
        else if (t.carried > 0.0005)
          rows.push({ label: "Saved from earlier days", value: "+" + root.budgetPercent(t.carried) })
        rows.push({ label: "Today has", value: root.budgetPercent(t.budget), alarm: t.budget < 0, bold: true })
      }
      rows.push({ label: "Days off", value: off.length ? off.join(", ") : "none" })
      if (balanceView && root.panelHistory.weeks.length > 0) {
        var past = root.panelHistory.weeks.slice().reverse()
        var last = past[0]
        rows.push({ label: root.pastWeekLabel(last, root.panelBaseTrack) + (root.panelScoped ? ", all models" : ""),
                    value: Math.round(last.used * 100) + "%"
                      + (last.over > 0 ? " · " + last.over + (last.over === 1 ? " day over" : " days over") : "")
                      + (last.off > 0 ? " · " + last.off + (last.off === 1 ? " day off" : " days off") : ""),
                    alarm: last.used >= 0.995 })
        if (past.length > 1)
          rows.push({ label: "Weeks before", value: past.slice(1).map(function(w) { return Math.round(w.used * 100) }).join(" · ") + "%" })
      }
      return rows
    }

    function signedPercent(fraction) {
      var v = Math.round(Math.abs(fraction) * 100)
      return v === 0 ? "0" : (fraction < 0 ? "−" : "+") + v
    }

    function cssColor(c, a) {
      return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + a + ")"
    }

    Column {
      id: graphColumn
      width: parent.width
      spacing: Style.space(2)

      Item {
        width: parent.width
        height: Style.space(34)

        Row {
          spacing: graph.gap
          visible: !graph.balanceView

          Repeater {
            model: graph.days

            Item {
              required property var modelData
              width: graph.columnWidth
              height: Style.space(34)

              readonly property real unit: height / graph.peak

              Rectangle {
                visible: modelData.off
                anchors.fill: parent
                radius: Style.space(2)
                color: root.alpha(root.dim, 0.18)
              }

              Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: root.track
              }

              Rectangle {
                visible: modelData.today && modelData.share > 0
                anchors.bottom: parent.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width * 0.6
                height: Math.max(1, parent.unit * modelData.share)
                radius: Style.space(2)
                color: "transparent"
                border.width: 1
                border.color: root.dim
              }

              Rectangle {
                visible: modelData.today && modelData.carried < -0.0005
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width * 0.6
                height: parent.unit * Math.min(modelData.share, -modelData.carried)
                y: parent.height - parent.unit * modelData.share
                color: root.alpha(root.urgent, 0.4)
              }

              Rectangle {
                visible: modelData.today && modelData.carried > 0.0005
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width * 0.6
                height: parent.unit * modelData.carried
                y: parent.height - parent.unit * (modelData.share + modelData.carried)
                radius: Style.space(2)
                color: root.alpha(root.foreground, 0.25)
              }

              Rectangle {
                visible: modelData.used > 0
                anchors.bottom: parent.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width * 0.6
                height: Math.max(1, parent.unit * modelData.used)
                radius: Style.space(2)
                color: modelData.over ? root.urgent
                  : modelData.today ? root.foreground : root.alpha(root.foreground, 0.55)
              }

              Rectangle {
                visible: modelData.budget > 0
                y: Math.round(parent.height - parent.unit * modelData.budget)
                width: parent.width
                height: 1
                color: modelData.future ? root.alpha(root.dim, 0.5) : root.dim
              }
            }
          }
        }

        Rectangle {
          visible: graph.balanceView
          y: Math.round(parent.height / 2)
          width: parent.width
          height: 1
          color: root.track
        }

        Canvas {
          id: balanceCanvas
          anchors.fill: parent
          visible: graph.balanceView

          readonly property var source: graph.days
          onSourceChanged: requestPaint()
          onVisibleChanged: requestPaint()
          onWidthChanged: requestPaint()
          onHeightChanged: requestPaint()

          onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            if (!graph.balanceView) return
            var mid = Math.round(height / 2) + 0.5
            var scale = (height / 2 - 3) / graph.balancePeak
            var points = []
            for (var i = 0; i < graph.days.length; i++) {
              var d = graph.days[i]
              if (!d.hasBalance) continue
              points.push({ x: i * (graph.columnWidth + graph.gap) + graph.columnWidth / 2,
                            y: mid - d.balance * scale, owed: d.balance < -0.0005, today: d.today })
            }
            ctx.lineWidth = 1.5
            ctx.strokeStyle = graph.cssColor(root.foreground, 0.7)
            ctx.beginPath()
            for (var j = 0; j < points.length; j++) {
              if (j === 0) ctx.moveTo(points[j].x, points[j].y)
              else ctx.lineTo(points[j].x, points[j].y)
            }
            ctx.stroke()
            for (var k = 0; k < points.length; k++) {
              ctx.fillStyle = graph.cssColor(points[k].owed ? root.urgent : root.foreground, 1)
              ctx.beginPath()
              ctx.arc(points[k].x, points[k].y, points[k].today ? 3.5 : 2.5, 0, 2 * Math.PI)
              ctx.fill()
            }
          }
        }
      }

      Row {
        spacing: graph.gap

        Repeater {
          model: graph.days

          Text {
            required property var modelData
            width: graph.columnWidth
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            text: modelData.label
            font.strikeout: modelData.off
            color: modelData.today ? root.foreground : root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            font.bold: modelData.today
          }
        }
      }

      Row {
        spacing: graph.gap

        Repeater {
          model: graph.days

          Text {
            required property var modelData
            width: graph.columnWidth
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            text: graph.balanceView
              ? (modelData.hasBalance ? graph.signedPercent(modelData.balance) : "·")
              : (modelData.used >= 0 ? String(Math.round(modelData.used * 100)) : modelData.off ? "off" : "·")
            color: graph.balanceView && modelData.hasBalance && modelData.balance < -0.0005 ? root.urgent
              : modelData.today ? root.foreground : root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
          }
        }
      }

      Item { width: 1; height: Style.space(4) }

      BorderSurface {
        id: statsBox
        width: parent.width
        implicitHeight: statsColumn.implicitHeight + Style.space(8) * 2
        color: root.alpha(root.foreground, 0.04)
        borderSpec: Border.flat(root.alpha(root.foreground, 0.15), 1)
        radius: Style.cornerRadius

        Column {
          id: statsColumn
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          anchors.leftMargin: Style.space(10)
          anchors.rightMargin: Style.space(10)
          spacing: Style.space(3)

          Repeater {
            model: graph.statRows

            Item {
              required property var modelData
              width: statsColumn.width
              implicitHeight: Math.max(statLabel.implicitHeight, statValue.implicitHeight)

              Text {
                id: statLabel
                anchors.left: parent.left
                textFormat: Text.PlainText
                text: modelData.label
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }

              Text {
                id: statValue
                anchors.right: parent.right
                anchors.baseline: statLabel.baseline
                textFormat: Text.PlainText
                text: modelData.value
                color: modelData.alarm ? root.urgent : root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: !!modelData.bold
              }
            }
          }
        }
      }

      Text {
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        horizontalAlignment: Text.AlignHCenter
        text: graph.cursor === "graph" ? "Enter: switch to " + (graph.balanceView ? "Today" : "Balance")
          : graph.cursor === "days" && graph.cursorDay
            ? (graph.refused ? "At least one day has to stay on"
               : "Enter: " + (graph.cursorDay.off ? "put " + graph.cursorDay.label + " back on"
                                                  : "mark " + graph.cursorDay.label + " off") + " · ←/→: pick a day")
          : "Click the graph: switch view · Right click a day: day off"
        color: root.alpha(root.dim, 0.8)
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
      }
    }

    CursorRing {
      visible: graph.cursor !== ""
      anchors.fill: undefined
      readonly property int day: {
        if (graph.cursor !== "days" || !graph.cursorDay) return -1
        for (var i = 0; i < graph.days.length; i++)
          if (graph.days[i].key === graph.cursorDay.key) return i
        return -1
      }
      x: day < 0 ? 0 : day * (graph.columnWidth + graph.gap)
      width: day < 0 ? graph.width : graph.columnWidth
      height: statsBox.y - Style.space(2)
    }

    MouseArea {
      width: parent.width
      height: statsBox.y
      cursorShape: Qt.PointingHandCursor
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      onClicked: function(mouse) {
        if (mouse.button !== Qt.RightButton) { graph.toggled(); return }
        var i = Math.floor(mouse.x / (graph.columnWidth + graph.gap))
        if (i >= 0 && i < graph.days.length) graph.dayOffToggled(graph.days[i])
      }
    }
  }

  component DayRow: Item {
    id: dayRow
    property var day: null
    property real ratio: 0
    property bool today: false

    implicitHeight: Math.max(dayLabel.implicitHeight, dayValue.implicitHeight) + Style.space(2)

    Text {
      id: dayLabel
      textFormat: Text.PlainText
      text: root.dayLabel(dayRow.day ? dayRow.day.date : "", dayRow.today)
      color: dayRow.today ? root.foreground : root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      font.bold: dayRow.today
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(52)
    }

    Rectangle {
      id: dayTrack
      anchors.left: dayLabel.right
      anchors.right: dayValue.left
      anchors.leftMargin: Style.space(8)
      anchors.rightMargin: Style.space(10)
      anchors.verticalCenter: parent.verticalCenter
      height: Math.max(Style.space(4), Math.round(Style.spacing.controlHeight * 0.14))
      radius: height / 2
      color: root.track

      Rectangle {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        height: parent.height
        radius: parent.radius
        width: parent.width * root.clamp(dayRow.ratio, 0, 1)
        color: dayRow.today ? root.foreground : root.alpha(root.foreground, 0.55)

        Behavior on width {
          NumberAnimation { duration: root.widthAnim; easing.type: Easing.OutCubic }
        }
      }
    }

    Text {
      id: dayValue
      textFormat: Text.PlainText
      text: usage.formatTokenCount(dayRow.day ? Number(dayRow.day.messageCount || 0) : 0)
      color: dayRow.today ? root.foreground : root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      font.bold: true
      horizontalAlignment: Text.AlignRight
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(52)
    }

    MouseArea {
      id: dayHover
      anchors.fill: parent
      hoverEnabled: true
      acceptedButtons: Qt.NoButton
    }

    PanelToolTip {
      visible: dayHover.containsMouse
      text: root.dayTooltip(dayRow.day, dayRow.today)
      fontFamily: root.fontFamily
    }
  }

  component ModelRow: Item {
    id: modelRow
    property var row: null
    property real share: 0

    implicitHeight: modelName.implicitHeight + Style.spacing.lg

    Rectangle {
      anchors.fill: parent
      radius: Style.cornerRadius
      color: root.alpha(root.foreground, 0.05)
    }

    Rectangle {
      anchors.left: parent.left
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      width: parent.width * root.clamp(modelRow.share, 0, 1)
      radius: Style.cornerRadius
      color: root.alpha(root.foreground, 0.14)

      Behavior on width {
        NumberAnimation { duration: root.widthAnim; easing.type: Easing.OutCubic }
      }
    }

    Text {
      id: modelName
      textFormat: Text.PlainText
      text: modelRow.row ? modelRow.row.name : ""
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      elide: Text.ElideRight
      anchors.left: parent.left
      anchors.leftMargin: Style.space(8)
      anchors.right: modelTokens.left
      anchors.rightMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
    }

    Text {
      id: modelTokens
      textFormat: Text.PlainText
      text: modelRow.row ? usage.formatTokenCount(modelRow.row.total) : ""
      color: root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      font.bold: true
      anchors.right: parent.right
      anchors.rightMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
    }

    MouseArea {
      id: modelHover
      anchors.fill: parent
      hoverEnabled: true
      acceptedButtons: Qt.NoButton
    }

    PanelToolTip {
      visible: modelHover.containsMouse
      text: root.modelTooltip(modelRow.row)
      fontFamily: root.fontFamily
    }
  }
}
