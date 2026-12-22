pragma Singleton
import Quickshell

// Shown by Super+H and the Settings window. The binds themselves are in ~/.config/niri/binds.kdl
Singleton {
    readonly property var groups: [
        ["Open", [["D", "Search everything"], ["Return", "Terminal"], ["F", "Vivaldi"], ["E", "Files"], ["C", "Clipboard"], ["W", "Wallpapers"], ["P", "Gallery"], ["A", "Booru"], ["G", "Lisa"], ["Q", "Music"], ["K", "Phone"]]],
        ["Windows", [["← →", "Move along the strip"], ["↑ ↓", "Window or workspace above, below"], ["Ctrl + arrows", "Move the window"], ["Shift + arrows", "Resize"], ["Z", "Cycle width: ⅓ ½ ⅔ full"], ["M", "Maximize"], [", .", "Stack into, or out of, a column"], ["T", "Tabs in a column"], ["Shift + F", "Float"], ["Backspace", "Close (or Alt + F4)"]]],
        ["System", [["Tab", "Overview"], ["1 – 0", "Workspace"], ["Shift + 1 – 0", "Send to workspace"], ["B", "Quick settings"], ["I", "Settings"], ["N", "Wi-Fi"], ["V", "Sound"], ["S", "Calendar, notifications"], ["L", "Lock"], ["X", "Power"], ["R", "Restart Reel"], ["Print", "Screenshot"]]]]
}
