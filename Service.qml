import QtQuick
import Quickshell.Io
import "Model.js" as Model

QtObject {
  id: root

  property var settings: ({})
  readonly property string fetchScript: Model.fileUrlToPath(Qt.resolvedUrl("fetch-status"))
  readonly property string catalogPath: Model.fileUrlToPath(Qt.resolvedUrl("companies.json"))

  property var catalog: []
  property var reportCompanies: []
  property string loadError: ""
  property bool loading: false
  property bool refreshQueued: false
  property bool startupAttempted: false
  property bool startupGraceActive: false
  readonly property bool startupConnecting: startupGraceActive && enabledFetchIds.length > 0

  readonly property int refreshIntervalSec: Model.clampRefreshInterval(
    settings && settings.refreshIntervalSec !== undefined ? settings.refreshIntervalSec : Model.DEFAULT_REFRESH_SEC,
    Model.DEFAULT_REFRESH_SEC)
  readonly property var enabledMap: Model.enabledMapFromSettings(root.settings, catalog)
  readonly property var visibleCompanies: Model.visibleCompanies(catalog, reportCompanies, enabledMap)
  readonly property bool unavailable: Model.anyUnavailable(visibleCompanies)
  // Retain confirmed outages during refresh; only initial unavailable checks get grace.
  readonly property bool alarming: Model.anyDegraded(visibleCompanies)
    || (!startupConnecting && (unavailable || loadError !== ""))
  readonly property var enabledFetchIds: Model.enabledFetchIds(catalog, enabledMap)

  function syncSettings(nextSettings) {
    function normalizedIds(values, key) {
      // Missing enabledIds permits legacy migration. An explicit empty list opts out.
      if (!Model.hasSetting(values, key)) return null
      return JSON.stringify(Model.enabledIdList(Model.parseEnabledIds(values[key])))
    }

    var interval = Model.clampRefreshInterval(nextSettings && nextSettings.refreshIntervalSec, Model.DEFAULT_REFRESH_SEC)
    if (interval === refreshIntervalSec
        && normalizedIds(nextSettings, "enabledIds") === normalizedIds(root.settings, "enabledIds")
        && normalizedIds(nextSettings, "disabledIds") === normalizedIds(root.settings, "disabledIds")) return

    var previous = enabledFetchIds.join(",")
    root.settings = nextSettings || ({})
    if (!catalog.length || previous === enabledFetchIds.join(",")) return
    if (enabledFetchIds.length) {
      Qt.callLater(refresh)
    } else {
      refreshQueued = false
      reportCompanies = []
      loadError = ""
    }
  }

  function refresh() {
    if (loading || fetchProcess.pending || fetchProcess.running) {
      refreshQueued = true
      return
    }
    if (enabledFetchIds.length === 0) {
      reportCompanies = []
      loadError = ""
      loading = false
      return
    }
    startupRetry.stop()
    if (!startupAttempted) {
      startupAttempted = true
      startupGraceActive = true
      startupDeadline.start()
    }
    refreshQueued = false
    loading = true
    fetchProcess.command = ["python3", fetchScript, "fetch", "--enabled", enabledFetchIds.join(",")]
    fetchProcess.launch()
  }

  function finishRefresh(exitCode) {
    var parsed = Model.parseReport(fetchProcess.output, catalog)
    if (!enabledFetchIds.length) {
      // The last company was disabled while this invocation was running.
      reportCompanies = []
      loadError = ""
    } else if (exitCode !== 0 || !parsed.ok) {
      reportCompanies = []
      loadError = fetchProcess.failure || fetchProcess.errorOutput || parsed.error || "Status fetch failed"
    } else {
      reportCompanies = parsed.companies
      loadError = ""
    }
    loading = false
    if (startupGraceActive) {
      if (loadError === "" && !unavailable && reportCompanies.length >= enabledFetchIds.length) {
        startupGraceActive = false
        startupDeadline.stop()
        startupRetry.stop()
      } else {
        startupRetry.restart()
      }
    }
    if (refreshQueued) Qt.callLater(refresh)
  }

  property FileView catalogView: FileView {
    path: root.catalogPath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.catalog = Model.catalogFromJson(text())
    onLoadFailed: catalogProcess.launch()
  }

  property BoundedProcess catalogProcess: BoundedProcess {
    id: catalogProcess
    timeoutMs: Model.CATALOG_WATCHDOG_MS
    command: ["python3", root.fetchScript, "catalog"]
    onCompleted: function(code) {
      if (code !== 0) return
      var loaded = Model.catalogFromJson(output)
      if (loaded.length) root.catalog = loaded
    }
  }

  Component.onCompleted: catalogProcess.launch()

  onCatalogChanged: if (catalog.length && enabledFetchIds.length) refresh()

  property Timer pollTimer: Timer {
    interval: root.refreshIntervalSec * 1000
    running: root.enabledFetchIds.length > 0
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  property Timer startupDeadline: Timer {
    id: startupDeadline
    interval: Model.STARTUP_GRACE_MS
    onTriggered: {
      root.startupGraceActive = false
      startupRetry.stop()
    }
  }

  property Timer startupRetry: Timer {
    id: startupRetry
    interval: Model.STARTUP_RETRY_MS
    onTriggered: if (root.startupGraceActive && root.enabledFetchIds.length) root.refresh()
  }

  property BoundedProcess fetchProcess: BoundedProcess {
    id: fetchProcess
    onCompleted: function(exitCode) {
      // Consume this invocation before another refresh can replace its output.
      root.finishRefresh(exitCode)
    }
  }
}
