import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

Panel {
  id: root
  moduleName: "io.github.ollieedgeley.ai-frontier-status"
  ipcTarget: "io.github.ollieedgeley.ai-frontier-status"
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root

  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent
  readonly property color dim: Qt.darker(foreground, 1.45)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property string fetchScript: Model.fileUrlToPath(Qt.resolvedUrl("fetch-status"))
  readonly property string catalogPath: Model.fileUrlToPath(Qt.resolvedUrl("companies.json"))

  property var catalog: []
  property var reportCompanies: []
  property string loadError: ""
  property bool loading: false
  property bool refreshQueued: false
  property bool settingsOpen: false
  property bool startupAttempted: false
  property bool startupGraceActive: false
  readonly property bool startupConnecting: startupGraceActive && enabledFetchIds.length > 0

  readonly property int refreshIntervalSec: Model.clampRefreshInterval(
    setting("refreshIntervalSec", Model.DEFAULT_REFRESH_SEC), Model.DEFAULT_REFRESH_SEC)
  readonly property var enabledMap: Model.enabledMapFromSettings(root.settings, catalog)
  readonly property var visibleCompanies: Model.visibleCompanies(catalog, reportCompanies, enabledMap)
  readonly property bool unavailable: Model.anyUnavailable(visibleCompanies)
  // Retain confirmed outages during refresh; only initial unavailable checks get grace.
  readonly property bool alarming: Model.anyDegraded(visibleCompanies)
    || (!startupConnecting && (unavailable || loadError !== ""))
  readonly property string tooltipText: startupConnecting && !Model.anyDegraded(visibleCompanies)
    ? "Connecting…" : Model.tooltipText(visibleCompanies)
  readonly property var enabledFetchIds: Model.enabledFetchIds(catalog, enabledMap)

  function open() {
    root.controller.show()
    if (visibleCompanies.length === 0 || loadError !== "" || unavailable) refresh()
  }

  function close() {
    settingsOpen = false
    root.controller.hide()
  }

  function toggle() {
    if (root.opened) close()
    else open()
  }

  function switchPanel(direction) {
    if (root.bar && typeof root.bar.switchPanelFrom === "function")
      return root.bar.switchPanelFrom(root.barIdentity, direction)
    return false
  }

  function openSettings() {
    settingsOpen = true
    settingsView.forceActiveFocus()
  }
  function closeSettings() {
    settingsOpen = false
    keyCatcher.forceActiveFocus()
  }

  function persistWidgetSettings(values) {
    var enabledIds = values && values.enabledIds !== undefined
      ? values.enabledIds
      : Model.enabledIdList(enabledMap).join(",")
    var interval = values && values.refreshIntervalSec !== undefined
      ? values.refreshIntervalSec
      : refreshIntervalSec
    var entry = Model.widgetSettingsEntry(root.moduleName, enabledIds, interval)
    if (!entry) return false
    root.settings = entry
    if (hostWidget && "settings" in hostWidget) hostWidget.settings = entry
    if (bar && bar.shell && typeof bar.shell.updateEntryInline === "function")
      bar.shell.updateEntryInline(root.moduleName, entry)
    return true
  }

  function setCompanyEnabled(id, enabled) {
    persistWidgetSettings({
      enabledIds: Model.enabledIdList(Model.withCompanyEnabled(enabledMap, id, enabled)).join(",")
    })
    Qt.callLater(refresh)
  }

  function setRefreshInterval(seconds) {
    var next = Model.clampRefreshInterval(seconds, refreshIntervalSec)
    if (next === refreshIntervalSec) return
    persistWidgetSettings({ refreshIntervalSec: next })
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
    if (exitCode !== 0 || !parsed.ok) {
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

  function openStatusPage(url) {
    var target = String(url || "").trim()
    if (!target) return
    Qt.openUrlExternally(target)
  }

  function indicatorColor(company) {
    if (!company) return dim
    if (company.degraded || (company.error && !startupConnecting)) return urgent
    return foreground
  }

  onOpenedChanged: {
    if (opened) Qt.callLater(function() { keyCatcher.forceActiveFocus() })
    else settingsOpen = false
  }

  FileView {
    path: root.catalogPath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.catalog = Model.catalogFromJson(text())
    onLoadFailed: catalogProcess.launch()
  }

  BoundedProcess {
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

  Timer {
    interval: root.refreshIntervalSec * 1000
    running: root.enabledFetchIds.length > 0
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  Timer {
    id: startupDeadline
    interval: Model.STARTUP_GRACE_MS
    onTriggered: {
      root.startupGraceActive = false
      startupRetry.stop()
    }
  }

  Timer {
    id: startupRetry
    interval: Model.STARTUP_RETRY_MS
    onTriggered: if (root.startupGraceActive && root.enabledFetchIds.length) root.refresh()
  }

  IpcHandler {
    target: root.ipcTarget

    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    function refresh(): void { root.refresh() }
  }

  BoundedProcess {
    id: fetchProcess
    onCompleted: function(exitCode) {
      // Consume this invocation before another refresh can replace its output.
      root.finishRefresh(exitCode)
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(390))
    contentHeight: panel.fittedContentHeight(column.implicitHeight, Style.space(560))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      blocked: root.settingsOpen

      onCloseRequested: root.settingsOpen ? root.closeSettings() : root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onActivateRequested: if (!root.settingsOpen) root.refresh()
      onTextKey: function(text) {
        if (text === "s" || text === "S") {
          if (root.settingsOpen) root.closeSettings()
          else root.openSettings()
        } else if (!root.settingsOpen && (text === "r" || text === "R")) {
          root.refresh()
        }
      }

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
          spacing: Style.space(12)

          PanelHero {
            width: parent.width
            title: root.settingsOpen ? "Settings" : "Frontier status"
            meta: root.settingsOpen
              ? "Companies and poll interval"
              : (root.startupConnecting && !Model.anyDegraded(root.visibleCompanies)
                ? "Connecting…" : Model.heroMeta(root.visibleCompanies, root.loading, root.loadError))
            foreground: root.foreground
            fontFamily: root.fontFamily

            iconComponent: Component {
              Text {
                text: root.settingsOpen ? "󰒓" : "󰠠"
                color: root.alarming && !root.settingsOpen ? root.urgent : root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.display
              }
            }

            trailingControl: Component {
              Row {
                spacing: Style.space(4)

                PanelActionButton {
                  visible: !root.settingsOpen
                  iconText: "󰑐"
                  tooltipText: "Refresh status"
                  foreground: root.foreground
                  fontFamily: root.fontFamily
                  enabled: !fetchProcess.running
                  onClicked: root.refresh()
                }

                PanelActionButton {
                  iconText: root.settingsOpen ? "󰁍" : "󰒓"
                  tooltipText: root.settingsOpen ? "Back to status" : "Settings"
                  foreground: root.foreground
                  fontFamily: root.fontFamily
                  onClicked: root.settingsOpen ? root.closeSettings() : root.openSettings()
                }
              }
            }
          }

          SettingsView {
            id: settingsView
            visible: root.settingsOpen
            width: parent.width
            catalog: root.catalog
            enabledMap: root.enabledMap
            refreshIntervalSec: root.refreshIntervalSec
            foreground: root.foreground
            fontFamily: root.fontFamily
            onCompanyToggled: function(id, enabled) { root.setCompanyEnabled(id, enabled) }
            onIntervalModified: function(seconds) { root.setRefreshInterval(seconds) }
            onCloseRequested: root.closeSettings()
          }

          Text {
            visible: !root.settingsOpen && root.visibleCompanies.length === 0
            width: parent.width
            text: "No companies enabled. Open settings to choose which status pages to watch."
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.WordWrap
          }

          Repeater {
            model: root.settingsOpen ? [] : root.visibleCompanies

            Rectangle {
              required property var modelData
              width: parent.width
              implicitHeight: row.implicitHeight + Style.space(14)
              radius: Style.cornerRadius
              color: rowMouse.containsMouse
                ? Style.hoverFillFor(root.foreground, Commons.Color.accent)
                : "transparent"

              Row {
                id: row
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Style.space(10)
                anchors.rightMargin: Style.space(10)
                spacing: Style.space(10)

                Rectangle {
                  width: Style.space(8)
                  height: Style.space(8)
                  radius: width / 2
                  anchors.verticalCenter: parent.verticalCenter
                  color: root.indicatorColor(modelData)
                }

                Column {
                  width: parent.width - Style.space(18) - parent.spacing
                  spacing: Style.space(2)

                  Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    text: modelData.name
                    color: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.body
                    font.bold: true
                    elide: Text.ElideRight
                  }

                  Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    text: modelData.error
                      ? (root.startupConnecting && !modelData.degraded ? "Connecting…" : modelData.error)
                      : (modelData.incidents && modelData.incidents.length
                        ? modelData.incidents[0].name
                        : modelData.label)
                    color: modelData.degraded ? root.urgent : root.dim
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    wrapMode: Text.WordWrap
                  }
                }
              }

              MouseArea {
                id: rowMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openStatusPage(modelData.url)
              }
            }
          }
        }
      }
    }
  }
}
