import QtQuick

// Test stand-in for Quickshell's focus grab: a test fires cleared() to act
// as a click outside the listed windows.
QtObject {
  property bool active
  property var windows: []
  signal cleared()
}
