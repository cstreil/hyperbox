#include "menubar_panel.h"

#include <QtCore/QElapsedTimer>
#include <QtCore/QPointer>
#include <QtGui/QGuiApplication>
#include <QtGui/QWindow>

#import <AppKit/AppKit.h>

// AppKit objects here are owned under ARC only (build.rs sets -fobjc-arc).
#if !__has_feature(objc_arc)
#error "build with -fobjc-arc"
#endif

namespace {
// The space between the menu bar and the panel, and between the panel and the screen's edge.
constexpr int gap = 6;
// A click on the item takes the focus from the panel, which hides it, before the item gets the
// click.
constexpr qint64 sameClickMs = 250;

QPointer<QWindow> panel;
NSStatusBarButton *button = nil;
id outsideClicks = nil;
QElapsedTimer hidden;

NSWindow *nativeWindow()
{
    return ((__bridge NSView *)reinterpret_cast<void *>(panel->winId())).window;
}

void onHidden()
{
    hidden.start();
    [button highlight:NO];
    if (outsideClicks)
        [NSEvent removeMonitor:outsideClicks];
    outsideClicks = nil;
}

bool findPanel()
{
    if (panel)
        return true;
    for (QWindow *window : QGuiApplication::allWindows()) {
        if (window->objectName() != QLatin1String("trayPanel"))
            continue;
        panel = window;
        QObject::connect(window, &QWindow::activeChanged, window, [window] {
            if (!window->isActive())
                window->hide();
        });
        QObject::connect(window, &QWindow::visibleChanged, window, [](bool visible) {
            if (!visible)
                onHidden();
        });
        return true;
    }
    return false;
}

// Under the middle of the item, inside its screen. Qt counts from the top of the first screen,
// AppKit from its bottom.
void place(NSView *anchor)
{
    const NSRect item = anchor.window.frame;
    NSScreen *screen = anchor.window.screen ?: NSScreen.mainScreen;
    const NSRect room = screen.visibleFrame;
    const double x = qBound(NSMinX(room) + gap, NSMidX(item) - panel->width() / 2.0,
                            qMax(NSMinX(room) + gap, NSMaxX(room) - gap - panel->width()));
    const double top = NSMaxY(NSScreen.screens.firstObject.frame);
    panel->setPosition(qRound(x), qRound(top - NSMinY(item)) + gap);
}
} // namespace

void hyperbox_app_panel_show(NSView *anchor)
{
    if (!findPanel() || panel->isVisible())
        return;
    button = (NSStatusBarButton *)anchor;
    panel->create();
    place(anchor);
    NSWindow *window = nativeWindow();
    // The panel takes the keys while the app in front stays the active one, as a menu does.
    window.styleMask |= NSWindowStyleMaskNonactivatingPanel;
    window.collectionBehavior = NSWindowCollectionBehaviorMoveToActiveSpace
        | NSWindowCollectionBehaviorFullScreenAuxiliary | NSWindowCollectionBehaviorIgnoresCycle;
    // Qt hides a tool window while its app is not active.
    window.hidesOnDeactivate = NO;
    window.hasShadow = YES;
    panel->show();
    window.level = NSPopUpMenuWindowLevel;
    [window makeKeyAndOrderFront:nil];
    // The button drops its highlight at the end of the click.
    dispatch_async(dispatch_get_main_queue(), ^{
        if (panel && panel->isVisible())
            [button highlight:YES];
    });
    // A click in another app that takes no focus from the panel (the desktop, another menu bar
    // item).
    outsideClicks = [NSEvent
        addGlobalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown
                                              | NSEventMaskOtherMouseDown
                                      handler:^(NSEvent *) {
                                          if (panel)
                                              panel->hide();
                                      }];
}

bool hyperbox_app_panel_hide()
{
    if (panel && panel->isVisible()) {
        panel->hide();
        return true;
    }
    return hidden.isValid() && hidden.elapsed() < sameClickMs;
}
