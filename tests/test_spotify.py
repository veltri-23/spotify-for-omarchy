"""Backend tests: run spotify.py against a fake Spotify API, no network or account."""
import importlib.util
import io
import json
import os
from pathlib import Path
import sys
import tempfile
import time
import unittest
from unittest import mock

sys.dont_write_bytecode = True
STATE = tempfile.mkdtemp(prefix="spotify-panel-test-")
os.environ["XDG_STATE_HOME"] = STATE
os.environ["XDG_CACHE_HOME"] = STATE
spec = importlib.util.spec_from_file_location("spotify", Path(__file__).parents[1] / "spotify.py")
spotify = importlib.util.module_from_spec(spec)
spec.loader.exec_module(spotify)

DEVICE = "0123456789abcdef0123456789abcdef01234567"
TRACK = "53pabicUMt71nzAQ8kw7uF"


class FakeSpotify:
  """Answers by (method, path prefix); records every call."""

  def __init__(self):
    self.routes = []
    self.calls = []

  def on(self, method, prefix, content=b"", kind="application/json"):
    if isinstance(content, (dict, list)):
      content = json.dumps(content).encode()
    self.routes.insert(0, (method, prefix, content, kind))

  def __call__(self, url, *, form=None, token=None, body=None, method=None, **_):
    verb = method or ("PUT" if body is not None else "POST" if form is not None else "GET")
    path = url.replace(spotify.API, "")
    self.calls.append((verb, path.split("?")[0], body))
    for route_method, prefix, content, kind in self.routes:
      if route_method == verb and path.startswith(prefix):
        if isinstance(content, Exception):
          raise content
        return content, kind
    raise AssertionError(f"unexpected request {verb} {path}")


def run(*argv):
  """The same error mapping the command line applies."""
  try:
    return spotify.main(*argv)
  except (spotify.PanelError, OSError, ValueError, TypeError, KeyError, AttributeError) as error:
    return {"error": spotify.error_key(error)}


class BackendTest(unittest.TestCase):
  def setUp(self):
    spotify.STATE_DIR.mkdir(parents=True, exist_ok=True)
    spotify.SESSION.write_text(json.dumps({
      "client_id": "0" * 32, "access_token": "a", "refresh_token": "r",
      "expires": time.time() + 3600, "scope": " ".join(sorted(spotify.SCOPES))}))
    self.api = FakeSpotify()
    self.original = spotify.request
    spotify.request = self.api

  def tearDown(self):
    spotify.request = self.original

  def test_writes_succeed_whatever_body_spotify_returns(self):
    actions = [
      ("player_setting", "shuffle", "true"), ("player_setting", "repeat", "track"),
      ("remote_action", "next", DEVICE), ("remote_action", "volume", DEVICE, "40"),
      ("enqueue", "track", TRACK), ("transfer", DEVICE), ("save_track", TRACK, "true"),
    ]
    for content, kind in ((b"", "text/plain"), (b"OK", "text/plain"), (b"{}", "application/json")):
      for verb in ("PUT", "POST", "DELETE"):
        self.api.on(verb, "/me/", content, kind)
      for action in actions:
        with self.subTest(body=content, action=action[0]):
          self.assertNotIn("error", run(*action) or {})

  def test_errors_name_the_actual_problem(self):
    def refusal(code, reason=""):
      body = json.dumps({"error": {"status": code, "reason": reason}}).encode()
      return spotify.HTTPError("https://api.spotify.com", code, "", {}, io.BytesIO(body))
    album = "1" * 22
    self.api.on("GET", "/albums/", refusal(404))
    self.assertEqual(run("browse", "album", album, "0"), {"error": "not_found"})
    self.api.on("POST", "/me/player/next", refusal(404))
    self.assertEqual(run("remote_action", "next", DEVICE), {"error": "no_device"})
    self.api.on("POST", "/me/player/previous", refusal(403, "UNKNOWN"))
    self.assertEqual(run("remote_action", "previous", DEVICE), {"error": "player_restricted"})
    self.api.on("PUT", "/me/player/play", refusal(403, "PREMIUM_REQUIRED"))
    self.assertEqual(run("remote_action", "play", DEVICE), {"error": "spotify_denied"})
    self.api.on("GET", "/playlists/", refusal(404))
    self.assertEqual(run("browse", "playlist", album, "0"), {"error": "playlist_limited"})

  def test_episode_plays_from_the_start_when_its_saved_position_is_unavailable(self):
    self.api.on("GET", "/episodes/", spotify.HTTPError("https://api.spotify.com", 404, "", {}, io.BytesIO(b"")))
    self.api.on("PUT", "/me/player/play", b"", "text/plain")
    self.assertEqual(run("play", "episode", "2" * 22, "0"), {})
    self.assertEqual(self.api.calls[-1][2], {"uris": ["spotify:episode:" + "2" * 22]})

  def test_liked_song_plays_within_all_of_liked_songs(self):
    self.api.on("GET", "/me", {"id": "listener"})
    self.api.on("PUT", "/me/player/play", b"X2TlNuQU8StuXakGyjpXYjTbcJA", "text/plain")
    self.assertEqual(run("play", "track", TRACK, "0", "collection", ""), {})
    self.assertEqual(self.api.calls[-1][2], {"context_uri": "spotify:user:listener:collection",
                                             "offset": {"uri": "spotify:track:" + TRACK}})

  def test_generated_playlist_mosaics_count_as_artwork(self):
    mosaic = "https://mosaic.scdn.co/60/" + "ab67616d0000485194c0a1fd729e61f0f8216b51" * 4
    item = {"type": "playlist", "id": "1" * 22, "name": "Hype", "images": [{"url": mosaic, "width": 60}]}
    self.assertEqual(spotify.row(item)["image"], mosaic)
    self.assertFalse(spotify.valid_image("https://example.com/image/" + "a" * 40))

  def test_offline_is_reported_as_offline(self):
    self.api.on("GET", "/me/tracks", spotify.URLError(OSError("Network is unreachable")))
    self.assertEqual(run("library", "track", "0"), {"error": "offline"})

  def test_second_copy_in_a_playlist_starts_at_its_own_position(self):
    playlist = "3" * 22
    copy = {"type": "track", "id": TRACK, "name": "Song", "album": {"name": "Deluxe"}}
    self.api.on("GET", "/playlists/", {"items": [{"item": copy}, {"item": copy}], "next": None})
    rows = run("browse", "playlist", playlist, "0")["rows"]
    self.assertEqual([(row["position"], row["album"]) for row in rows], [(0, "Deluxe"), (1, "Deluxe")])
    self.api.on("PUT", "/me/player/play", b"", "text/plain")
    run("play", "track", TRACK, "0", "playlist", playlist, "1")
    self.assertEqual(self.api.calls[-1][2]["offset"], {"position": 1})

  def test_skipping_to_a_queued_song_steps_through_the_queue(self):
    self.api.on("POST", "/me/player/next", b"X2TlNuQU8StuXakGyjpXYjTbcJA", "text/plain")
    self.assertEqual(run("skip_to", "3"), {})
    self.assertEqual([call[:2] for call in self.api.calls], [("POST", "/me/player/next")] * 3)
    self.assertEqual(run("skip_to", "0"), {"error": "request_failed"})

  def test_albums_can_be_pinned(self):
    album = "4" * 22
    pins = run("pin", "album", album, "Album", "")["pins"]
    self.assertEqual([(pin["kind"], pin["id"]) for pin in pins], [("album", album)])
    run("pin", "album", album, "Album", "")

  def test_easter_eggs_stay_on_unless_turned_off(self):
    self.assertTrue(spotify.load_preferences()["easterEggs"])
    run("preferences", "true", "false", "green", "false")
    self.assertEqual(spotify.load_preferences()["easterEggs"], False)
    run("preferences", "true", "false", "green")
    self.assertTrue(spotify.load_preferences()["easterEggs"])

  def test_rate_limit_reports_how_long_to_wait(self):
    from email.message import Message
    headers = Message()
    headers["Retry-After"] = "42"
    self.api.on("GET", "/me/tracks", spotify.HTTPError("https://api.spotify.com", 429, "", headers, io.BytesIO(b"")))
    with self.assertRaises(spotify.RateLimited) as caught:
      spotify.main("library", "track", "0")
    self.assertEqual(caught.exception.seconds, 42)
    self.assertEqual(spotify.error_key(caught.exception), "rate_limited")

  def test_used_up_quota_says_so_and_pauses_calls(self):
    body = io.BytesIO(b'{"error":{"status":429,"message":"Too many requests","reason":"QUOTA_EXCEEDED"}}')
    self.api.on("GET", "/me/library/contains", spotify.HTTPError("https://api.spotify.com", 429, "", {}, body))
    self.assertEqual(run("saved", TRACK), {"error": "quota_exceeded"})
    self.assertEqual(run("library", "track", "0"), {"error": "quota_exceeded"})
    self.assertEqual(len(self.api.calls), 1)
    run("disconnect")
    self.assertFalse(spotify.QUOTA.exists(), "signing out clears the pause, for a sign-in with another account")
    self.setUp()
    self.api.on("GET", "/me/library/contains", [True])
    self.assertEqual(run("saved", TRACK), {"saved": True, "id": TRACK})

  def test_playing_an_album_keeps_shuffle_on(self):
    self.api.on("GET", "/me/player", {"device": {"id": DEVICE, "name": "Desktop"}, "shuffle_state": True})
    self.api.on("PUT", "/me/player/", b"X2TlNuQU8StuXakGyjpXYjTbcJA", "text/plain")
    self.assertEqual(run("play", "album", "5" * 22, "0"), {})
    self.assertEqual([call[1] for call in self.api.calls if call[0] == "PUT"], ["/me/player/play", "/me/player/shuffle"])

  def test_censored_lyrics_are_restored(self):
    record = {"syncedLyrics": "[00:15.11] Used to stare at the clock and sh-\n"
                              "[00:32.03] N- know we be droppin' sh-\n"
                              "[00:42.22] Then I'm f- this cash off\n"
                              "[00:45.10] It's gon' be R-I-P, f**k it, s**t"}
    lines = [line["text"] for line in spotify.lyric_payload(record, 200)["lines"] if line.get("text")]
    self.assertEqual(lines, ["Used to stare at the clock and shit", "Nigga know we be droppin' shit",
                             "Then I'm fuckin' this cash off", "It's gon' be R-I-P, fuck it, shit"])

  def test_lyrics_that_were_never_censored_keep_their_hyphens(self):
    record = {"syncedLyrics": "[03:26.78] I'm not afraid to pull a-, man, stop\n[03:30.00] H-A-H-A, sh-sh-shake it"}
    lines = [line["text"] for line in spotify.lyric_payload(record, 240)["lines"] if line.get("text")]
    self.assertEqual(lines, ["I'm not afraid to pull a-, man, stop", "H-A-H-A, sh-sh-shake it"])

  def test_rows_say_whether_a_track_is_explicit(self):
    self.assertTrue(spotify.row({"type": "track", "id": TRACK, "name": "x", "explicit": True})["explicit"])
    self.assertFalse(spotify.row({"type": "track", "id": TRACK, "name": "x"})["explicit"])

  def test_a_style_saved_under_its_old_name_is_kept(self):
    spotify.write_state(spotify.PREFERENCES, {"progressStyle": "anakin"})
    self.assertEqual(spotify.load_preferences()["progressStyle"], "blue")

  def test_synced_lyrics_work_without_python_yaml(self):
    record = {"hasWordSync": True, "lyricsfile": "version: '1.0'\nlines: []",
              "syncedLyrics": "[00:01.00] First line\n[00:04.50] Second line"}
    with mock.patch.dict(sys.modules, {"yaml": None}):
      lines = [line["text"] for line in spotify.lyric_payload(record, 60)["lines"] if line.get("text")]
    self.assertEqual(lines, ["First line", "Second line"])

  def test_reads_still_require_json(self):
    self.api.on("GET", "/me/tracks", b"<html>maintenance</html>", "text/html")
    self.assertEqual(run("library", "track", "0"), {"error": "request_failed"})


if __name__ == "__main__":
  unittest.main()
