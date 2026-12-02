import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Item {
  id: root

  property string omarchyPath: Quickshell.env("OMARCHY_PATH")
  property string homeDir: Quickshell.env("HOME")
  readonly property string pluginDir: Qt.resolvedUrl(".").toString().replace(/^file:\/\//, "").replace(/\/$/, "")
  property var shell: null
  property var manifest: null

  property bool opened: false
  // "request" while typing, "thinking" while the agent works, then "result" or "error".
  property string phase: "request"
  property string cwd: ""
  property string command: ""
  property string errorText: ""
  // Bumped on every new request and on close, so a late answer to an
  // abandoned request is dropped.
  property int generation: 0
  property int runningGeneration: -1

  property color background: Commons.Color.menu.background
  property color foreground: Commons.Color.menu.text
  property color border: Commons.Color.menu.border
  property var borderSpec: Border.surfaceSpec("menu", "border", border, Math.max(1, Style.space(2)))
  property color scrim: Commons.Color.menu.scrim
  property color selectedBackground: Commons.Color.menu.selectedBackground
  property color selectedText: Commons.Color.menu.selectedText
  readonly property int cornerRadius: Style.cornerRadius
  property string fontFamily: Style.font.menuFamily
  property int contentMargin: Style.spacing.panelPadding
  property int contentSpacing: Style.spacing.md
  property int cardWidth: Math.min(Style.space(680), panel.width - Style.gapsOut * 2)

  readonly property string cwdLabel: cwd === homeDir ? "~"
    : (cwd.indexOf(homeDir + "/") === 0 ? "~" + cwd.slice(homeDir.length) : cwd)

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  function open(payloadJson) {
    root.generation++
    root.phase = "request"
    root.command = ""
    root.errorText = ""
    requestInput.text = ""
    root.cwd = root.homeDir
    // Read before the overlay takes focus, while the terminal is still active.
    cwdProcess.running = false
    cwdProcess.running = true
    root.opened = true
    Qt.callLater(function() { requestInput.forceActiveFocus() })
  }

  function close() {
    root.generation++
    translateProcess.running = false
    root.opened = false
  }

  function dismiss() {
    root.close()
    if (root.shell && typeof root.shell.hide === "function")
      root.shell.hide((root.manifest && root.manifest.id) || "caiop.spell")
  }

  function toggle() {
    if (root.opened) root.dismiss()
    else root.open("{}")
  }

  function translate() {
    var request = requestInput.text.trim()
    if (!request) return
    root.generation++
    root.runningGeneration = root.generation
    root.command = ""
    root.errorText = ""
    root.phase = "thinking"
    translateProcess.running = false
    translateProcess.command = [root.pluginDir + "/bin/spell-translate", root.cwd, request]
    translateProcess.running = true
    keyCatcher.forceActiveFocus()
  }

  function finishTranslate(output, errorOutput, exitCode) {
    if (root.runningGeneration !== root.generation || root.phase !== "thinking") return
    var cmd = String(output || "").trim()
    if (exitCode === 0 && cmd) {
      root.command = cmd
      root.phase = "result"
      Qt.callLater(function() {
        commandInput.text = root.command
        commandInput.cursorPosition = commandInput.text.length
        commandInput.forceActiveFocus()
      })
    } else {
      var lines = String(errorOutput || "").trim().split("\n")
      root.errorText = lines[lines.length - 1] || ("exit " + exitCode)
      root.phase = "error"
      keyCatcher.forceActiveFocus()
    }
  }

  function backToRequest() {
    root.generation++
    translateProcess.running = false
    root.phase = "request"
    requestInput.forceActiveFocus()
  }

  function insert() {
    var cmd = commandInput.text.trim()
    if (!cmd) return
    root.dismiss()
    Quickshell.execDetached([root.pluginDir + "/bin/spell-insert", cmd])
  }

  Process {
    id: cwdProcess
    running: false
    command: [root.omarchyPath + "/bin/omarchy-cmd-terminal-cwd"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var dir = String(text || "").trim()
        if (dir) root.cwd = dir
      }
    }
  }

  Process {
    id: translateProcess
    running: false
    property string out: ""
    property string err: ""
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: translateProcess.out = text
    }
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: translateProcess.err = text
    }
    onStarted: { out = ""; err = "" }
    onExited: function(exitCode) {
      // Collectors finish just after exit; read them on the next tick.
      var code = exitCode
      Qt.callLater(function() { root.finishTranslate(translateProcess.out, translateProcess.err, code) })
    }
  }

  OverlayWindow {
    id: panel
    shown: root.opened
    WlrLayershell.namespace: "caiop-spell"

    Rectangle {
      anchors.fill: parent
      color: root.scrim
    }

    MouseArea {
      anchors.fill: parent
      onClicked: root.dismiss()
    }

    BorderSurface {
      id: card
      width: root.cardWidth
      height: content.implicitHeight + card.contentTopInset + card.contentBottomInset
      radius: root.cornerRadius
      anchors.horizontalCenter: parent.horizontalCenter
      y: Math.round(parent.height * 0.28)
      color: root.background
      borderSpec: root.borderSpec
      padding: root.contentMargin

      MouseArea { anchors.fill: parent; onClicked: {} }

      // Holds focus while no text field is editable (thinking, error).
      Item {
        id: keyCatcher
        anchors.fill: parent
        Keys.onPressed: function(event) {
          if (event.key === Qt.Key_Escape) {
            root.backToRequest()
            event.accepted = true
          } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && root.phase === "error") {
            root.translate()
            event.accepted = true
          }
        }
      }

      Column {
        id: content
        anchors.fill: parent
        anchors.topMargin: card.contentTopInset
        anchors.rightMargin: card.contentRightInset
        anchors.bottomMargin: card.contentBottomInset
        anchors.leftMargin: card.contentLeftInset
        spacing: root.contentSpacing

        Item {
          width: parent.width
          height: Math.max(Style.space(34), Style.font.heading + Style.spacing.controlPaddingY * 2)

          TextInput {
            id: requestInput
            anchors.fill: parent
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            selectByMouse: true
            readOnly: root.phase === "thinking"
            color: root.foreground
            opacity: root.phase === "request" ? 1 : 0.7
            selectionColor: root.selectedBackground
            selectedTextColor: root.selectedText
            font.family: root.fontFamily
            font.pixelSize: Style.font.heading
            onAccepted: root.translate()
            Keys.onPressed: function(event) {
              if (event.key === Qt.Key_Escape) {
                root.dismiss()
                event.accepted = true
              }
            }
          }

          Text {
            textFormat: Text.PlainText
            anchors.fill: parent
            verticalAlignment: Text.AlignVCenter
            visible: requestInput.text.length === 0
            text: strings.t("placeholder")
            color: root.foreground
            opacity: 0.45
            font.family: root.fontFamily
            font.pixelSize: Style.font.heading
            elide: Text.ElideRight
          }
        }

        Rectangle {
          width: parent.width
          height: 1
          color: root.foreground
          opacity: 0.12
          visible: root.phase !== "request"
        }

        // The answer: an editable command, a progress line, or the reason it failed.
        Item {
          width: parent.width
          height: visible ? Math.max(Style.space(30), resultText.implicitHeight, commandInput.contentHeight) : 0
          visible: root.phase !== "request"

          TextInput {
            id: commandInput
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: root.phase === "result"
            wrapMode: TextInput.WrapAnywhere
            selectByMouse: true
            color: root.foreground
            selectionColor: root.selectedBackground
            selectedTextColor: root.selectedText
            font.family: Style.font.family
            font.pixelSize: Style.font.title
            onAccepted: root.insert()
            Keys.onPressed: function(event) {
              if (event.key === Qt.Key_Escape) {
                root.backToRequest()
                event.accepted = true
              }
            }
          }

          Text {
            id: resultText
            textFormat: Text.PlainText
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: root.phase === "thinking" || root.phase === "error"
            wrapMode: Text.Wrap
            text: root.phase === "error" ? strings.t("error").arg(root.errorText) : strings.t("thinking")
            color: root.foreground
            opacity: root.phase === "thinking" ? pulse.value : 0.85
            font.family: root.fontFamily
            font.pixelSize: Style.font.title

            QtObject {
              id: pulse
              property real value: 0.7
            }
            SequentialAnimation {
              running: root.phase === "thinking" && root.opened
              loops: Animation.Infinite
              NumberAnimation { target: pulse; property: "value"; from: 0.7; to: 0.35; duration: Style.duration(700); }
              NumberAnimation { target: pulse; property: "value"; from: 0.35; to: 0.7; duration: Style.duration(700); }
            }
          }
        }

        Item {
          width: parent.width
          height: hints.implicitHeight

          Text {
            id: hints
            textFormat: Text.PlainText
            anchors.left: parent.left
            anchors.right: cwdText.left
            anchors.rightMargin: Style.spacing.md
            text: root.phase === "result" ? strings.t("hint.result")
              : root.phase === "error" ? strings.t("hint.error")
              : strings.t("hint.request")
            color: root.foreground
            opacity: 0.5
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
            elide: Text.ElideRight
          }

          Text {
            id: cwdText
            textFormat: Text.PlainText
            anchors.right: parent.right
            width: Math.min(implicitWidth, parent.width * 0.45)
            text: strings.t("in").arg(root.cwdLabel)
            color: root.foreground
            opacity: 0.5
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
            elide: Text.ElideLeft
            horizontalAlignment: Text.AlignRight
          }
        }
      }
    }
  }
}
