// The sandbox's backdrop: an image on the background layer of every output,
// under everything the shell draws, as a wallpaper is on the machine. sway in
// the box has no swaybg, and the shell's wallpaper is awww's, which the image
// does not carry, so the screen under the shell is black there. Glass over
// black shows nothing of itself: a UI audit drew every surface
// over a photograph through a Quickshell like this one, started by hand.
//
// `sandbox-session backdrop <image>` copies this file into the session's
// state and runs it as a Quickshell of its own, which reads:
//
//   BACKDROP_IMAGE   the image, a path in the box
//
// Nothing of the shell's is imported, so it draws the same over any shell.
import QtQuick
import Quickshell
import Quickshell.Wayland

ShellRoot {
    Variants {
        model: Quickshell.screens

        PanelWindow {
            required property var modelData
            screen: modelData
            WlrLayershell.namespace: "qs-sandbox-backdrop"
            WlrLayershell.layer: WlrLayer.Background
            // Under the bar as a wallpaper is: an exclusive zone of its own
            // would move it, and the shell's would move the backdrop.
            exclusionMode: ExclusionMode.Ignore
            color: "black"
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            Image {
                anchors.fill: parent
                source: Quickshell.env("BACKDROP_IMAGE") ? "file://" + Quickshell.env("BACKDROP_IMAGE") : ""
                fillMode: Image.PreserveAspectCrop
                // Drawn once, before the first capture is taken, rather than
                // after a frame of black.
                asynchronous: false
            }
        }
    }
}
