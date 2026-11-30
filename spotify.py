#!/usr/bin/python3
"""User-initiated Spotify Web API and LRCLIB requests for the shell panel."""

import base64
import hashlib
import json
import os
from pathlib import Path
import re
import secrets
import sys
import tempfile
import time
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.error import HTTPError, URLError
from urllib.parse import parse_qs, urlencode, urlsplit
from urllib.request import HTTPRedirectHandler, Request, build_opener

ACCOUNTS = "https://accounts.spotify.com"
API = "https://api.spotify.com/v1"
REDIRECT = "http://127.0.0.1:48153/callback"
STATE_DIR = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "omarchy/spotify-panel"
SESSION = STATE_DIR / "session.json"
TRACK = re.compile(r"[A-Za-z0-9]{22}")


class PanelError(Exception):
  pass


class NoRedirect(HTTPRedirectHandler):
  def redirect_request(self, req, fp, code, msg, headers, newurl):
    return None


def request(url, *, form=None, token=None, body=None, limit=512 * 1024):
  headers = {"User-Agent": "Omarchy Spotify panel/1.1"}
  data = None
  if form is not None:
    data = urlencode(form).encode()
    headers["Content-Type"] = "application/x-www-form-urlencoded"
  if token is not None:
    headers["Authorization"] = f"Bearer {token}"
  if body is not None:
    data = json.dumps(body).encode()
    headers["Content-Type"] = "application/json"
  req = Request(url, data=data, headers=headers, method="PUT" if body is not None else None)
  with build_opener(NoRedirect()).open(req, timeout=8) as response:
    content = response.read(limit + 1)
    if len(content) > limit:
      raise PanelError("response_too_large")
    return content, response.headers.get_content_type()


def json_request(url, **options):
  content, _ = request(url, **options)
  return json.loads(content) if content else {}


def save_session(client, response, previous_refresh=""):
  access = response.get("access_token")
  refresh = response.get("refresh_token") or previous_refresh
  if not all(isinstance(x, str) and 0 < len(x) < 4096 for x in (access, refresh)):
    raise PanelError("sign_in_failed")
  session = {
    "client_id": client,
    "access_token": access,
    "refresh_token": refresh,
    "expires": time.time() + int(response["expires_in"]),
  }
  STATE_DIR.mkdir(mode=0o700, parents=True, exist_ok=True)
  with tempfile.NamedTemporaryFile(mode="w", dir=STATE_DIR, delete=False) as file:
    temp = Path(file.name)
    try:
      json.dump(session, file)
      file.close()
      temp.replace(SESSION)
    finally:
      temp.unlink(missing_ok=True)
  return access


def access_token():
  try:
    session = json.loads(SESSION.read_text())
  except (FileNotFoundError, ValueError):
    raise PanelError("connect")
  if session["expires"] > time.time() + 60:
    return session["access_token"]
  client = session["client_id"]
  refresh = session["refresh_token"]
  try:
    response = json_request(ACCOUNTS + "/api/token", form={
      "grant_type": "refresh_token",
      "refresh_token": refresh,
      "client_id": client,
    })
  except HTTPError as error:
    if error.code in (400, 401):
      raise PanelError("connect") from error
    raise
  return save_session(client, response, refresh)


def connect(client):
  if not re.fullmatch(r"[A-Fa-f0-9]{32}", client):
    raise PanelError("invalid_client")
  state = secrets.token_urlsafe(32)
  verifier = secrets.token_urlsafe(64)
  challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).decode().rstrip("=")
  result = {}

  class Callback(BaseHTTPRequestHandler):
    def do_GET(self):
      path = urlsplit(self.path)
      args = parse_qs(path.query)
      valid = path.path == "/callback" and secrets.compare_digest(args.get("state", [""])[0].encode(), state.encode())
      if valid:
        result["code"] = args.get("code", [""])[0]
      self.send_response(200 if valid else 400)
      self.send_header("Content-Type", "text/plain; charset=utf-8")
      self.send_header("Cache-Control", "no-store")
      self.end_headers()
      self.wfile.write(b"Return to the Omarchy Spotify panel." if valid else b"Invalid Spotify callback.")

    def log_message(self, *args):
      pass

  url = ACCOUNTS + "/authorize?" + urlencode({
    "client_id": client,
    "response_type": "code",
    "redirect_uri": REDIRECT,
    "state": state,
    "code_challenge_method": "S256",
    "code_challenge": challenge,
    "scope": "user-modify-playback-state",
  })
  # The browser receives only the authorize URL. Tokens stay in this process and
  # in the private session file, with no client secret needed.
  from subprocess import Popen, DEVNULL
  with HTTPServer(("127.0.0.1", 48153), Callback) as server:
    server.timeout = 1
    Popen(["xdg-open", url], stdout=DEVNULL, stderr=DEVNULL, start_new_session=True)
    deadline = time.monotonic() + 100
    while "code" not in result and time.monotonic() < deadline:
      server.handle_request()
  if not result.get("code"):
    raise PanelError("sign_in_failed")
  response = json_request(ACCOUNTS + "/api/token", form={
    "grant_type": "authorization_code",
    "client_id": client,
    "code": result["code"],
    "redirect_uri": REDIRECT,
    "code_verifier": verifier,
  })
  save_session(client, response)
  return {}


def search(query):
  payload = json_request(API + "/search?" + urlencode({
    "type": "track", "q": query[:160], "limit": 5,
  }), token=access_token())
  tracks = []
  for track in payload.get("tracks", {}).get("items", [])[:5]:
    if not isinstance(track, dict) or not TRACK.fullmatch(str(track.get("id", ""))):
      continue
    tracks.append({
      "id": track["id"],
      "title": str(track.get("name", ""))[:160],
      "artist": ", ".join(str(artist.get("name", ""))[:120] for artist in track.get("artists", [])[:4]),
    })
  return {"tracks": tracks}


def play(track):
  if not TRACK.fullmatch(track):
    raise PanelError("request_failed")
  return json_request(API + "/me/player/play", token=access_token(), body={"uris": [f"spotify:track:{track}"]})


def lyrics(title, artist, album, duration):
  fields = {"track_name": title[:160], "artist_name": artist[:160], "album_name": album[:160]}
  seconds = int(duration) if duration.isdecimal() and len(duration) <= 5 else 0
  if 0 < seconds < 86400:
    fields["duration"] = seconds
  base = "https://lrclib.net/api"
  try:
    payload = json_request(base + "/get-cached?" + urlencode(fields), limit=128 * 1024)
  except HTTPError as error:
    if error.code != 404:
      raise
    payload = {}

  text = payload.get("plainLyrics")
  if not isinstance(text, str) or not text.strip():
    # The same recording is often catalogued under a different release.
    # Match title and artist, then pick the closest duration and prefer the album.
    def normalize(name):
      return " ".join(str(name or "").casefold().split())

    matches = json_request(base + "/search?" + urlencode({
      "track_name": fields["track_name"], "artist_name": fields["artist_name"],
    }))
    candidates = []
    for match in matches[:20]:
      if not isinstance(match, dict) or normalize(match.get("trackName")) != normalize(title):
        continue
      if normalize(match.get("artistName")) != normalize(artist):
        continue
      line = match.get("plainLyrics")
      if not isinstance(line, str) or not line.strip():
        continue
      length = match.get("duration")
      if seconds and isinstance(length, (int, float)):
        distance = abs(seconds - length)
        if distance > 8:
          continue
      else:
        distance = 8
      same_album = normalize(match.get("albumName")) == normalize(album)
      candidates.append((not same_album, distance, line))
    if not candidates:
      raise PanelError("no_lyrics")
    text = min(candidates, key=lambda entry: entry[:2])[2]
  return {"lyrics": text.strip()[:16000]}

def artwork(url):
  if not re.fullmatch(r"https://i\.scdn\.co/image/[0-9a-f]{40}", url):
    return {}
  content, kind = request(url, limit=512 * 1024)
  if kind not in ("image/jpeg", "image/png"):
    return {}
  return {"image": f"data:{kind};base64," + base64.b64encode(content).decode()}


def main(action, *args):
  actions = {"connect": connect, "search": search, "play": play, "lyrics": lyrics, "artwork": artwork}
  if action == "status":
    return {"connected": SESSION.is_file()}
  if action == "disconnect":
    SESSION.unlink(missing_ok=True)
    return {}
  return actions[action](*args)


if __name__ == "__main__":
  try:
    output = main(*sys.argv[1:])
  except PanelError as error:
    output = {"error": str(error)}
  except HTTPError as error:
    key = {401: "connect", 403: "spotify_denied", 404: "no_device", 429: "rate_limited"}.get(error.code, "request_failed")
    output = {"error": key}
  except (OSError, URLError, ValueError, TypeError, KeyError, AttributeError):
    output = {"error": "request_failed"}
  print(json.dumps(output, ensure_ascii=True))
