// Quick Resume's screen, drawn for the sandbox: what quickresume/QuickResume.qml
// draws over a frozen game, without the game. The screen is up only over a
// suspended game on Hyprland's focused workspace (QuickResume.js's onScreen),
// and shell mode has no Hyprland, so it was never drawn there.
// This lays out the same three things in the same order -- the frozen frame,
// Theme.scrim over it, and the real QuickResumeCard centred at the screen's
// width -- on an Overlay layer surface, as the screen is. What it does not
// have is the screen's own deciding: when it is up, which monitor, the
// keyboard's taking. tools/test-quick-resume.sh holds those.
//
// `sandbox-session scene quickresume` copies the installed shell, puts this
// beside its Shell.qml, so that it reaches every type and singleton the
// shell's root does, and runs it as a second Quickshell. It reads:
//
//   SCENE_GAME     the game, as ShellState.suspendedGames holds one (JSON)
//   SCENE_FRAME    the frozen frame under the shade, an image path
//   SCENE_FOCUS    the button with the focus: 0 Resume, 1 Steam, 2 Rest, 3 Quit
//   SCENE_ARMED    "1": Quit asked once, waiting for its second press
//   SCENE_PAD      the pad family drawn in the hints, and one pad counted;
//                  "" for none, which draws the keyboard's keys
import QtQuick
import Quickshell
import Quickshell.Wayland
import "quickresume"

ShellRoot {
    PanelWindow {
        id: win
        WlrLayershell.namespace: "qs-sandbox-scene"
        WlrLayershell.layer: WlrLayer.Overlay
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        anchors { top: true; bottom: true; left: true; right: true }

        Scaler {
            id: scaler
            currentWidth: Screen.width
            currentHeight: Screen.height
        }

        Image {
            anchors.fill: parent
            source: Quickshell.env("SCENE_FRAME") ? "file://" + Quickshell.env("SCENE_FRAME") : ""
            fillMode: Image.PreserveAspectCrop
        }
        Rectangle {
            anchors.fill: parent
            color: Theme.scrim
        }

        QuickResumeCard {
            id: card
            anchors.centerIn: parent
            width: Math.min(card.implicitWidth, parent.width - scaler.s(64))
            height: card.implicitHeight
            scaleFn: scaler.s
            textFn: scaler.ts
            game: JSON.parse(Quickshell.env("SCENE_GAME") || "null")
            now: Date.now() / 1000
            focus: true
            disarmMs: 3600000
            Component.onCompleted: {
                const pad = Quickshell.env("SCENE_PAD") || "";
                ShellState.padFamily = pad;
                // The scene's own shell runs no ControllerService, so the
                // count is set here: the card draws a pad's buttons only
                // with one (QuickResumeCard.qml, padHints).
                ShellState.padsConnected = pad !== "" ? 1 : 0;
                card.reset();
                const index = Number(Quickshell.env("SCENE_FOCUS") || 0);
                for (let i = 0; i < index; i++) { card.move("right"); }
                if (Quickshell.env("SCENE_ARMED") === "1") { card.press(); }
            }
        }
    }
}
