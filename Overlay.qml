import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Critical battery overlay: maps on every output while the pack is below 5%
// and discharging. Clears the moment charging starts. Layer-shell Overlay so
// it stays above fullscreen video and games; session lock still owns the
// lock surface itself.
Item {
  id: root

  property var shell: null
  property var manifest: null

  // Demo / IPC override so the alert can be previewed without draining.
  property bool forceShow: false
  property bool lowNotified: false
  property bool dismissed: false
  property int batteryHealthPercent: -1
  property bool batteryHealthRequested: false

  readonly property int thresholdPercent: 5

  readonly property var batteryDevice: UPower.displayDevice
  readonly property bool charging: {
    var d = root.batteryDevice
    return !!(d && d.isPresent && d.state === UPowerDeviceState.Charging)
  }
  property bool wasCharging: root.charging
  readonly property int percent: {
    var d = root.batteryDevice
    if (!d || !d.isPresent) return -1
    return Math.round(Number(d.percentage || 0) * 100)
  }
  readonly property bool discharging: {
    var d = root.batteryDevice
    return !!(d && d.isPresent && d.state === UPowerDeviceState.Discharging)
  }
  readonly property bool batteryCritical: root.percent >= 0
    && root.percent < root.thresholdPercent && root.discharging
  readonly property bool critical: Model.shouldShow(root.batteryCritical, root.forceShow, root.dismissed)
  readonly property string healthAdviceKey: Model.healthAdviceKey(root.batteryHealthPercent)
  // Demo latch keeps the real percent; present a critical readout so the card
  // does not claim "87% critically low" during previews.
  readonly property int displayPercent: {
    if (root.forceShow && (root.percent < 0 || root.percent >= root.thresholdPercent))
      return root.thresholdPercent - 1
    return Math.max(root.percent, 0)
  }

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  Process {
    id: batteryHealthProcess
    command: ["omarchy-battery-status", "--shell"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.batteryHealthPercent = Model.batteryHealthPercent(text)
    }
  }

  Process {
    id: lowNotification
    command: [
      "omarchy-notification-send",
      "-u", "critical",
      "--sticky",
      "-g", "󰂃",
      strings.t("notification.lowTitle"),
      strings.t("notification.lowBody")
    ]
  }

  Process {
    id: chargingNotification
    command: [
      "omarchy-notification-send",
      "-u", "normal",
      "-g", "󰚥",
      strings.t("notification.chargingTitle"),
      strings.t("notification.chargingBody")
    ]
  }

  Process {
    id: dismissLowNotification
    command: [
      "omarchy-shell",
      "notifications",
      "dismiss",
      strings.t("notification.lowTitle")
    ]
  }

  function checkBatteryNotifications() {
    if (root.percent < 0) return

    if (root.charging) {
      if (!root.wasCharging) {
        root.forceShow = false
        if (root.lowNotified) dismissLowNotification.running = true
        chargingNotification.running = true
      }
      root.lowNotified = false
    } else if (root.percent >= root.thresholdPercent) {
      root.lowNotified = false
    } else if (root.discharging && !root.lowNotified) {
      root.lowNotified = true
      lowNotification.running = true
    }
    root.wasCharging = root.charging
  }

  function readBatteryHealth() {
    if (root.batteryHealthRequested || batteryHealthProcess.running) return
    root.batteryHealthRequested = true
    batteryHealthProcess.running = true
  }

  Timer {
    interval: 15000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.checkBatteryNotifications()
  }

  ShellIpc {
    target: "io.github.dharin.battery-alert"
    function show(): string { root.forceShow = true; return "ok" }
    function hide(): string { root.dismiss(); return "ok" }
    function state(): string {
      return JSON.stringify({
        critical: root.critical,
        forceShow: root.forceShow,
        dismissed: root.dismissed,
        percent: root.percent,
        discharging: root.discharging
      })
    }
    function ping(): string { return "ok" }
  }

  // Summon payload {"demo": true} also forces the alert for design checks.
  function open(payloadJson) {
    var payload = ({})
    try { payload = JSON.parse(payloadJson || "{}") || ({}) } catch (e) { payload = ({}) }
    if (payload.demo === true || payload.demo === "true") root.forceShow = true
    return true
  }

  function close() {
    if (root.forceShow && Model.shouldLatchDismissal(root.forceShow, root.batteryCritical))
      root.dismissed = true
    root.forceShow = false
  }

  function dismiss() {
    if (Model.shouldLatchDismissal(root.forceShow, root.batteryCritical))
      root.dismissed = true
    root.forceShow = false
    if (root.shell && typeof root.shell.hide === "function")
      root.shell.hide((root.manifest && root.manifest.id) || "io.github.dharin.battery-alert")
  }

  onBatteryCriticalChanged: if (!root.batteryCritical) root.dismissed = false
  onCriticalChanged: if (root.critical) root.readBatteryHealth()

  Component.onCompleted: {
    if (root.critical) root.readBatteryHealth()
  }

  Connections {
    target: UPower.displayDevice
    function onStateChanged() {
      Qt.callLater(root.checkBatteryNotifications)
    }
  }

  Connections {
    target: UPower
    function onOnBatteryChanged() {
      Qt.callLater(root.checkBatteryNotifications)
    }
  }

  Variants {
    id: covers
    model: root.critical ? Quickshell.screens : []

    PanelWindow {
      id: panel
      required property var modelData

      screen: modelData
      color: "transparent"
      anchors { top: true; bottom: true; left: true; right: true }
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
      WlrLayershell.namespace: "dharin-battery-alert"

      Binding {
        target: panel.contentItem
        property: "LayoutMirroring.enabled"
        value: Commons.I18n.rightToLeft
      }
      Binding {
        target: panel.contentItem
        property: "LayoutMirroring.childrenInherit"
        value: true
      }

      // Dark scrim — same weight as fingerprint / polkit critical overlays.
      Rectangle {
        id: scrim
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.82)
        opacity: root.critical ? 1 : 0
        focus: true

        Behavior on opacity {
          NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic }
        }

        Keys.onEscapePressed: function(event) {
          event.accepted = true
          root.dismiss()
        }

        MouseArea {
          anchors.fill: parent
          // Critical: absorb input so fullscreen apps do not keep eating keys.
          onClicked: {}
        }
      }

      BorderSurface {
        id: card
        anchors.centerIn: parent
        width: Math.min(Style.space(420), panel.width - Style.gapsOut * 2)
        height: column.implicitHeight + Style.space(40) + card.borderTop + card.borderBottom
        color: Util.alpha(Commons.Color.background, 0.97)
        borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.urgent, Math.max(1, Style.space(2)))
        radius: Style.cornerRadius

        opacity: root.critical ? 1 : 0
        scale: root.critical ? 1 : 0.97

        Behavior on opacity {
          NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic }
        }
        Behavior on scale {
          NumberAnimation {
            duration: Style.duration(180)
            easing.type: Easing.Bezier
            easing.bezierCurve: Style.easeOut
          }
        }

        Column {
          id: column
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.margins: Style.space(20)
          spacing: Style.space(14)

          Text {
            textFormat: Text.PlainText
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: strings.t("title")
            color: Commons.Color.urgent
            font.family: Style.font.family
            font.pixelSize: Style.font.title
            font.bold: true
          }

          Text {
            textFormat: Text.PlainText
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: strings.t("percent").arg(Commons.I18n.formatNumber(root.displayPercent))
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.displayLarge
            font.bold: true
          }

          Text {
            textFormat: Text.PlainText
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: strings.t("body")
            color: Util.alpha(Commons.Color.popups.text, 0.85)
            font.family: Style.font.family
            font.pixelSize: Style.font.body
          }

          Rectangle {
            width: parent.width
            height: Style.space(1)
            color: Util.alpha(Commons.Color.popups.text, 0.2)
          }

          Column {
            width: parent.width
            spacing: Style.space(4)

            Text {
              textFormat: Text.PlainText
              width: parent.width
              horizontalAlignment: Text.AlignHCenter
              text: strings.t("health.title")
              color: Commons.Color.popups.text
              font.family: Style.font.family
              font.pixelSize: Style.font.bodySmall
              font.bold: true
            }

            Text {
              textFormat: Text.PlainText
              width: parent.width
              horizontalAlignment: Text.AlignHCenter
              text: root.batteryHealthPercent >= 0
                ? strings.t("health.value").arg(Commons.I18n.formatNumber(root.batteryHealthPercent))
                : strings.t("health.unavailable")
              color: Commons.Color.popups.text
              font.family: Style.font.family
              font.pixelSize: Style.font.body
            }

            Text {
              visible: root.batteryHealthPercent >= 0
              textFormat: Text.PlainText
              width: parent.width
              horizontalAlignment: Text.AlignHCenter
              wrapMode: Text.WordWrap
              text: root.healthAdviceKey === "good"
                ? strings.t("health.good")
                : strings.t("health.degraded")
              color: Util.alpha(Commons.Color.popups.text, 0.8)
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
            }
          }

          PlugScene {
            anchors.horizontalCenter: parent.horizontalCenter
            active: root.critical
            accent: Commons.Color.urgent
            ink: Commons.Color.popups.text
          }

          Text {
            textFormat: Text.PlainText
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: strings.t("hint")
            color: Util.alpha(Commons.Color.popups.text, 0.7)
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }

          Button {
            anchors.horizontalCenter: parent.horizontalCenter
            text: strings.t("close")
            bordered: true
            focusable: true
            foreground: Commons.Color.popups.text
            onClicked: root.dismiss()

            Keys.onEscapePressed: function(event) {
              event.accepted = true
              root.dismiss()
            }
          }

          Text {
            textFormat: Text.PlainText
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: strings.t("dismissHint")
            color: Util.alpha(Commons.Color.popups.text, 0.7)
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }
        }
      }
    }
  }
}
