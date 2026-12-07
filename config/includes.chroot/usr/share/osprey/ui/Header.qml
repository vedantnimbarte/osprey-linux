import QtQuick
import QtQuick.Layouts

// Section title above a Group.
Text {
    Layout.fillWidth: true
    Layout.topMargin: 10
    leftPadding: 4
    color: Theme.hud ? Theme.accent : Theme.text
    font { family: Theme.font; pixelSize: Theme.t(13); weight: Font.DemiBold; capitalization: Theme.hud ? Font.AllUppercase : Font.MixedCase; letterSpacing: Theme.spread }
}
