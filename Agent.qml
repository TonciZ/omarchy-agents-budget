import QtQuick
import Quickshell.Io

Item {
  id: root
  visible: false

  property string agentId: ""
  property string path: ""
  property var record: null
  property string parsedText: ""

  FileView {
    id: agentFile
    path: root.path
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.parse(text())
    onLoadFailed: { root.record = null; root.parsedText = "" }
  }

  function reload() { agentFile.reload() }

  function parse(content) {
    var text = String(content || "")
    var key = text.replace(/"updatedAt"\s*:\s*"[^"]*"/, "")
    if (root.record && key === root.parsedText) return
    try {
      var parsed = JSON.parse(text)
      root.record = parsed && typeof parsed === "object" ? parsed : null
      root.parsedText = root.record ? key : ""
    } catch (e) {
      console.warn("agents", "Ignoring bad usage record", root.path, e)
      root.record = null
      root.parsedText = ""
    }
  }
}
