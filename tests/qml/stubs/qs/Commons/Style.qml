pragma Singleton
import QtQuick

// Test stand-in for Omarchy's Style: plain sizes, no theme files.
QtObject {
  function space(n) { return n }
  readonly property QtObject font: QtObject {
    property string family: "sans"
    property int caption: 11
    property int body: 13
    property int title: 15
    property int iconLarge: 24
  }
}
