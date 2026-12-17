import QtQuick
import QtQuick.Controls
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
  property var serviceOverride: null
  readonly property var barIdentity: hostWidget || root

  readonly property var externalService: serviceOverride
    || (bar && bar.shell && typeof bar.shell.serviceFor === "function"
      ? bar.shell.serviceFor(root.moduleName)
      : null)
  readonly property var svc: externalService || fallbackServiceLoader.item

  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent
  readonly property color dim: Qt.darker(foreground, 1.45)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  property bool settingsOpen: false

  readonly property var catalog: svc ? svc.catalog : []
  readonly property var reportCompanies: svc ? svc.reportCompanies : []
  readonly property string loadError: svc ? svc.loadError : ""
  readonly property bool loading: svc ? svc.loading === true : false
  readonly property bool startupConnecting: svc ? svc.startupConnecting === true : false
  readonly property int refreshIntervalSec: svc
    ? svc.refreshIntervalSec
    : Model.clampRefreshInterval(setting("refreshIntervalSec", Model.DEFAULT_REFRESH_SEC), Model.DEFAULT_REFRESH_SEC)
  readonly property var enabledMap: svc ? svc.enabledMap : Model.enabledMapFromSettings(root.settings, catalog)
  readonly property var visibleCompanies: svc ? svc.visibleCompanies : Model.visibleCompanies(catalog, reportCompanies, enabledMap)
  readonly property bool unavailable: svc ? svc.unavailable === true : Model.anyUnavailable(visibleCompanies)
  readonly property bool alarming: svc ? svc.alarming === true : false
  readonly property var enabledFetchIds: svc ? svc.enabledFetchIds : Model.enabledFetchIds(catalog, enabledMap)

  readonly property alias translations: strings
  readonly property string tooltipText: formatTooltipText(visibleCompanies, startupConnecting)
  readonly property string heroMetaText: formatHeroMetaText(visibleCompanies, loading, loadError, startupConnecting)

  function formatTooltipText(companies, connecting) {
    var summary = Model.statusSummary(companies)
    var degraded = summary.degradedNames
    var unavailableList = summary.unavailableNames
    if (connecting && degraded.length === 0) return strings.t("status.connecting")
    if (degraded.length > 0 && unavailableList.length > 0) {
      if (degraded.length === 1) {
        return strings.tn("tooltip.mixedSingle", unavailableList.length)
          .arg(Model.neutralizeMarkup(degraded[0]))
          .arg(Commons.I18n.formatNumber(unavailableList.length))
      }
      return strings.tn("tooltip.mixedMany", unavailableList.length)
        .arg(Commons.I18n.formatNumber(degraded.length))
        .arg(Commons.I18n.formatNumber(unavailableList.length))
    }
    if (degraded.length === 1) {
      return strings.t("tooltip.degradedSingle").arg(Model.neutralizeMarkup(degraded[0]))
    }
    if (degraded.length === 2) {
      return strings.t("tooltip.degradedPair")
        .arg(Model.neutralizeMarkup(degraded[0]))
        .arg(Model.neutralizeMarkup(degraded[1]))
    }
    if (degraded.length > 2) {
      return strings.tn("tooltip.degradedMany", degraded.length)
        .arg(Commons.I18n.formatNumber(degraded.length))
    }
    if (unavailableList.length === 1) {
      return strings.t("tooltip.unavailableSingle").arg(Model.neutralizeMarkup(unavailableList[0]))
    }
    if (unavailableList.length > 1) {
      return strings.tn("tooltip.unavailableMany", unavailableList.length)
        .arg(Commons.I18n.formatNumber(unavailableList.length))
    }
    return strings.t("bar.tooltip.default")
  }

  function formatHeroMetaText(companies, isLoading, errorText, connecting) {
    var summary = Model.statusSummary(companies)
    var degraded = summary.degradedNames
    var unavailableList = summary.unavailableNames
    if (connecting && degraded.length === 0) return strings.t("status.connecting")
    if (errorText) {
      if (errorText === "Status fetch failed") return strings.t("status.fetchFailed")
      return Model.neutralizeMarkup(errorText, Model.MAX_ERROR_CHARS)
    }
    if (isLoading) return strings.t("status.checking")
    if (degraded.length === 1) {
      if (unavailableList.length > 0) {
        return strings.tn("hero.degradedSingleMixed", unavailableList.length)
          .arg(Model.neutralizeMarkup(degraded[0]))
          .arg(Commons.I18n.formatNumber(unavailableList.length))
      }
      return strings.t("hero.degradedSingle").arg(Model.neutralizeMarkup(degraded[0]))
    }
    if (degraded.length > 1) {
      if (unavailableList.length > 0) {
        return strings.tn("hero.degradedManyMixed", unavailableList.length)
          .arg(Commons.I18n.formatNumber(degraded.length))
          .arg(Commons.I18n.formatNumber(unavailableList.length))
      }
      return strings.tn("hero.degradedMany", degraded.length)
        .arg(Commons.I18n.formatNumber(degraded.length))
    }
    if (unavailableList.length === 1) {
      return strings.t("hero.unavailableSingle").arg(Model.neutralizeMarkup(unavailableList[0]))
    }
    if (unavailableList.length > 1) {
      return strings.tn("hero.unavailableMany", unavailableList.length)
        .arg(Commons.I18n.formatNumber(unavailableList.length))
    }
    if (summary.total === 0) return strings.t("status.noneEnabled")
    return strings.t("status.allOperational")
  }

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
    if (svc && typeof svc.refresh === "function") svc.refresh()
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

  onSettingsChanged: if (svc && typeof svc.syncSettings === "function") svc.syncSettings(root.settings)
  onSvcChanged: if (svc && typeof svc.syncSettings === "function") svc.syncSettings(root.settings)

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  Loader {
    id: fallbackServiceLoader
    active: !root.externalService
    source: Qt.resolvedUrl("Service.qml")
  }

  ShellIpc {
    target: root.ipcTarget

    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    function refresh(): void { root.refresh() }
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
            title: root.settingsOpen ? strings.t("hero.settingsTitle") : strings.t("hero.title")
            meta: root.settingsOpen ? strings.t("hero.settingsMeta") : root.heroMetaText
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
                  tooltipText: strings.t("action.refresh")
                  foreground: root.foreground
                  fontFamily: root.fontFamily
                  enabled: !root.loading
                  onClicked: root.refresh()
                }

                PanelActionButton {
                  iconText: root.settingsOpen ? (Commons.I18n.rightToLeft ? "󰁔" : "󰁍") : "󰒓"
                  tooltipText: root.settingsOpen ? strings.t("action.back") : strings.t("action.settings")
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
            strings: root.translations
            onCompanyToggled: function(id, enabled) { root.setCompanyEnabled(id, enabled) }
            onIntervalModified: function(seconds) { root.setRefreshInterval(seconds) }
            onCloseRequested: root.closeSettings()
          }

          Text {
            visible: !root.settingsOpen && root.visibleCompanies.length === 0
            width: parent.width
            textFormat: Text.PlainText
            text: strings.t("panel.empty")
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
                      ? (root.startupConnecting && !modelData.degraded ? strings.t("status.connecting") : modelData.error)
                      : (modelData.incidents && modelData.incidents.length
                        ? modelData.incidents[0].name
                        : (modelData.label === "Waiting for status" ? strings.t("status.waiting") : modelData.label))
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
