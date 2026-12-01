import QtQuick
import QtTest
import "../../PanelRules.js" as Rules

// The Spotify panel keeps Omarchy's one-menu rule on its own monitor only.
TestCase {
  name: "PanelRules"

  function test_menu_on_same_monitor_takes_over() {
    verify(Rules.yieldsTo("DP-3", "DP-3"))
  }

  function test_menu_on_other_monitor_leaves_panel_open() {
    verify(!Rules.yieldsTo("DP-3", "HDMI-A-2"))
  }

  function test_unknown_monitor_falls_back_to_omarchy() {
    verify(Rules.yieldsTo("", "HDMI-A-2"))
    verify(Rules.yieldsTo("DP-3", ""))
  }

  function test_opening_takes_slot_when_free_or_own() {
    const own = {}
    verify(Rules.takesSlot(null, own, "", "DP-3"))
    verify(Rules.takesSlot(own, own, "HDMI-A-2", "DP-3"))
  }

  function test_opening_closes_a_menu_on_the_same_monitor() {
    verify(Rules.takesSlot({}, {}, "DP-3", "DP-3"))
  }

  function test_opening_leaves_a_menu_on_another_monitor() {
    verify(!Rules.takesSlot({}, {}, "HDMI-A-2", "DP-3"))
  }

  function test_unknown_menu_monitor_falls_back_to_omarchy() {
    verify(Rules.takesSlot({}, {}, "", "DP-3"))
  }
}
