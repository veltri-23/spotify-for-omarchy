#!/usr/bin/python3
"""User-initiated Spotify Web API and LRCLIB requests for the shell panel."""

from fcntl import flock, LOCK_EX
import hashlib
import json
import os
from pathlib import Path
import re
import sys
import tempfile
import time
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode

ACCOUNTS = "https://accounts.spotify.com"
API = "https://api.spotify.com/v1"
REDIRECT = "http://127.0.0.1:48153/callback"
STATE_DIR = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "omarchy/spotify-panel"
SESSION = STATE_DIR / "session.json"
# When Spotify said the developer account's quota was used up. Calls pause
# until QUOTA_PAUSE has passed, since retrying sooner only spends more.
QUOTA = STATE_DIR / "quota.json"
QUOTA_PAUSE = 15 * 60
PINS = STATE_DIR / "pins.json"
PREFERENCES = STATE_DIR / "preferences.json"
COVER_CACHE = (Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "omarchy/spotify-covers").absolute()
PROGRESS_STYLES = ("standard", "green", "blue", "purple", "red")
# Earlier names for the same styles, so a saved choice survives the rename.
RENAMED_STYLES = {"luke": "green", "anakin": "blue", "mace": "purple"}
COVER_FILES = re.compile(r"[0-9a-f]{40}\.(jpg|png)")
SESSION_LOCK = STATE_DIR / "session.lock"
BASE_SCOPES = {
  "user-modify-playback-state", "user-read-playback-state", "user-read-currently-playing",
  "playlist-read-private", "playlist-read-collaborative", "user-library-read", "user-read-playback-position",
}
PLAYLIST_SCOPES = {"playlist-modify-private", "playlist-modify-public", "user-read-private"}
SCOPES = BASE_SCOPES | PLAYLIST_SCOPES | {"user-library-modify", "user-read-recently-played"}
TRACK = re.compile(r"[A-Za-z0-9]{22}")


class PanelError(Exception):
  pass


class RateLimited(PanelError):
  """Spotify asked the client to wait; `seconds` comes from its Retry-After header."""

  def __init__(self, seconds):
    super().__init__("rate_limited")
    self.seconds = seconds


def request(url, *, form=None, token=None, body=None, method=None, limit=512 * 1024, timeout=8):
  from urllib.request import HTTPRedirectHandler, Request, build_opener

  class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
      return None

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
  req = Request(url, data=data, headers=headers, method=method or ("PUT" if body is not None else None))
  with build_opener(NoRedirect()).open(req, timeout=timeout) as response:
    content = response.read(limit + 1)
    if len(content) > limit:
      raise PanelError("response_too_large")
    return content, response.headers.get_content_type()


def json_request(url, **options):
  content, _ = request(url, **options)
  return json.loads(content) if content else {}


def save_session(client, response, previous_refresh="", previous_scope=""):
  access = response.get("access_token")
  refresh = response.get("refresh_token") or previous_refresh
  if not all(isinstance(x, str) and 0 < len(x) < 4096 for x in (access, refresh)):
    raise PanelError("sign_in_failed")
  session = {
    "client_id": client,
    "access_token": access,
    "refresh_token": refresh,
    "expires": time.time() + int(response["expires_in"]),
    "scope": response.get("scope") or previous_scope,
  }
  write_state(SESSION, session)
  return access


def write_state(target, payload):
  STATE_DIR.mkdir(mode=0o700, parents=True, exist_ok=True)
  with tempfile.NamedTemporaryFile(mode="w", dir=STATE_DIR, delete=False) as file:
    temp = Path(file.name)
    try:
      json.dump(payload, file)
      file.close()
      temp.replace(target)
    finally:
      temp.unlink(missing_ok=True)


def read_session():
  try:
    session = json.loads(SESSION.read_text())
  except (FileNotFoundError, ValueError) as error:
    raise PanelError("connect") from error
  if not isinstance(session, dict) or not session.get("client_id"):
    raise PanelError("connect")
  return session


def session_lock():
  STATE_DIR.mkdir(mode=0o700, parents=True, exist_ok=True)
  return SESSION_LOCK.open("a")


def access_token():
  session = read_session()
  if session["expires"] > time.time() + 60:
    return session["access_token"]
  # Now Playing and the library can both need a fresh token at the same time.
  with session_lock() as lock:
    flock(lock, LOCK_EX)
    session = read_session()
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
    return save_session(client, response, refresh, session.get("scope", ""))


def connect(client, fresh=True):
  import base64
  import hashlib
  import secrets
  from http.server import BaseHTTPRequestHandler, HTTPServer
  from urllib.parse import parse_qs, urlsplit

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
    "scope": " ".join(sorted(SCOPES)),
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
  with session_lock() as lock:
    flock(lock, LOCK_EX)
    save_session(client, response, previous_scope=" ".join(sorted(SCOPES)))
  # A new sign-in may use another developer account, with its own quota.
  # Reconnecting keeps the same Client ID, so the same quota.
  if fresh:
    QUOTA.unlink(missing_ok=True)
  return session_status()


def session_status():
  try:
    session = read_session()
  except PanelError:
    return {"connected": False, "expanded": False, "preferences": load_preferences()}
  granted = set(session.get("scope", "").split())
  return {
    "connected": True, "expanded": BASE_SCOPES <= granted, "pins": load_pins(),
    "preferences": load_preferences(),
    "saveAccess": "user-library-modify" in granted,
    "playlistAccess": PLAYLIST_SCOPES <= granted,
    "historyAccess": "user-read-recently-played" in granted,
  }


def reconnect():
  return connect(read_session()["client_id"], fresh=False)



def spotify_reason(error):
  try:
    detail = json.loads(error.read(4096) or b"{}").get("error") or {}
  except (OSError, ValueError, AttributeError):
    return ""
  return detail.get("reason", "") if isinstance(detail, dict) else ""


def quota_paused():
  try:
    return time.time() < float(json.loads(QUOTA.read_text())["since"]) + QUOTA_PAUSE
  except (OSError, ValueError, TypeError, KeyError):
    return False


def spotify(path, params=None, **options):
  # Every Client ID on a Spotify developer account shares one quota. Once
  # it's used up, Spotify refuses everything for a while, unlike the brief
  # waits of a rate limit.
  if quota_paused():
    raise PanelError("quota_exceeded")
  url = API + path
  if params:
    url += "?" + urlencode(params)
  token = access_token()
  try:
    content, _ = request(url, token=token, **options)
  except HTTPError as error:
    player = path.startswith("/me/player")
    if error.code == 429:
      if spotify_reason(error) == "QUOTA_EXCEEDED":
        write_state(QUOTA, {"since": time.time()})
        raise PanelError("quota_exceeded") from error
      wait = str((error.headers or {}).get("Retry-After") or "")
      raise RateLimited(int(wait) if re.fullmatch(r"\d{1,5}", wait) else 0) from error
    if error.code == 404 and not player:
      raise PanelError("not_found") from error
    if error.code == 403 and player and spotify_reason(error) != "PREMIUM_REQUIRED":
      # Skipping past the start of a context, seeking an ad, and similar
      # commands the device refuses right now.
      raise PanelError("player_restricted") from error
    raise
  if not content:
    return {}
  writing = (options.get("method") or ("PUT" if options.get("body") is not None else "GET")) != "GET"
  try:
    return json.loads(content)
  except ValueError:
    # A successful write may answer with an empty or plain-text body; only
    # reads need the JSON they asked for.
    if writing:
      return {}
    raise


def spotify_id(value):
  if not TRACK.fullmatch(value):
    raise PanelError("request_failed")
  return value


def device_id(value):
  if not re.fullmatch(r"[A-Za-z0-9_-]{1,128}", value):
    raise PanelError("request_failed")
  return value


def clean(value):
  return value[:160] if isinstance(value, str) else ""


def cover_url(images):
  urls = [
    (image.get("width") or 9999, image.get("url", ""))
    for image in images[:8] if isinstance(image, dict) and valid_image(image.get("url", ""))
  ]
  return min(urls, key=lambda image: image[0] if isinstance(image[0], int) else 9999)[1] if urls else ""


# Spotify artwork hosts: covers, newer CDN covers, and the mosaics Spotify
# generates for playlists without a cover of their own.
IMAGE_URL = re.compile(r"https://(?:i\.scdn\.co/image/[0-9a-f]{40}|image-cdn-(?:ak|fa)\.spotifycdn\.com/image/[0-9a-f]{40}"
                       r"|mosaic\.scdn\.co/(?:60|300|640)/(?:[0-9a-f]{40}){1,4})")


def valid_image(url):
  return isinstance(url, str) and bool(IMAGE_URL.fullmatch(url))


def row(item, kind=""):
  if not isinstance(item, dict):
    return None
  kind = item.get("type", kind)
  identifier = item.get("id")
  if kind not in ("track", "album", "artist", "playlist", "show", "episode"):
    return None
  if not isinstance(identifier, str) or not TRACK.fullmatch(identifier):
    return None
  album = item.get("album") or {}
  show = item.get("show") or {}
  owner = item.get("owner") or {}
  resume = item.get("resume_point") or {}
  progress = resume.get("resume_position_ms", 0) if not resume.get("fully_played") else 0
  credit = ", ".join(clean(person.get("name")) for person in (item.get("artists") or [])[:4] if isinstance(person, dict))
  subtitle = credit or clean(show.get("name")) or clean(item.get("publisher")) or clean(owner.get("display_name"))
  image = cover_url(item.get("images") or album.get("images") or show.get("images") or [])
  return {
    "id": identifier, "kind": kind, "title": clean(item.get("name")), "subtitle": subtitle,
    "image": image, "resume": progress if type(progress) is int and 0 < progress <= 24 * 3600000 else 0,
    "url": f"https://open.spotify.com/{kind}/{identifier}",
    "playable": item.get("is_playable") is not False,
    # Tells apart versions of one song that share a title and artist.
    "album": clean(album.get("name")) if kind == "track" else "",
    "explicit": item.get("explicit") is True,
  }


PAGE = 10


def page_result(payload, unpack=lambda item: item, kind="", offset=0):
  items = [row(unpack(item), kind) for item in (payload.get("items") or [])[:PAGE]]
  return {"rows": [item for item in items if item], "next": offset + PAGE if payload.get("next") else 0}


def search(query, kind="track", offset="0"):
  if kind not in ("track", "album", "artist", "playlist", "show", "episode"):
    raise PanelError("request_failed")
  start = page_offset(offset)
  data = spotify("/search", {"type": kind, "q": query[:160], "limit": PAGE, "offset": start})
  return page_result(data.get(kind + "s") or {}, kind=kind, offset=start)


def page_offset(offset):
  if not re.fullmatch(r"\d{1,5}", offset):
    raise PanelError("request_failed")
  return int(offset)


def library(kind, offset="0"):
  paths = {"playlist": "/me/playlists", "track": "/me/tracks", "album": "/me/albums",
           "show": "/me/shows", "episode": "/me/episodes"}
  if kind not in paths:
    raise PanelError("request_failed")
  start = page_offset(offset)
  result = spotify(paths[kind], {"limit": PAGE, "offset": start})
  unpack = lambda item: item if kind == "playlist" else (item or {}).get(kind)
  page = page_result(result, unpack, kind, start)
  return {**page, "pins": load_pins() if kind == "playlist" else []}


def browse(kind, identifier, offset="0", mode=""):
  identifier = spotify_id(identifier)
  start = page_offset(offset)
  params = {"limit": PAGE, "offset": start}
  if kind == "playlist":
    try:
      meta = spotify(f"/playlists/{identifier}", {"fields": "snapshot_id"}) if mode == "edit" else {}
      data = spotify(f"/playlists/{identifier}/items", params)
    except (HTTPError, PanelError) as error:
      if getattr(error, "code", None) == 403 or str(error) == "not_found":
        raise PanelError("playlist_limited") from error
      raise
    result = page_result(data, lambda item: (item or {}).get("item") or (item or {}).get("track"), offset=start)
    # A playlist can hold the same track twice; its position names the copy.
    indexed = []
    for index, wrapper in enumerate((data.get("items") or [])[:PAGE], start):
      item = row((wrapper or {}).get("item") or (wrapper or {}).get("track"))
      if item:
        indexed.append({**item, "position": index, **({"playlistIndex": index} if mode == "edit" else {})})
    result["rows"] = indexed
    if mode == "edit":
      result.update(snapshot=meta.get("snapshot_id", ""),
                    total=data.get("total") if type(data.get("total")) is int else start + len(indexed))
    return result
  if kind == "album":
    return page_result(spotify(f"/albums/{identifier}/tracks", params), kind="track", offset=start)
  if kind == "artist":
    return page_result(spotify(f"/artists/{identifier}/albums", params), kind="album", offset=start)
  if kind == "show":
    return page_result(spotify(f"/shows/{identifier}/episodes", params), kind="episode", offset=start)
  raise PanelError("request_failed")


def queue():
  data = spotify("/me/player/queue")
  items = [row(item) for item in (data.get("queue") or [])[:50]]
  return {"rows": [item for item in items if item], "current": row(data.get("currently_playing"))}


def play(kind, identifier, resume="0", context_kind="", context_id="", position=""):
  identifier = spotify_id(identifier)
  uri = f"spotify:{kind}:{identifier}"
  keep_shuffle = False
  if kind in ("playlist", "album"):
    body = {"context_uri": uri}
    # Starting a whole album or playlist turns Spotify's Shuffle off; put the
    # listener's setting back once it plays.
    keep_shuffle = player_state().get("shuffle", False)
  elif kind in ("track", "episode"):
    if kind == "track" and context_kind in ("album", "playlist"):
      context = spotify_id(context_id)
      offset = {"position": int(position)} if re.fullmatch(r"\d{1,5}", position) else {"uri": uri}
      body = {"context_uri": f"spotify:{context_kind}:{context}", "offset": offset}
    elif kind == "track" and context_kind == "collection":
      # Liked Songs as a whole, so Next, Shuffle, and Repeat cover the full
      # library and Spotify keeps the listener's Shuffle setting.
      user = spotify("/me").get("id")
      if not isinstance(user, str) or not re.fullmatch(r"[A-Za-z0-9._-]{1,128}", user):
        raise PanelError("request_failed")
      body = {"context_uri": f"spotify:user:{user}:collection", "offset": {"uri": uri}}
    else:
      body = {"uris": [uri]}
      if kind == "episode":
        position = int(resume) if re.fullmatch(r"\d{1,8}", resume) else 0
        if position == 0:
          # The saved position is a convenience; without it the episode starts at 0.
          try:
            data = spotify(f"/episodes/{identifier}")
          except (HTTPError, URLError, ValueError, PanelError) as error:
            if isinstance(error, PanelError) and str(error) == "connect":
              raise
            data = {}
          point = (data if isinstance(data, dict) else {}).get("resume_point") or {}
          if not point.get("fully_played") and type(point.get("resume_position_ms")) is int:
            position = point["resume_position_ms"]
        if 0 < position <= 24 * 3600000:
          body["position_ms"] = position
  else:
    raise PanelError("request_failed")
  result = spotify("/me/player/play", body=body)
  if keep_shuffle:
    try:
      toggle_setting("shuffle", "true")
    except (HTTPError, URLError, PanelError):
      pass  # Playback started; the refreshed state shows Shuffle as it is.
  return result


def skip_to(count):
  # The Web API can't jump into the queue, so step through it; each request
  # is answered before the next is sent, so none overtakes another.
  steps = integer_argument(count, 30)
  if steps < 1:
    raise PanelError("request_failed")
  for _ in range(steps):
    spotify("/me/player/next", method="POST")
  return {}


def enqueue(kind, identifier):
  if kind not in ("track", "episode"):
    raise PanelError("request_failed")
  return spotify("/me/player/queue", {"uri": f"spotify:{kind}:{spotify_id(identifier)}"}, method="POST")


def devices():
  data = spotify("/me/player/devices")
  result = []
  for entry in (data.get("devices") or [])[:30]:
    identifier = entry.get("id")
    if not isinstance(identifier, str) or not re.fullmatch(r"[A-Za-z0-9_-]{1,128}", identifier):
      continue
    result.append({"id": identifier, "title": clean(entry.get("name")), "subtitle": clean(entry.get("type")),
                   "active": bool(entry.get("is_active")), "restricted": bool(entry.get("is_restricted"))})
  return {"rows": result}


def transfer(identifier):
  return spotify("/me/player", body={"device_ids": [device_id(identifier)]})


def player_state():
  import socket

  data = spotify("/me/player", {"additional_types": "track,episode"})
  if not data:
    return {}
  repeat = data.get("repeat_state")
  device = data.get("device") or {}
  item = data.get("item") or {}
  current = row(item)
  name = clean(device.get("name"))
  identifier = device.get("id")
  hostname = socket.gethostname().split(".")[0].casefold()
  local = device.get("type", "").casefold() == "computer" and name.split(".")[0].casefold() == hostname
  actions = data.get("actions") or {}
  restrictions = actions.get("disallows") or actions
  def number(value, cap):
    return max(0, min(cap, value)) if type(value) is int else 0
  return {
    "shuffle": bool(data.get("shuffle_state")), "repeat": repeat if repeat in ("off", "context", "track") else "off",
    "device": {"id": identifier if isinstance(identifier, str) and re.fullmatch(r"[A-Za-z0-9_-]{1,128}", identifier) else "",
               "title": name, "local": local, "kind": clean(device.get("type")),
               "restricted": bool(device.get("is_restricted")),
               "hasVolume": bool(device.get("supports_volume", type(device.get("volume_percent")) is int)), "volume": number(device.get("volume_percent"), 100)},
    "current": current, "album": clean((item.get("album") or {}).get("name")),
    "itemType": data.get("currently_playing_type") if data.get("currently_playing_type") in ("track", "episode", "ad") else "",
    "albumArtist": ", ".join(clean(artist.get("name")) for artist in ((item.get("album") or {}).get("artists") or [])[:4]
                              if isinstance(artist, dict)),
    "playing": bool(data.get("is_playing")), "duration": number(item.get("duration_ms"), 24 * 3600000),
    "position": number(data.get("progress_ms"), 24 * 3600000),
    "disallows": {key: bool(restrictions.get(key)) for key in ("seeking", "skipping_next", "skipping_prev", "pausing", "resuming")},
  }


def toggle_setting(kind, state):
  valid = {"shuffle": ("true", "false"), "repeat": ("off", "context", "track")}
  if kind not in valid or state not in valid[kind]:
    raise PanelError("request_failed")
  return spotify(f"/me/player/{kind}", {"state": state}, method="PUT")


def item_uri(kind, identifier):
  if kind not in ("track", "episode"):
    raise PanelError("request_failed")
  return f"spotify:{kind}:{spotify_id(identifier)}"


def saved(identifier):
  result = spotify("/me/library/contains", {"uris": item_uri("track", identifier)})
  return {"saved": bool(isinstance(result, list) and result and result[0] is True), "id": identifier}


def save_track(identifier, state):
  if state not in ("true", "false"):
    raise PanelError("request_failed")
  spotify("/me/library", {"uris": item_uri("track", identifier)}, method="PUT" if state == "true" else "DELETE")
  return {"saved": state == "true", "id": identifier}


def history():
  data = spotify("/me/player/recently-played", {"limit": 25})
  result = []
  seen = set()
  for item in (data.get("items") or [])[:25]:
    track = row((item or {}).get("track"), "track")
    if track and track["id"] not in seen:
      result.append(track)
      seen.add(track["id"])
  return {"rows": result}


def playlist_picker(offset="0"):
  start = page_offset(offset)
  user = spotify("/me").get("id")
  data = spotify("/me/playlists", {"limit": PAGE, "offset": start})
  editable = []
  for item in (data.get("items") or [])[:PAGE]:
    if not isinstance(item, dict):
      continue
    if item.get("collaborative") or (user and (item.get("owner") or {}).get("id") == user):
      entry = row(item, "playlist")
      if entry:
        editable.append(entry)
  return {"rows": editable, "next": start + PAGE if data.get("next") else 0}


def playlist_name(title):
  title = title.strip()[:100]
  if not title:
    raise PanelError("playlist_name_required")
  return title


def create_playlist(title):
  item = spotify("/me/playlists", method="POST", body={"name": playlist_name(title), "public": False})
  return {"playlist": row(item, "playlist")}


def rename_playlist(identifier, title):
  name = playlist_name(title)
  spotify(f"/playlists/{spotify_id(identifier)}", body={"name": name})
  return {"title": name}


def add_to_playlist(playlist, kind, identifier):
  return spotify(f"/playlists/{spotify_id(playlist)}/items", method="POST",
                 body={"uris": [item_uri(kind, identifier)]})


def remove_from_playlist(playlist, kind, identifier, snapshot):
  return spotify(f"/playlists/{spotify_id(playlist)}/items", method="DELETE",
                 body={"items": [{"uri": item_uri(kind, identifier)}], "snapshot_id": snapshot_id(snapshot)})


def snapshot_id(snapshot):
  if not re.fullmatch(r"[A-Za-z0-9+/=_-]{1,256}", snapshot):
    raise PanelError("playlist_refresh")
  return snapshot


def move_playlist_item(playlist, index, direction, snapshot):
  index = page_offset(index)
  if direction == "up" and index > 0:
    before = index - 1
  elif direction == "down":
    before = index + 2
  else:
    raise PanelError("request_failed")
  return spotify(f"/playlists/{spotify_id(playlist)}/items", body={
    "range_start": index, "insert_before": before, "range_length": 1, "snapshot_id": snapshot_id(snapshot),
  })


def integer_argument(value, maximum):
  if not re.fullmatch(r"\d{1,9}", value) or int(value) > maximum:
    raise PanelError("request_failed")
  return int(value)


def remote_action(action, identifier, value=""):
  parameters = {"device_id": device_id(identifier)}
  if action == "seek":
    parameters["position_ms"] = integer_argument(value, 24 * 3600000)
  elif action == "volume":
    parameters["volume_percent"] = integer_argument(value, 100)
  elif action not in ("play", "pause", "next", "previous"):
    raise PanelError("request_failed")
  method = "POST" if action in ("next", "previous") else "PUT"
  return spotify(f"/me/player/{action}", parameters, method=method)


def load_pins():
  try:
    saved = json.loads(PINS.read_text())
  except (FileNotFoundError, ValueError):
    return []
  return [item for item in saved[:20] if isinstance(item, dict)] if isinstance(saved, list) else []


def pin(kind, identifier, title, image):
  if kind not in ("playlist", "album", "episode"):
    raise PanelError("request_failed")
  identifier = spotify_id(identifier)
  rows = load_pins()
  kept = [item for item in rows if (item.get("kind"), item.get("id")) != (kind, identifier)]
  if len(kept) == len(rows):
    if len(kept) >= 20:
      raise PanelError("pin_limit")
    item = {"id": identifier, "name": clean(title),
            "images": [{"url": image}] if valid_image(image) else []}
    kept.append(row(item, kind))
  write_state(PINS, kept)
  return {"pins": kept}


def load_preferences():
  try:
    saved = json.loads(PREFERENCES.read_text())
  except (FileNotFoundError, ValueError):
    saved = {}
  if not isinstance(saved, dict):
    saved = {}
  style = RENAMED_STYLES.get(saved.get("progressStyle"), saved.get("progressStyle"))
  return {"lyricsVisible": saved.get("lyricsVisible") is not False,
          "autoLyrics": saved.get("autoLyrics") is True,
          "progressStyle": style if style in PROGRESS_STYLES else "standard",
          "easterEggs": saved.get("easterEggs") is not False}


def set_preferences(visible, auto, style="standard", easter_eggs="true"):
  flags = (visible, auto, easter_eggs)
  if any(flag not in ("true", "false") for flag in flags) or style not in PROGRESS_STYLES:
    raise PanelError("request_failed")
  data = {"lyricsVisible": visible == "true", "autoLyrics": auto == "true", "progressStyle": style,
          "easterEggs": easter_eggs == "true"}
  write_state(PREFERENCES, data)
  return {"preferences": data}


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
    if not isinstance(text, str) or len(text) > 512:
      continue
    segments = line.get("words")
    words = []
    if isinstance(segments, list):
      for segment in segments[:96]:
        if not isinstance(segment, dict):
          continue
        part, when = segment.get("text"), segment.get("start_ms")
        if isinstance(part, str) and 0 < len(part) <= 160 and lyric_time(when):
          word = {"text": part, "start": when}
          end = segment.get("end_ms")
          if lyric_time(end) and end >= when:
            word["end"] = end
          words.append(word)
    if "".join(word["text"] for word in words) != text:
      words = []
    entry = {"text": text.strip() if not words else text, "start": start, "words": words}
    end = line.get("end_ms")
    if lyric_time(end) and end >= start:
      entry["end"] = end
    result.append(entry)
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


def break_marker(start):
  return {"text": "", "start": start, "instrumental": True}


# LRCLIB often holds only a censored copy of a song's lyrics, masked ("f**k")
# or cut short ("sh-"). Listeners want the words as sung, so a censored record
# has them restored. A mask is restored only to a word that fits its letters
# and length; a cut-off word maps to the usual word for its first letters.
SWEARS = ("fuck", "fucking", "fuckin'", "fucked", "fucker", "fuckers", "motherfucker", "motherfuckers",
          "motherfuckin'", "shit", "shitty", "bullshit", "bitch", "bitches", "nigga", "niggas", "ass", "asshole",
          "damn", "dick", "pussy", "hoe", "hoes", "cunt", "cock")
MASKED = re.compile(r"(?<![\w*#@])([A-Za-z']*[*#@]+[A-Za-z'*#@]*)(?![\w*#@])")
CUT_OFF = re.compile(r"(?<![\w'-])([A-Za-z]{1,2})-(?=[\s,.!?;:)\"]|$)")
CUT_OFF_WORDS = {"sh": "shit", "a": "ass", "b": "bitch", "n": "nigga", "f": "fuck", "fu": "fuck",
                 "mf": "motherfucker", "p": "pussy", "d": "dick"}
ONGOING = re.compile(r"(?i)\b(?:i'm|im|you're|we're|they're|he's|she's|it's|is|are|was|were|be|been|keep|stop)\s+$")


def unmasked(token):
  pattern = re.compile("".join("." if ch in "*#@" else re.escape(ch.lower()) for ch in token))
  matches = [word for word in SWEARS if len(word) == len(token) and pattern.fullmatch(word)]
  return matches[0] if matches else None


def matching_case(word, original):
  if len(original) > 1 and original.replace("-", "").isupper():
    return word.upper()
  return word[0].upper() + word[1:] if original[:1].isupper() else word


def censored(text):
  hits = sum(1 for token in MASKED.findall(text) if unmasked(token))
  hits += sum(1 for token in CUT_OFF.findall(text) if token.lower() in CUT_OFF_WORDS)
  return hits >= 2


def uncensor(text):
  def restore_mask(match):
    word = unmasked(match.group(1))
    return matching_case(word, match.group(1)) if word else match.group(0)

  def restore_cut(match):
    word = CUT_OFF_WORDS.get(match.group(1).lower())
    if not word:
      return match.group(0)
    if word == "fuck" and ONGOING.search(text[:match.start()]):
      word = "fuckin'"
    return matching_case(word, match.group(1))

  return CUT_OFF.sub(restore_cut, MASKED.sub(restore_mask, text))


def restore_words(rows):
  for row in rows:
    words = row.get("words") or []
    if words:
      for word in words:
        word["text"] = uncensor(word["text"])
      row["text"] = "".join(word["text"] for word in words)
    elif row.get("text"):
      row["text"] = uncensor(row["text"])
  return rows


def lyric_payload(record, seconds):
  if record.get("instrumental") is True:
    return {"lines": [break_marker(0)], "timed": True}
  # Judge one copy of the words: a record carries them up to three times.
  source = next((record.get(key) for key in ("syncedLyrics", "plainLyrics", "lyricsfile")
                 if isinstance(record.get(key), str) and record.get(key)), "")
  restore = censored(source[:100000])
  rows = word_synced_lines(record) or lrc_lines(record.get("syncedLyrics"))
  if not any(row["text"] for row in rows):
    plain = record.get("plainLyrics")
    if not isinstance(plain, str) or not plain.strip():
      return {}
    lines = [{"text": line[:512]} for line in plain.strip()[:16000].splitlines()[:400]]
    return {"lines": restore_words(lines) if restore else lines, "timed": False}
  if restore:
    restore_words(rows)

  rows.sort(key=lambda row: row["start"])
  result = [break_marker(0)] if rows[0]["start"] >= 3000 else []
  for index, line in enumerate(rows):
    if not line["text"]:
      if not result or not result[-1].get("instrumental"):
        result.append(break_marker(line["start"]))
      continue
    boundary = rows[index + 1]["start"] if index + 1 < len(rows) else seconds * 1000
    words = line["words"]
    if words:
      # Prefer the end of the final sung word, even if the line timestamp
      # was stretched to the following line. Leave a beat for its release.
      last_word = max(words, key=lambda word: word["start"])
      end = last_word.get("end", last_word["start"] + 750)
      min_rest = 4000
    else:
      parts = re.findall(r"\S+\s*", line["text"])
      span = max(0, min(boundary - line["start"], len(parts) * 450))
      line["words"] = [
        {"text": word, "start": line["start"] + span * n // len(parts)}
        for n, word in enumerate(parts)
      ]
      end = line.get("end", line["start"] + max(5500, len(parts) * 600))
      min_rest = 6500

    result.append(line)
    if boundary - end >= min_rest:
      result.append(break_marker(end))
  return {"lines": result, "timed": True}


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

    try:
      matches = json_request(base + "/v2/search?" + urlencode({
        "track_name": fields["track_name"], "artist_name": fields["artist_name"],
      }))
    except HTTPError as error:
      if error.code == 404:
        raise PanelError("no_lyrics") from error
      raise
    candidates = []
    for match in matches[:20] if isinstance(matches, list) else []:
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
    try:
      payload = json_request(f"{base}/get/{record_id}", limit=256 * 1024)
    except HTTPError as error:
      if error.code == 404:
        raise PanelError("no_lyrics") from error
      raise
  result = lyric_payload(payload, seconds)
  if not result:
    raise PanelError("no_lyrics")
  return result

def cached_cover(url):
  if not valid_image(url):
    return ""
  key = hashlib.sha1(url.encode()).hexdigest()
  for extension in ("jpg", "png"):
    target = COVER_CACHE / f"{key}.{extension}"
    try:
      os.utime(target, None)
      return target.as_uri()
    except FileNotFoundError:
      continue
  try:
    content, kind = request(url, limit=512 * 1024, timeout=3)
    if kind == "image/jpeg" and content.startswith(b"\xff\xd8\xff"):
      extension = "jpg"
    elif kind == "image/png" and content.startswith(b"\x89PNG\r\n\x1a\n"):
      extension = "png"
    else:
      return ""
    target = COVER_CACHE / f"{key}.{extension}"
    with tempfile.NamedTemporaryFile(dir=COVER_CACHE, delete=False) as file:
      temporary = Path(file.name)
      try:
        file.write(content)
        file.close()
        temporary.replace(target)
      finally:
        temporary.unlink(missing_ok=True)
    return target.as_uri()
  except (PanelError, OSError, URLError):
    return ""


def trim_covers():
  entries = []
  for path in COVER_CACHE.iterdir():
    if not COVER_FILES.fullmatch(path.name):
      continue
    try:
      entries.append((path.stat().st_mtime_ns, path))
    except FileNotFoundError:
      continue
  for _, path in sorted(entries, reverse=True)[128:]:
    path.unlink(missing_ok=True)


def cover_batch(*urls, report=None):
  from concurrent.futures import ThreadPoolExecutor, as_completed

  urls = list(dict.fromkeys(url for url in urls[:12] if valid_image(url)))
  if not urls:
    return {"images": {}}
  COVER_CACHE.mkdir(mode=0o700, parents=True, exist_ok=True)
  images = {}
  with ThreadPoolExecutor(max_workers=min(6, len(urls))) as workers:
    pending = {workers.submit(cached_cover, url): url for url in urls}
    for completed in as_completed(pending):
      url = pending[completed]
      images[url] = completed.result()
      if report:
        report(url, images[url])
  trim_covers()
  return {"images": images}


def main(action, *args):
  actions = {
    "connect": connect, "reconnect": reconnect, "search": search, "play": play,
    "lyrics": lyrics, "covers": cover_batch, "preferences": set_preferences, "queue": queue, "enqueue": enqueue,
    "library": library, "browse": browse, "devices": devices, "transfer": transfer,
    "player_state": player_state, "player_setting": toggle_setting, "pin": pin, "remote_action": remote_action,
    "saved": saved, "save_track": save_track, "history": history, "playlist_picker": playlist_picker,
    "skip_to": skip_to,
    "create_playlist": create_playlist, "rename_playlist": rename_playlist, "playlist_add": add_to_playlist,
    "playlist_remove": remove_from_playlist, "playlist_move": move_playlist_item,
  }
  if action == "status":
    return session_status()
  if action == "cover_stream":
    cover_batch(*args, report=lambda url, path: print(json.dumps({"url": url, "path": path}), flush=True))
    return None
  if action == "disconnect":
    with session_lock() as lock:
      flock(lock, LOCK_EX)
      SESSION.unlink(missing_ok=True)
    QUOTA.unlink(missing_ok=True)
    return {}
  return actions[action](*args)


def http_error_key(error):
  return {401: "connect", 403: "spotify_denied", 404: "no_device", 429: "rate_limited"}.get(error.code, "request_failed")


def error_key(error):
  if isinstance(error, PanelError):
    return str(error)
  if isinstance(error, HTTPError):
    return http_error_key(error)
  if isinstance(error, (URLError, TimeoutError, ConnectionError)):
    return "offline"
  return "request_failed"


if __name__ == "__main__":
  try:
    output = main(*sys.argv[1:])
  except (PanelError, OSError, URLError, ValueError, TypeError, KeyError, AttributeError) as error:
    output = {"error": error_key(error)}
    if isinstance(error, RateLimited) and error.seconds:
      output["retryAfter"] = error.seconds
  if output is not None:
    print(json.dumps(output, ensure_ascii=True))
