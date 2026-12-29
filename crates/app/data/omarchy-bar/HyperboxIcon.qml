import QtQuick
import QtQuick.Shapes
import qs.Commons
import qs.Commons as Commons

// The one-color Hyprpost glyph (crates/desktop/data/icons/brand/draw.py): an envelope of four panes
// while mail waits, its outline when the inbox is clear.
Item {
  id: root

  property real iconSize: Style.font.icon
  property color color: Commons.Color.foreground
  property bool mailWaits: false

  implicitWidth: iconSize
  implicitHeight: iconSize

  Shape {
    width: 16
    height: 16
    scale: root.iconSize / 16
    transformOrigin: Item.TopLeft
    preferredRendererType: Shape.CurveRenderer

    ShapePath {
      strokeWidth: -1
      fillColor: !root.mailWaits ? "transparent" : root.color
      PathSvg { path: "M3.37 4.05 A0.50 0.50 0 0 1 3.69 3.17 L12.31 3.17 A0.50 0.50 0 0 1 12.63 4.05 L8.33 7.77 A0.50 0.50 0 0 1 7.67 7.77 Z" }
    }
    ShapePath {
      strokeWidth: -1
      fillColor: !root.mailWaits ? "transparent" : Qt.alpha(root.color, root.color.a * 0.8)
      PathSvg { path: "M1.38 4.95 A0.50 0.50 0 0 1 2.20 4.57 L6.53 8.30 A0.50 0.50 0 0 1 6.47 9.10 L2.14 11.86 A0.50 0.50 0 0 1 1.38 11.44 Z" }
    }
    ShapePath {
      strokeWidth: -1
      fillColor: !root.mailWaits ? "transparent" : Qt.alpha(root.color, root.color.a * 0.8)
      PathSvg { path: "M13.80 4.57 A0.50 0.50 0 0 1 14.62 4.95 L14.62 11.44 A0.50 0.50 0 0 1 13.86 11.86 L9.53 9.10 A0.50 0.50 0 0 1 9.47 8.30 Z" }
    }
    ShapePath {
      strokeWidth: -1
      fillColor: !root.mailWaits ? "transparent" : Qt.alpha(root.color, root.color.a * 0.6)
      PathSvg { path: "M7.73 9.66 A0.50 0.50 0 0 1 8.27 9.66 L11.78 11.90 A0.50 0.50 0 0 1 11.51 12.83 L4.49 12.83 A0.50 0.50 0 0 1 4.22 11.90 Z" }
    }
    ShapePath {
      strokeWidth: 1.3
      strokeColor: root.mailWaits ? "transparent" : root.color
      fillColor: "transparent"
      capStyle: ShapePath.RoundCap
      joinStyle: ShapePath.RoundJoin
      PathSvg { path: "M2.9 3.35 H13.1 A1.35 1.35 0 0 1 14.45 4.7 V11.3 A1.35 1.35 0 0 1 13.1 12.65 H2.9 A1.35 1.35 0 0 1 1.55 11.3 V4.7 A1.35 1.35 0 0 1 2.9 3.35 Z M2.1 4 L8 8.7 L13.9 4" }
    }
  }
}
