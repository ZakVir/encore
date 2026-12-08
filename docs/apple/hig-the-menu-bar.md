# The menu bar

URL: https://developer.apple.com/design/human-interface-guidelines/the-menu-bar

## Rules & Key Guidance
- On macOS and iPadOS, the top menu bar exposes top-level menus in standard order: **AppName**, **File**, **Edit**, **Format**, **View**, **App-specific menus**, **Window**, **Help** (plus Apple menu on leading edge and menu bar extras on trailing edge on macOS).
- **Preserve standard menus, items & shortcuts**: Support default system-defined menus, their ordering, standard icons, and standard keyboard shortcuts. Keep menu items consistently visible—disable unavailable items instead of hiding them.
- **Short menu titles**: Prefer short, one-word menu titles (title-style capitalization if multi-word) so menus scan easily and fit across display sizes.
- **App, File, Edit, Format menus**: Put *About* first in the App menu (followed by a separator), *Settings…* for app-level settings (document settings go in File), and *Quit* last. Prefer *Duplicate* over *Save As*, *Delete* over *Erase/Clear*, and clarify *Undo/Redo* targets (e.g., *Undo Typing*).
- **View & Window menus**: Provide a **View** menu even if you only support a subset (e.g., *Enter/Exit Full Screen*), with dynamic Show/Hide titles reflecting current state. Provide a **Window** menu even for single-window apps (for *Minimize* and *Zoom* via Full Keyboard Access). Keep window appearance commands in View and window management in Window.
- **App-specific menus**: Place custom menus between View and Window, ordered to reflect app hierarchy and from most to least general/common. Expose all app commands in the menu bar for discoverability, shortcuts, and Full Keyboard Access.
- **Dynamic menu items**: Use modifier-key alternate items (e.g., Option for *Minimize All* / *Quit and Keep Windows*) sparingly, require only a single modifier key, primarily in menu bar menus, and never as the sole way to perform a task.
- **iPadOS differences**: The iPadOS menu bar is hidden until revealed, centered, and lacks the Apple menu and menu bar extras—ensure all app functions remain accessible in the UI. Consider listing tabs in the View menu with key bindings.
- **macOS menu bar extras**: Use `MenuBarExtra` (24 pt bar height) with an SF Symbol/icon, show a menu (not a popover) on click unless too complex, let users opt in via Settings, and never rely on its constant visibility (the system may hide extras when space is tight; also consider a Dock menu).

## SwiftUI APIs
- `CommandMenu`
- `MenuBarExtra`
