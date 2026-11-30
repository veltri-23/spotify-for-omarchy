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


LRC_TIME = re.compile(r"\[(\d{1,3}):([0-5]\d)(?:[.:](\d{1,3}))?\]")
MAX_LYRIC_MS = 3600 * 1000


def lyric_time(value):
  return type(value) is int and 0 <= value <= MAX_LYRIC_MS


def word_synced_lines(record):
  source = record.get("lyricsfile")
  if not record.get("hasWordSync") or not isinstance(source, str) or len(source) > 100000:
    return []
  try:
    import yaml
  except ImportError:
    return []  # The LRC line timestamps still work without python-yaml.
  try:
    # Bound nesting and reject aliases before constructing any Python objects.
    depth = 0
    for event in yaml.parse(source):
      if isinstance(event, yaml.AliasEvent) or getattr(event, "anchor", None):
        return []
      if isinstance(event, (yaml.MappingStartEvent, yaml.SequenceStartEvent)):
        depth += 1
        if depth > 12:
          return []
      elif isinstance(event, (yaml.MappingEndEvent, yaml.SequenceEndEvent)):
        depth -= 1
    document = yaml.safe_load(source)
  except (yaml.YAMLError, ValueError, TypeError):
    return []
  if not isinstance(document, dict) or document.get("version") != "1.0":
    return []
  lines = document.get("lines")
  if not isinstance(lines, list):
    return []
  result = []
  for line in lines[:400]:
    if not isinstance(line, dict) or not lyric_time(line.get("start_ms")):
      continue
    text, start = line.get("text"), line["start_ms"]
    if not isinstance(text, str) or not text.strip() or len(text) > 512:
      continue
    segments = line.get("words")
    words = []
    if isinstance(segments, list):
      for segment in segments[:96]:
        if not isinstance(segment, dict):
          continue
        part, when = segment.get("text"), segment.get("start_ms")
        if isinstance(part, str) and 0 < len(part) <= 160 and lyric_time(when):
          words.append({"text": part, "start": when})
    if "".join(word["text"] for word in words) != text:
      words = []
    result.append({"text": text, "start": start, "words": words})
  return result


def lrc_lines(source):
  if not isinstance(source, str):
    return []
  rows = []
  for line in source[:50000].splitlines()[:400]:
    stamps = list(LRC_TIME.finditer(line))
    if not stamps or stamps[0].start() != 0:
      continue
    text = line[stamps[-1].end():].strip()[:512]
    for minutes, seconds, fraction in (stamp.groups() for stamp in stamps[:8]):
      when = (int(minutes) * 60 + int(seconds)) * 1000 + int((fraction or "").ljust(3, "0"))
      if lyric_time(when):
        rows.append({"text": text, "start": when, "words": []})
  return rows[:400]


def lyric_payload(record, seconds):
  rows = word_synced_lines(record) or lrc_lines(record.get("syncedLyrics"))
  if not any(row["text"] for row in rows):
    plain = record.get("plainLyrics")
    if not isinstance(plain, str) or not plain.strip():
      return {}
    return {"lines": [{"text": line[:512]} for line in plain.strip()[:16000].splitlines()[:400]], "timed": False}

  rows.sort(key=lambda row: row["start"])
  for index, line in enumerate(rows):
    if line["words"] or not line["text"]:
      continue
    parts = re.findall(r"\S+\s*", line["text"])
    # Spread untimed words across the line and cap the estimate during rests.
    boundary = rows[index + 1]["start"] if index + 1 < len(rows) else seconds * 1000
    span = max(0, min(boundary - line["start"], len(parts) * 450))
    line["words"] = [
      {"text": word, "start": line["start"] + span * n // len(parts)}
      for n, word in enumerate(parts)
    ]
    line["estimated"] = True
  return {"lines": rows, "timed": True}


def lyrics(title, artist, album, duration):
  fields = {"track_name": title[:160], "artist_name": artist[:160], "album_name": album[:160]}
  seconds = int(duration) if duration.isdecimal() and len(duration) <= 5 else 0
  if 0 < seconds <= 3600:
    fields["duration"] = seconds
  base = "https://lrclib.net/api"
  try:
    payload = json_request(base + "/get-cached?" + urlencode(fields), limit=256 * 1024)
  except HTTPError as error:
    if error.code != 404:
      raise
    payload = {}

  if not lyric_payload(payload, seconds):
    # The same recording is often catalogued under a different release.
    # Match title and artist, then pick the closest duration and prefer the album.
    def normalize(name):
      return " ".join(str(name or "").casefold().split())

    matches = json_request(base + "/v2/search?" + urlencode({
      "track_name": fields["track_name"], "artist_name": fields["artist_name"],
    }))
    candidates = []
    for match in matches[:20]:
      if not isinstance(match, dict) or normalize(match.get("trackName")) != normalize(title):
        continue
      if normalize(match.get("artistName")) != normalize(artist):
        continue
      record_id = match.get("id")
      if type(record_id) is not int or not 0 < record_id <= 2**63 - 1:
        continue
      if not (match.get("hasPlainLyrics") or match.get("hasSyncedLyrics") or match.get("hasWordSync")):
        continue
      length = match.get("duration")
      if seconds and isinstance(length, (int, float)):
        distance = abs(seconds - length)
        if distance > 8:
          continue
      else:
        distance = 8
      same_album = normalize(match.get("albumName")) == normalize(album)
      timing_quality = 0 if match.get("hasWordSync") else 1 if match.get("hasSyncedLyrics") else 2
      candidates.append((not same_album, distance, timing_quality, record_id))
    if not candidates:
      raise PanelError("no_lyrics")
    record_id = min(candidates)[3]
    payload = json_request(f"{base}/get/{record_id}", limit=256 * 1024)
  result = lyric_payload(payload, seconds)
  if not result:
    raise PanelError("no_lyrics")
  return result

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
