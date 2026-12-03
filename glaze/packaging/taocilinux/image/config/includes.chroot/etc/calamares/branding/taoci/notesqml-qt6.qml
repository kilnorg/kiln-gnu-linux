/* Taoci GNU/Linux installer: Secure Boot notes (Calamares notesqml module, Qt 6 build). Keep in step with notesqml.qml. */
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Page {
    id: notes
    width: parent.width
    height: parent.height
    readonly property color ink: "#2B2926"
    readonly property color accent: "#D33A26"

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 32
        spacing: 16

        Text {
            text: "If this computer uses Secure Boot"
            color: notes.accent
            font.pointSize: 18
            font.bold: true
        }
        Text {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            color: notes.ink
            font.pointSize: 11
            text: "Taoci's kernel is signed with the Taoci key, which your computer's firmware does not know yet. " +
                  "The installer asks the firmware to trust it. At the first restart a blue screen titled " +
                  "\"Perform MOK management\" appears:"
        }
        Text {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            color: notes.ink
            font.pointSize: 11
            textFormat: Text.RichText
            text: "1. Choose <b>Enroll MOK</b>, then <b>Continue</b>, then <b>Yes</b>.<br>" +
                  "2. Type the password <b><font color=\"#D33A26\">taoci</font></b> (it is not shown while you type).<br>" +
                  "3. Choose <b>Reboot</b>."
        }
        Text {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            color: notes.ink
            font.pointSize: 11
            text: "If you miss that screen, nothing is lost: Taoci also installs the stock kernel signed for Secure Boot (Debian), " +
                  "and it starts by default until the key is enrolled. Run \"sudo taoci kernel enroll\" and restart " +
                  "to see the blue screen again; once the key is enrolled, the Taoci kernel becomes the default."
        }
        Text {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            color: "#6B655C"
            font.pointSize: 10
            text: "Without Secure Boot there is nothing to do: the Taoci kernel starts directly."
        }
        Item { Layout.fillHeight: true }
    }
}
