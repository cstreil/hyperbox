#pragma once

@class NSView;

// The app's panel under the menu bar item (macOS, docs/adr/fork-0005): the QML window with the
// object name `trayPanel` (Main.qml). Call on the GUI thread.

// Shows it under `anchor`, the item's button.
void hyperbox_app_panel_show(NSView *anchor);
// Hides it. True also when the click that asks for this just hid it: that click closes the panel
// and must not open it again.
bool hyperbox_app_panel_hide();
