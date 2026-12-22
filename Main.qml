import QtQuick
import Quickshell
import Quickshell.Io

Item {
  id: root
  visible: false

  property var settings: ({})

  readonly property string home: Quickshell.env("HOME") || ""
  readonly property string usageDir: (Quickshell.env("XDG_STATE_HOME") || home + "/.local/state") + "/omarchy/agents/usage"

  property var agentIds: []
  property var agents: []
  property int dataRevision: 0

  Process {
    id: listProcess
    running: false
    command: ["find", root.usageDir, "-maxdepth", "1", "-name", "*.json", "-printf", "%f\n"]

    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyAgentListing(text)
    }
  }

  function rescanAgents() {
    if (!listProcess.running) listProcess.running = true
  }

  function applyAgentListing(output) {
    var ids = []
    var lines = String(output || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
      var name = lines[i].trim()
      if (name.slice(-5) === ".json") ids.push(name.slice(0, -5))
    }
    ids.sort()
    if (JSON.stringify(ids) !== JSON.stringify(agentIds)) agentIds = ids
  }

  Instantiator {
    id: agentInstantiator
    model: root.agentIds

    delegate: Agent {
      required property var modelData
      agentId: modelData
      path: root.usageDir + "/" + modelData + ".json"
      onRecordChanged: root.recordsChanged()
    }

    onObjectAdded: (index, object) => root.rebuildAgents()
    onObjectRemoved: (index, object) => root.rebuildAgents()
  }

  function reloadRecords() {
    for (var i = 0; i < agents.length; i++)
      if (agents[i]) agents[i].reload()
  }

  function rebuildAgents() {
    var result = []
    for (var i = 0; i < agentInstantiator.count; i++) {
      var agent = agentInstantiator.objectAt(i)
      if (agent) result.push(agent)
    }
    agents = result
    recordsChanged()
  }

  function recordsChanged() {
    dataRevision++
    scheduleLimitsRetry()
    scheduleSync()
  }

  property var retryAgentIds: []

  Timer {
    id: limitsRetry
    interval: 30000
    repeat: false
    onTriggered: root.runUpdate("limits", root.retryAgentIds)
  }

  function scheduleLimitsRetry() {
    var advising = []
    for (var i = 0; i < agents.length; i++) {
      var record = agents[i] ? agents[i].record : null
      if (record && record.retryAdvised === true && providerEnabled(String(record.id || "")))
        advising.push(String(record.id))
    }
    retryAgentIds = advising
    if (advising.length > 0) limitsRetry.restart()
    else limitsRetry.stop()
  }

  Component.onCompleted: {
    rescanAgents()
    if (syncConfigured()) scheduleSync()
  }

  property int refreshIntervalSec: Math.max(30, Number(setting("refreshIntervalSec", 60)))
  property int fullRescanSec: Math.max(60, Number(setting("fullRescanSec", 600)))
  property string pendingUpdateKind: ""

  Timer {
    interval: root.refreshIntervalSec * 1000
    running: true
    repeat: true
    onTriggered: root.runUpdate("limits")
  }

  Timer {
    interval: root.fullRescanSec * 1000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.runUpdate("normal")
  }

  Process {
    id: updateProcess
    running: false
    onExited: {
      root.rescanAgents()
      root.reloadRecords()
      Qt.callLater(function() {
        root.scheduleLimitsRetry()
        root.scheduleSync()
      })
      if (root.pendingUpdateKind !== "") {
        var kind = root.pendingUpdateKind
        root.pendingUpdateKind = ""
        root.runUpdate(kind)
      }
    }

    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: if (text.trim() !== "") console.warn("agents", text.trim())
    }
  }

  function updateCommand(kind, agentIds) {
    var command = ["omarchy-agent-usage-update"]
    if (kind === "force") command.push("--force")
    if (kind === "limits") command.push("--limits-only")
    var providers = settings && settings.providers ? settings.providers : {}
    for (var id in providers) {
      if (providers[id] && providers[id].enabled === false) command.push("--except", id)
    }
    if (agentIds) {
      for (var i = 0; i < agentIds.length; i++) command.push(agentIds[i])
    }
    return command
  }

  function limitsProviderIds() {
    var ids = []
    for (var i = 0; i < agents.length; i++) {
      var r = agents[i] ? agents[i].record : null
      if (!r || !r.id || !providerEnabled(String(r.id))) continue
      if ((Array.isArray(r.limits) && r.limits.length > 0) || String(r.usageStatusText || "") !== "") ids.push(String(r.id))
    }
    return ids
  }

  function runUpdate(kind, agentIds) {
    if (updateProcess.running) {
      if (kind === "force" || root.pendingUpdateKind === "") root.pendingUpdateKind = kind
      return
    }
    if (kind === "limits" && !agentIds) {
      var ids = limitsProviderIds()
      if (ids.length > 0) agentIds = ids
    }
    updateProcess.command = updateCommand(kind, agentIds)
    updateProcess.running = true
  }

  function refresh() { refreshAll(true) }
  function refreshAll(force) { runUpdate(force === true ? "force" : "normal") }

  function refreshLimits() { runUpdate("limits") }

  property var enabledProviders: {
    var rev = dataRevision
    var syncRev = syncRevision
    var result = []
    var localIds = {}
    for (var i = 0; i < agents.length; i++) {
      var record = agents[i] ? agents[i].record : null
      if (!record || !record.id) continue
      var id = String(record.id)
      localIds[id] = true
      if (!providerEnabled(id)) continue
      var display = displayProvider(record)
      if (providerHasData(display)) result.push(display)
    }
    var syncedProviders = syncConfigured() && aggregateData && aggregateData.providers ? aggregateData.providers : {}
    for (var syncedId in syncedProviders) {
      if (localIds[syncedId] || !providerEnabled(syncedId)) continue
      var stats = syncedProviders[syncedId] || {}
      var syncedDisplay = displayProvider({ id: syncedId, name: stats.providerName || syncedId })
      if (providerHasData(syncedDisplay)) result.push(syncedDisplay)
    }
    return result
  }

  function providerEnabled(id) {
    if (!settings || !settings.providers || !settings.providers[id]) return true
    return settings.providers[id].enabled !== false
  }

  function providerHasData(p) {
    return numberValue(p.totalPrompts) > 0 || numberValue(p.totalSessions) > 0
      || numberValue(p.activeDays) > 0 || numberValue(p.todayPrompts) > 0
      || numberValue(p.todaySessions) > 0 || (p.limits && p.limits.length > 0)
      || !!p.balance
  }

  function balanceValue(raw) {
    if (!raw || typeof raw !== "object") return null
    var remaining = Number(raw.remaining)
    var funded = Number(raw.funded)
    if (!isFinite(remaining) || remaining < 0) return null
    return {
      remaining: remaining,
      funded: isFinite(funded) && funded > 0 ? funded : 0,
      spent: Math.max(0, Number(raw.spent) || 0),
      currency: String(raw.currency || "USD"),
      estimated: raw.estimated === true
    }
  }

  function planLabel(tier) {
    return tier.replace(/^(pro|free)(\s+\d+x)$/i, "Max$2")
  }

  function accountTag(list) {
    if (!Array.isArray(list) || list.length < 2) return ""
    var on = list.filter(function(a) { return a && a.active })[0]
    return on ? String(on.id || "").replace(/[^A-Za-z0-9_-]+/g, "-") : ""
  }

  function displayProvider(record) {
    var stats = syncedStatsFor(String(record.id))
    var synced = !!stats
    var deviceCount = synced ? Number(stats.deviceCount || aggregateData.deviceCount || 0) : 0

    return {
      providerId: String(record.id),
      providerName: String(record.name || record.id),
      ready: record.ready === true || synced,
      usageStatusText: String(record.usageStatusText || ""),
      authHelpText: String(record.authHelpText || ""),
      limitsStale: record.limitsStale === true,
      limitsFetchedAt: Number(record.limitsFetchedAt) || 0,

      limits: Array.isArray(record.limits) ? record.limits : [],
      tierLabel: planLabel(String(record.tierLabel || "")),
      updatedAt: String(record.updatedAt || ""),
      accountTag: accountTag(record.accounts),
      balance: balanceValue(record.balance),

      todayPrompts: synced ? numberValue(stats.todayPrompts) : numberValue(record.todayPrompts),
      todaySessions: synced ? numberValue(stats.todaySessions) : numberValue(record.todaySessions),
      todayTotalTokens: synced ? numberValue(stats.todayTotalTokens) : numberValue(record.todayTotalTokens),
      todayTokensByModel: synced ? (stats.todayTokensByModel || ({})) : (record.todayTokensByModel || ({})),
      recentDays: synced ? (stats.recentDays || []) : (record.recentDays || []),
      totalPrompts: synced ? numberValue(stats.totalPrompts) : numberValue(record.totalPrompts),
      totalSessions: synced ? numberValue(stats.totalSessions) : numberValue(record.totalSessions),
      activeDays: synced ? numberValue(stats.activeDays) : numberValue(record.activeDays),
      modelUsage: synced ? (stats.modelUsage || ({})) : (record.modelUsage || ({})),
      hasLocalStats: synced ? (stats.hasLocalStats !== false) : (record.hasLocalStats !== false),
      hasPromptStats: synced ? (stats.hasPromptStats !== false) : (record.hasPromptStats !== false),

      syncEnabled: synced,
      syncDeviceCount: deviceCount,
      syncUpdatedAt: aggregateData && aggregateData.updatedAt ? aggregateData.updatedAt : ""
    }
  }

  function setting(name, fallback) {
    var value = settings ? settings[name] : undefined
    return value === undefined || value === null ? fallback : value
  }

  property var syncModeSetting: setting("syncMode", setting("syncEnabled", false))
  property bool syncEnabled: parseSyncEnabled(syncModeSetting)
  property string syncDir: String(setting("syncDir", ""))
  property string syncFileName: String(setting("syncFileName", ""))
  property string syncDeviceId: String(setting("syncDeviceId", ""))
  property string detectedHostname: ""
  readonly property string syncEffectiveDir: expandPath(syncDir)
  readonly property string syncEffectiveFileName: safeSnapshotFileName(syncFileName, syncDeviceId)
  readonly property string syncEffectiveDeviceId: safeDeviceId(syncDeviceId || syncEffectiveFileName.replace(/\.json$/i, ""))
  readonly property int syncMaxEntries: 512
  readonly property int syncMaxFiles: 16
  readonly property int syncMaxFileBytes: 131072
  readonly property int syncMaxProviders: 32
  readonly property int syncMaxModels: 64
  readonly property int syncMaxDates: 1000
  readonly property int syncMaxRecentDays: 31

  readonly property int syncMaxNameLength: 64
  readonly property int syncDeadlineSec: 10

  readonly property string syncScript: [
    "import os, signal, stat, sys",
    "from itertools import islice",
    "root, own = sys.argv[1:3]",
    "max_entries, max_files, max_bytes = map(int, sys.argv[3:6])",
    "signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))",
    "snapshot = sys.stdin.buffer.readline()",
    "os.makedirs(root, exist_ok=True)",
    "folder = os.open(root, os.O_RDONLY | os.O_DIRECTORY)",
    "temp = '.%s.%d' % (own, os.getpid())",
    "failed = 0",
    "try:",
    "  fd = os.open(temp, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o644, dir_fd=folder)",
    "  with os.fdopen(fd, 'wb') as file: file.write(snapshot)",
    "  os.replace(temp, own, src_dir_fd=folder, dst_dir_fd=folder)",
    "except OSError: failed = 1",
    "finally:",
    "  try: os.unlink(temp, dir_fd=folder)",
    "  except OSError: pass",
    "with os.scandir(folder) as entries: names = [entry.name for entry in islice(entries, max_entries)]",
    "names = sorted(name for name in names if name.endswith('.json') and name != own)",
    "found = [snapshot]",
    "for name in names:",
    "  if len(found) >= max_files: break",
    "  try:",
    "    if not stat.S_ISREG(os.stat(name, dir_fd=folder, follow_symlinks=False).st_mode): continue",
    "    fd = os.open(name, os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW | os.O_NOCTTY, dir_fd=folder)",
    "  except OSError: continue",
    "  try:",
    "    info = os.fstat(fd)",
    "    if stat.S_ISREG(info.st_mode) and info.st_size <= max_bytes:",
    "      found.append(os.read(fd, max_bytes).replace(b'\\x1e', b''))",
    "  except OSError: pass",
    "  finally: os.close(fd)",
    "sys.stdout.buffer.write(b'\\x1e'.join(found))",
    "sys.exit(failed)"
  ].join("\n")
  property var aggregateData: ({})
  property int syncRevision: 0
  readonly property bool syncRunning: syncProcess.running
  property bool syncRequestedWhileRunning: false
  property int syncConfigRevision: 0
  property int syncRunRevision: -1
  property string syncStatusText: ""
  property double aggregateUpdatedAtMs: aggregateData && aggregateData.updatedAtMs ? Number(aggregateData.updatedAtMs) : 0

  onSyncEnabledChanged: syncSettingsChanged()
  onSyncDirChanged: syncSettingsChanged()
  onSyncFileNameChanged: syncSettingsChanged()
  onSyncDeviceIdChanged: syncSettingsChanged()

  Timer {
    id: syncDebounce
    interval: 1000
    repeat: false
    onTriggered: root.runSync()
  }

  Process {
    id: syncProcess
    running: false
    stdinEnabled: true
    onStarted: {
      if (root.syncRunIsCurrent()) write(JSON.stringify(root.localSnapshot()) + "\n")
      else running = false
    }
    onExited: function(exitCode) {
      if (exitCode !== 0 && root.syncRunIsCurrent()) root.syncStatusText = "Usage sync failed"
      root.finishSyncRun()
    }

    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.parseSyncScanOutput(text)
    }

    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: if (text.trim() !== "") console.warn("agents/sync", text.trim())
    }
  }

  FileView {
    id: hostnameFile
    path: "/etc/hostname"
    watchChanges: false
    printErrors: false
    onLoaded: root.detectedHostname = String(text() || "").trim()
  }

  function parseSyncEnabled(value) {
    if (value === true) return true
    var text = String(value || "").trim().toLowerCase()
    return text === "on" || text === "enabled" || text === "true" || text === "yes" || text === "1"
  }

  function syncConfigured() {
    return root.syncEnabled === true && String(root.syncDir || "").trim() !== ""
  }

  function syncRunIsCurrent() {
    return syncConfigured() && syncRunRevision === syncConfigRevision
  }

  function syncSettingsChanged() {
    syncConfigRevision++
    if (syncRunning) syncProcess.running = false
    aggregateData = ({})
    syncStatusText = ""
    syncRevision++
    if (syncConfigured()) {
      scheduleSync()
    } else {
      syncDebounce.stop()
      syncRequestedWhileRunning = false
    }
  }

  function scheduleSync() {
    if (!syncConfigured()) return
    syncDebounce.restart()
  }

  function runSync() {
    if (!syncConfigured()) return
    if (root.syncRunning) {
      syncRequestedWhileRunning = true
      return
    }

    syncRequestedWhileRunning = false
    syncStatusText = ""
    syncRunRevision = syncConfigRevision
    syncProcess.command = ["timeout", "-k", "2", String(syncDeadlineSec), "/usr/bin/python3", "-I", "-c", syncScript,
      syncEffectiveDir, syncEffectiveFileName, String(syncMaxEntries), String(syncMaxFiles), String(syncMaxFileBytes)]
    syncProcess.running = true
  }

  function finishSyncRun() {
    if ((syncRequestedWhileRunning || !syncRunIsCurrent()) && syncConfigured()) {
      syncRequestedWhileRunning = false
      scheduleSync()
    }
  }

  function expandPath(path) {
    var value = String(path || "").trim()
    if (value === "") return ""
    if (value === "~") return home
    if (value.indexOf("~/") === 0) return home + value.substring(1)
    if (value.indexOf("$HOME/") === 0) return home + value.substring(5)
    if (value.charAt(0) !== "/") return home + "/" + value
    return value
  }

  function safeDeviceId(raw) {
    var value = String(raw || "").trim()
    if (value === "") value = Quickshell.env("HOSTNAME") || root.detectedHostname || Quickshell.env("HOST") || Quickshell.env("USER") || "device"
    value = value.replace(/[^A-Za-z0-9_.-]+/g, "-").replace(/^[._-]+|[._-]+$/g, "")
    if (value === "") value = "device"
    return value.length > 80 ? value.substring(0, 80) : value
  }

  function safeSnapshotFileName(rawFileName, rawDeviceId) {
    var value = String(rawFileName || "").trim()
    if (value === "") value = safeDeviceId(rawDeviceId) + ".json"
    value = value.split("/").pop().replace(/[^A-Za-z0-9_.-]+/g, "-").replace(/^[._-]+|[._-]+$/g, "")
    if (value === "") value = safeDeviceId(rawDeviceId) + ".json"
    if (!/\.json$/i.test(value)) value += ".json"
    return value.length > 100 ? value.substring(0, 95) + ".json" : value
  }

  function parseSyncScanOutput(output) {
    if (!syncRunIsCurrent() || String(output || "") === "") return
    var files = String(output || "").split("\x1e").slice(0, syncMaxFiles)
    var snapshots = []
    for (var i = 0; i < files.length; i++) {
      if (files[i].trim() === "") continue
      try {
        var parsed = JSON.parse(files[i])
        if (parsed && parsed.providers) snapshots.push(parsed)
      } catch (e) {
        console.warn("agents/sync", "Ignoring bad snapshot", e)
      }
    }

    aggregateData = aggregateSnapshots(snapshots)
    syncStatusText = ""
    syncRevision++
  }

  function cloneValue(value, fallback) {
    if (value === undefined || value === null) return fallback
    try {
      return JSON.parse(JSON.stringify(value))
    } catch (e) {
      return fallback
    }
  }

  function createMap() {
    return Object.create(null)
  }

  function textValue(value) {
    return typeof value === "string" || typeof value === "number" ? String(value) : ""
  }

  function safeKey(key) {
    return key.length > 0 && key.length <= 200 && !/[\x00-\x1f\x7f]/.test(key) && !(key in Object.prototype)
  }

  function safeProviderId(id) {
    return safeKey(id) && /^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$/.test(id)
  }

  function numberValue(value) {
    if (value && typeof value === "object") return 0
    var n = Number(value || 0)
    return isFinite(n) ? Math.round(n) : 0
  }

  function dateString(date) {
    var y = date.getFullYear()
    var m = String(date.getMonth() + 1).padStart(2, "0")
    var d = String(date.getDate()).padStart(2, "0")
    return y + "-" + m + "-" + d
  }

  function recentDateStrings() {
    var result = []
    for (var offset = 6; offset >= 0; offset--) {
      var date = new Date()
      date.setDate(date.getDate() - offset)
      result.push(dateString(date))
    }
    return result
  }

  function emptyTokenBucket() {
    return { inputTokens: 0, outputTokens: 0, cacheReadInputTokens: 0, cacheCreationInputTokens: 0 }
  }

  function combineNumber(additive, current, value) {
    return additive ? numberValue(current) + numberValue(value) : Math.max(numberValue(current), numberValue(value))
  }

  function combineObjectNumbers(additive, target, source) {
    var keys = plainKeys(source, syncMaxModels)
    for (var i = 0; i < keys.length; i++)
      target[keys[i]] = combineNumber(additive, target[keys[i]], source[keys[i]])
  }

  function plainKeys(value, max) {
    if (!value || typeof value !== "object" || Array.isArray(value)) return []
    return Object.keys(value).filter(safeKey).slice(0, max)
  }

  function plainArray(value, max) {
    return Array.isArray(value) ? value.slice(0, max) : []
  }

  function aggregateSnapshots(snapshots) {
    var dates = recentDateStrings()
    var devices = createMap()
    var providers = createMap()

    function providerAcc(id) {
      if (providers[id]) return providers[id]
      var recentByDay = createMap()
      for (var d = 0; d < dates.length; d++) recentByDay[dates[d]] = 0
      providers[id] = {
        providerId: id,
        providerName: "",
        ready: false,
        hasLocalStats: false,
        hasPromptStats: false,
        todayPrompts: 0,
        todaySessions: 0,
        todayTotalTokens: 0,
        todayTokensByModel: createMap(),
        recentByDay: recentByDay,
        totalPrompts: 0,
        totalSessions: 0,
        activeDays: 0,
        activeDates: createMap(),
        modelUsage: createMap(),
        devices: createMap()
      }
      return providers[id]
    }

    for (var i = 0; i < snapshots.length; i++) {
      var snapshot = snapshots[i]
      var device = safeDeviceId(textValue(snapshot.deviceId) || "device")
      devices[device] = true
      var snapshotProviders = snapshot.providers
      var providerIds = plainKeys(snapshotProviders, syncMaxProviders)
      for (var pi = 0; pi < providerIds.length; pi++) {
        var providerId = providerIds[pi]
        if (!safeProviderId(providerId)) continue
        var stats = snapshotProviders[providerId]
        if (!stats || typeof stats !== "object") continue
        if (!providers[providerId] && Object.keys(providers).length >= syncMaxProviders) continue
        var acc = providerAcc(providerId)
        acc.devices[device] = true
        if (acc.providerName === "") acc.providerName = textValue(stats.providerName).slice(0, syncMaxNameLength)
        acc.ready = acc.ready || stats.ready === true
        acc.hasLocalStats = acc.hasLocalStats || stats.hasLocalStats !== false
        acc.hasPromptStats = acc.hasPromptStats || stats.hasPromptStats !== false
        var additive = textValue(stats.scope) !== "account"
        if (dateString(new Date(textValue(snapshot.updatedAt))) === dates[6]) {
          acc.todayPrompts = combineNumber(additive, acc.todayPrompts, stats.todayPrompts)
          acc.todaySessions = combineNumber(additive, acc.todaySessions, stats.todaySessions)
          acc.todayTotalTokens = combineNumber(additive, acc.todayTotalTokens, stats.todayTotalTokens)
          combineObjectNumbers(additive, acc.todayTokensByModel, stats.todayTokensByModel || {})
        }
        acc.totalPrompts = combineNumber(additive, acc.totalPrompts, stats.totalPrompts)
        acc.totalSessions = combineNumber(additive, acc.totalSessions, stats.totalSessions)
        var activeDates = plainArray(stats.activeDates, syncMaxDates)
        for (var ad = 0; ad < activeDates.length; ad++) {
          var activeDate = textValue(activeDates[ad])
          if (activeDate !== "") acc.activeDates[activeDate] = true
        }
        acc.activeDays = Math.max(acc.activeDays, numberValue(stats.activeDays))

        var recent = plainArray(stats.recentDays, syncMaxRecentDays)
        for (var r = 0; r < recent.length; r++) {
          var day = recent[r] || {}
          var date = textValue(day.date)
          if (acc.recentByDay[date] !== undefined)
            acc.recentByDay[date] = combineNumber(additive, acc.recentByDay[date], day.messageCount)
        }

        var usage = stats.modelUsage
        var modelIds = plainKeys(usage, syncMaxModels)
        for (var mi = 0; mi < modelIds.length; mi++) {
          var modelId = modelIds[mi]
          var bucket = acc.modelUsage[modelId]
          if (!bucket) {
            if (Object.keys(acc.modelUsage).length >= syncMaxModels) continue
            bucket = acc.modelUsage[modelId] = emptyTokenBucket()
          }
          combineObjectNumbers(additive, bucket, usage[modelId])
        }
      }
    }

    var outProviders = createMap()
    for (var id in providers) {
      var acc = providers[id]
      var recentDays = []
      for (var di = 0; di < dates.length; di++) recentDays.push({ date: dates[di], messageCount: acc.recentByDay[dates[di]] || 0 })
      var providerDevices = Object.keys(acc.devices).sort()
      outProviders[id] = {
        providerId: acc.providerId,
        providerName: acc.providerName,
        ready: acc.ready || providerDevices.length > 0,
        hasLocalStats: acc.hasLocalStats,
        hasPromptStats: acc.hasPromptStats,
        todayPrompts: acc.todayPrompts,
        todaySessions: acc.todaySessions,
        todayTotalTokens: acc.todayTotalTokens,
        todayTokensByModel: acc.todayTokensByModel,
        recentDays: recentDays,
        totalPrompts: acc.totalPrompts,
        totalSessions: acc.totalSessions,
        activeDays: Math.max(acc.activeDays, Object.keys(acc.activeDates).length),
        modelUsage: acc.modelUsage,
        deviceCount: providerDevices.length,
        devices: providerDevices
      }
    }

    return {
      schemaVersion: 1,
      updatedAt: new Date().toISOString(),
      updatedAtMs: Date.now(),
      deviceCount: Object.keys(devices).length,
      devices: Object.keys(devices).sort(),
      providers: outProviders
    }
  }

  function providerSnapshot(record) {
    return {
      providerId: String(record.id),
      providerName: String(record.name || record.id),
      ready: record.ready === true,
      hasLocalStats: record.hasLocalStats !== false,
      hasPromptStats: record.hasPromptStats !== false,
      scope: String(record.scope || "device"),
      todayPrompts: numberValue(record.todayPrompts),
      todaySessions: numberValue(record.todaySessions),
      todayTotalTokens: numberValue(record.todayTotalTokens),
      todayTokensByModel: cloneValue(record.todayTokensByModel, ({})),
      recentDays: cloneValue(record.recentDays, []),
      totalPrompts: numberValue(record.totalPrompts),
      totalSessions: numberValue(record.totalSessions),
      activeDays: numberValue(record.activeDays),
      activeDates: cloneValue(record.activeDates, []),
      modelUsage: cloneValue(record.modelUsage, ({}))
    }
  }

  function localSnapshot() {
    var providerMap = createMap()
    for (var i = 0; i < agents.length; i++) {
      var record = agents[i] ? agents[i].record : null
      if (!record || !record.id) continue
      if (!providerEnabled(String(record.id))) continue
      providerMap[String(record.id)] = providerSnapshot(record)
    }
    return {
      schemaVersion: 1,
      deviceId: syncEffectiveDeviceId,
      updatedAt: new Date().toISOString(),
      providers: providerMap
    }
  }

  function syncedStatsFor(providerId) {
    var rev = syncRevision
    if (!syncConfigured() || !aggregateData || !aggregateData.providers) return null
    return aggregateData.providers[providerId] || null
  }

  function formatTokenCount(n) {
    if (n === undefined || n === null) return "0"
    if (n >= 1e9) return (n / 1e9).toFixed(1) + "B"
    if (n >= 1e6) return (n / 1e6).toFixed(1) + "M"
    if (n >= 1e3) return (n / 1e3).toFixed(1) + "K"
    return String(n)
  }

  function modelWordCase(word) {
    if (word === "gpt") return "GPT"
    if (word === "deepseek") return "DeepSeek"
    return word.charAt(0).toUpperCase() + word.slice(1)
  }

  function friendlyModelName(id) {
    if (!id) return "Unknown"
    var name = String(id).replace(/^claude-/, "").replace(/-\d{8}$/, "")
    var parts = name.split("-")
    var words = []
    var version = []
    for (var i = 0; i < parts.length; i++) {
      var part = parts[i]
      if (part === "") continue
      if (/^\d/.test(part)) {
        version.push(part)
        continue
      }
      if (version.length > 0) {
        words.push(version.join("."))
        version = []
      }
      words.push(modelWordCase(part))
    }
    if (version.length > 0) words.push(version.join("."))
    return words.length > 0 ? words.join(" ") : "Unknown"
  }
}
