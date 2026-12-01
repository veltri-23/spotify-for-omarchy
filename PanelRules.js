.pragma library

// Which bar menus give way to which. Omarchy's bar keeps one menu open across
// all monitors; the Spotify panel keeps that rule on its own monitor only, so
// a menu opened on another monitor leaves it open. When a monitor isn't known,
// both fall back to Omarchy's rule.

// Whether the open panel closes for a bar menu that just opened on the
// focused monitor.
function yieldsTo(hostScreen, focusedScreen) {
  return !hostScreen || !focusedScreen || hostScreen === focusedScreen
}

// Whether opening the panel takes the bar's one-menu slot from the menu open
// now, which closes that menu. A menu on another monitor keeps it.
function takesSlot(activeMenu, ownKey, activeMenuScreen, hostScreen) {
  if (!activeMenu || activeMenu === ownKey) return true
  return !activeMenuScreen || !hostScreen || activeMenuScreen === hostScreen
}
