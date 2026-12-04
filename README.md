# QuickWheel GTA V

A GTA V-inspired radial application launcher for Wayland compositors like Hyprland and Niri, built with Quickshell. It brings the snappy muscle-memory feel of the weapon wheel to your desktop so launching apps, terminal tools, or games takes a quick flick and click without breaking flow.

![Preview](preview.png)

## Index

- [Features](#features)
- [Requirements](#requirements)
- [Setup & Usage](#setup--usage)
- [Controls](#controls)
- [Tweaking & Customization](#tweaking--customization)

## Features

- **8-Wedge Radial Wheel:** Canvas-rendered circular ring split into 8 equal 45° sectors with `1.4°` gaps, translucent dark fills, and a bright `#56b4e9` cyan gradient + outer arc highlight on the active slot.
- **Instant Search Filtering:** Auto-focused center pill `TextInput` filters `DesktopEntries.applications` in real time across app `name`, `genericName`, `comment`, and `id`.
- **Recent History Memory:** Saves your last 8 launched apps to `~/.cache/quickwheel-gta-v/recent.json` and populates the wheel with them on startup, backfilling any remaining slots with installed desktop apps.
- **Terminal App Support:** Detects `runInTerminal` desktop entries (such as `btop++`, `htop`, `nvim`) and launches them via `Quickshell.execDetached` inside `$TERMINAL` (falling back to `kitty`, `alacritty`, `foot`, `wezterm`, or `xterm` with `-e`).
- **Full-Screen Mouse Angle Tracking:** Calculates `Math.atan2` from screen center anywhere on screen—including inside the hollow center ring—so a quick cursor flick selects the matching wedge.
- **Full Keyboard Navigation:** Cycle clockwise/anticlockwise, jump top/bottom, type to filter, and hit `Enter` to launch without touching the mouse.
- **Compositor Blur & Vibrance:** Requests Wayland background blur via `BackgroundEffect.blurRegion` over a translucent full-screen backdrop (`WlrLayer.Overlay`, `WlrKeyboardFocus.Exclusive`).

## Requirements

On Arch Linux:

- `quickshell`
- `qt6-declarative` (pulled in by `quickshell`)
- A `wlr-layer-shell` Wayland compositor (Hyprland, Niri, Sway, etc.)
- An XDG icon theme (e.g., `hicolor-icon-theme`, `papirus-icon-theme`, `breeze-icons`) — missing icons fall back to a styled initial badge

## Setup & Usage

1. Clone the repository directly into your Quickshell config directory:

```bash
git clone https://github.com/SWIZ6/quickwheel-gta-v.git ~/.config/quickshell/quickwheel-gta-v
```

2. Test it standalone from a terminal:

```bash
qs -p ~/.config/quickshell/quickwheel-gta-v/shell.qml
```

### Hyprland (`~/.config/hypr/hyprland.lua`)

Bind a key to launch the wheel and enable layer blur on the `quickwheel-gta-v` namespace:

```lua
hl.layer_rule({
    name = "quickwheel-gta-v-blur",
    match = { namespace = "^quickwheel-gta-v$" },
    blur = true,
    ignore_alpha = 0.1,
})

hl.bind("SUPER, Space, exec, qs -p ~/.config/quickshell/quickwheel-gta-v/shell.qml")
```

For zero-lag persistent toggling with `qs ipc`, keep a background Quickshell daemon running with an `IpcHandler` toggling `overlay.visible` and bind:

```lua
hl.bind("SUPER, Space, exec, qs ipc -p ~/.config/quickshell/quickwheel-gta-v/shell.qml call wheel toggle")
```

### Niri (`~/.config/niri/config.kdl`)

Bind standalone launch or `qs ipc` toggle in your `binds` block:

```kdl
binds {
    // Standalone launch
    Mod+Space { spawn "qs" "-p" "/home/youruser/.config/quickshell/quickwheel-gta-v/shell.qml"; }

    // Zero-lag IPC toggle (when running a persistent Quickshell instance with IpcHandler)
    // Mod+Space { spawn "qs" "ipc" "-p" "/home/youruser/.config/quickshell/quickwheel-gta-v/shell.qml" "call" "wheel" "toggle"; }
}
```

## Controls

| Input | Action |
| :--- | :--- |
| **Move Mouse** | Highlights the wedge matching cursor angle (`Math.atan2`) anywhere outside a `3px` center point |
| **Left Click (Ring)** | Launches the hovered slot (`dist >= innerR` and `<= outerR + 10`) |
| **Left Click (Outside)** | Closes the launcher (`dist > outerR + 10`) |
| **Type** | Filters `DesktopEntries.applications` into the 8 slots and resets selection to slot `0` |
| **Right** / **Tab** | Steps selection to the next slot clockwise |
| **Left** / **Shift+Tab** | Steps selection to the previous slot anticlockwise |
| **Up** / **Down** | Jumps to top slot (`0`) or bottom slot (`4`) |
| **Enter** / **Return** | Launches the currently highlighted app and exits |
| **Escape** | Closes the launcher (`Qt.quit()`) |

## Tweaking & Customization

All visual constants live in [shell.qml](shell.qml). Geometry is driven by `outerR` and `innerR` on `overlay`, so icons, labels, container bounds, and click hit-tests scale automatically when you change them.

| Property / Setting | Location (`shell.qml`) | Default Value | Purpose |
| :--- | :--- | :--- | :--- |
| `outerR` | `overlay` | `320` | Outer radius of the wheel in pixels |
| `innerR` | `overlay` | `205` | Inner hollow radius of the wheel in pixels |
| `midR` | `overlay` | `(outerR + innerR) / 2` | Radius where slot icons and labels sit |
| `gapDeg` | `wheelCanvas.onPaint` | `1.4` | Angular gap (degrees) between wedges |
| Active outer arc width | `wheelCanvas.onPaint` | `7` (`ctx.lineWidth`) | Stroke width of the outer arc border |
| Active arc color | `wheelCanvas.onPaint` | `"#56b4e9"` | Highlighted wedge outer arc color |
| Inactive arc color | `wheelCanvas.onPaint` | `"rgb(47, 39, 38)"` | Inactive wedge outer arc color |
| Active wedge gradient | `wheelCanvas.onPaint` | `rgba(42,105,148,0.38)` → `rgba(86,180,233,0.72)` | Radial fill on hovered wedge |
| Inactive wedge fill | `wheelCanvas.onPaint` | `"rgba(10, 15, 22, 0.74)"` | Background fill on idle wedges |
| Backdrop color | `backdrop.color` | `Qt.rgba(4/255, 8/255, 14/255, 0.36)` | Full-screen dimmed tint behind blur |
| Slot delegate / icon size | `Repeater` delegate | `90×68` / `40×40` (`scale: 1.15` active) | Icon container and hover zoom |
| Search pill size & border | Center `Rectangle` | `200×36`, `radius: 18`, `#56b4e9` (`1.5px`) | Center search bar dimensions and outline |
