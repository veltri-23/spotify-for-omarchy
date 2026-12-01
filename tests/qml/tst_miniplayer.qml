import QtQuick
import QtTest
import "../.."

// The hover mini player: it must stay up while the pointer is on its
// buttons, and go only once the pointer has left or a click lands elsewhere.
Item {
  id: scene
  width: 600
  height: 400

  QtObject {
    id: fakeController
    property bool miniOpen: true
    property color foreground: "white"
    property color accent: "green"
    property color onAccent
    property color cardColor: "black"
    property bool playing: true
    property string title: "A song"
    property string artist: "An artist"
    property string artUrl: ""
    property bool usingConnect: false
    property var remoteDevice: null
    property bool currentExplicit: false
    property bool showPosition: true
    property real position: 30
    property real duration: 120
    property bool canPrevious: true
    property bool canNext: true
    property bool canToggle: true
    property bool apiBusy: false
    property var bar: null
    property int toggles: 0
    function tr(key) { return key }
    function coverPath(url) { return "" }
    function timeLabel(seconds) { return String(seconds) }
    function skip(direction) {}
    function togglePlayback() { toggles++ }
  }

  Component {
    id: miniComponent
    MiniPlayer {
      x: 20
      y: 20
      controller: fakeController
      open: fakeController.miniOpen
      leaveGrace: 600
    }
  }

  TestCase {
    name: "MiniPlayer"
    when: windowShown

    function init() {
      fakeController.miniOpen = true
      fakeController.toggles = 0
      mouseMove(scene, scene.width - 5, scene.height - 5)
    }

    function card() {
      const mini = createTemporaryObject(miniComponent, scene)
      verify(mini)
      waitForRendering(mini)
      verify(!mini.pointerInside, "a card the pointer never entered is not held open")
      return mini
    }

    // Centre of the play button: the middle of the bottom row.
    function playPoint(mini) { return Qt.point(mini.width / 2, mini.height - mini.padding - 19) }

    function test_pointer_on_play_button_keeps_card() {
      const mini = card()
      mouseMove(mini, mini.padding + 32, mini.padding + 32)
      verify(mini.pointerInside)
      const play = playPoint(mini)
      mouseMove(mini, play.x, play.y)
      wait(mini.leaveGrace + 400)
      verify(mini.pointerPresent, "a pointer resting on Play, however fast it got there, is still in the card")
      mouseClick(mini, play.x, play.y)
      compare(fakeController.toggles, 1)
      verify(mini.pointerInside)
    }

    function test_resting_still_keeps_card() {
      const mini = card()
      mouseMove(mini, mini.padding + 32, mini.padding + 32)
      wait(5600)
      verify(mini.pointerInside, "a still pointer inside the card must not close it")
    }

    function test_leaving_by_an_edge_waits_for_the_grace() {
      const mini = card()
      mouseMove(mini, mini.width / 2, mini.padding + 20)
      // Last seen at the right edge, then nothing: the app window it moved
      // onto sends the card no leave event.
      mouseMove(mini, mini.width - 3, mini.padding + 20)
      wait(400)
      verify(mini.pointerInside, "a slip off the edge gets a grace period")
      tryVerify(() => !mini.pointerInside, 1500)
    }

    function test_coming_back_inside_the_grace_keeps_card() {
      const mini = card()
      mouseMove(mini, mini.width / 2, mini.padding + 20)
      mouseMove(scene, scene.width - 5, scene.height - 5)
      wait(300)
      verify(mini.pointerInside)
      mouseMove(mini, mini.width / 2, mini.padding + 20)
      wait(800)
      verify(mini.pointerInside, "returning within the grace keeps the card")
    }

    function test_leaving_closes_after_the_grace() {
      const mini = card()
      mouseMove(mini, mini.width / 2, mini.padding + 20)
      mouseMove(scene, scene.width - 5, scene.height - 5)
      wait(300)
      verify(mini.pointerInside)
      tryVerify(() => !mini.pointerInside, 1500)
    }

    function test_click_elsewhere_closes_card() {
      const mini = card()
      const grab = findChild(mini, "outsideClick")
      verify(grab)
      verify(!grab.active, "no focus grab before the pointer enters the card")
      mouseMove(mini, mini.width / 2, mini.padding + 20)
      verify(grab.active)
      grab.cleared()
      verify(!fakeController.miniOpen, "a click outside the card closes it")
    }
  }
}
