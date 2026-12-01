import QtQuick
import QtTest
import "../.."

// A clicked control must not keep the focus ring lit after the click, while
// a control reached with Tab still shows it.
Item {
  id: scene
  width: 300
  height: 200

  Item {
    id: home
    width: 10
    height: 10
    focus: true
  }

  Component {
    id: controlComponent
    SpotifyControl {
      x: 100
      y: 80
      ink: "white"
      highlightColor: "green"
      iconText: ">"
      property int presses: 0
      onClicked: presses++
    }
  }

  TestCase {
    name: "SpotifyControl"
    when: windowShown

    // Each test gets its own control: a simulated click leaves the test
    // pointer's hover on the control it clicked.
    function control() {
      mouseMove(scene, 5, 190)
      home.forceActiveFocus()
      const next = createTemporaryObject(controlComponent, scene)
      verify(next)
      waitForRendering(next)
      return next
    }

    function test_click_leaves_no_focus_ring() {
      const next = control()
      verify(home.activeFocus)
      mouseClick(next, next.width / 2, next.height / 2)
      compare(next.presses, 1)
      verify(!next._showFocusRing, "a clicked button must not keep its focus ring")
      verify(home.activeFocus, "focus goes back to where it was, so keys still work")
    }

    function test_enter_with_the_pointer_resting_on_it_keeps_focus() {
      const next = control()
      mouseMove(next, next.width / 2, next.height / 2)
      verify(next.hot)
      next.forceActiveFocus(Qt.TabFocusReason)
      keyClick(Qt.Key_Return)
      compare(next.presses, 1)
      verify(next.activeFocus, "a key press is not a click, so keyboard focus stays put")
    }

    function test_tab_focus_keeps_ring() {
      const next = control()
      verify(!next.hot)
      next.forceActiveFocus(Qt.TabFocusReason)
      verify(next.keyboardFocus)
      verify(next._showFocusRing, "a button reached from the keyboard shows where focus is")
    }
  }
}
