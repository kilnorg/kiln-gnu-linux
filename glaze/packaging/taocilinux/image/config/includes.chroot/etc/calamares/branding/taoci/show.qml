/* Taoci GNU/Linux installer slideshow (Calamares slideshowAPI 2).
 * Glaze Clay look: paper background, ink text, red accents. Text only plus the Taoci logo, no external assets. */
import QtQuick 2.15
import calamares.slideshow 1.0

Presentation {
    id: presentation

    readonly property color paper: "#F5F2EA"
    readonly property color ink: "#2B2926"
    readonly property color accent: "#D33A26"
    readonly property color line: "#CFC6B4"

    function nextSlide() { presentation.goToNextSlide(); }

    Timer {
        id: advanceTimer
        interval: 9000
        running: presentation.activatedInCalamares
        repeat: true
        onTriggered: nextSlide()
    }

    Rectangle {
        anchors.fill: parent
        color: presentation.paper
        z: -1
    }

    component TaociSlide: Slide {
        property string heading: ""
        property string body: ""

        Rectangle {
            id: card
            anchors.centerIn: parent
            width: Math.min(parent.width - 48, 640)
            height: Math.min(parent.height - 48, 300)
            color: "#FBF9F4"
            border.color: presentation.ink
            border.width: 1
            radius: 6

            /* hard offset shadow, as Glaze popovers */
            Rectangle {
                z: -1
                x: 4; y: 4
                width: parent.width; height: parent.height
                radius: 6
                color: presentation.line
            }

            Image {
                id: mark
                source: "symbol.png"
                width: 64; height: 64
                fillMode: Image.PreserveAspectFit
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.margins: 24
            }
            Text {
                id: title
                text: heading
                color: presentation.ink
                font.pixelSize: 24
                font.weight: Font.DemiBold
                wrapMode: Text.WordWrap
                anchors.left: mark.right
                anchors.right: parent.right
                anchors.verticalCenter: mark.verticalCenter
                anchors.leftMargin: 16
                anchors.rightMargin: 24
            }
            Rectangle {
                id: rule
                height: 3; width: 48
                color: presentation.accent
                anchors.left: parent.left
                anchors.top: mark.bottom
                anchors.margins: 24
            }
            Text {
                text: body
                color: presentation.ink
                font.pixelSize: 15
                lineHeight: 1.25
                wrapMode: Text.WordWrap
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: rule.bottom
                anchors.margins: 24
            }
        }
    }

    TaociSlide {
        heading: "Installing Taoci GNU/Linux"
        body: "This is the same system you tried in the live session, based on Debian testing, with the Glaze desktop. The installer is copying it to your disk now."
    }
    TaociSlide {
        heading: "The Glaze desktop"
        body: "Open apps from the Start menu and switch between them on the taskbar. Glaze Settings changes the theme, the taskbar and the wallpaper."
    }
    TaociSlide {
        heading: "Apps"
        body: "Firefox and the Taoci apps are installed: Files, Terminal, Text, Viewer, Calculator and Monitor. Get more in the Taoci Store, which installs from Debian and Flathub, or with apt."
    }
    TaociSlide {
        heading: "After the restart"
        body: "Log in on the first console with the account you just created and Glaze starts. That account can use sudo. With Secure Boot on, a blue MOK screen comes first: Enroll MOK, Continue, Yes, password taoci, Reboot."
    }

    function onActivate() {
        presentation.currentSlide = 0;
    }
    function onLeave() {
    }
}
