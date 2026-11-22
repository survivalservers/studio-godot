extends Node
## The server list for your game's own menu, as the autoload GameServerList.
##
## Turning the Survival Servers Studio add-on on (Project > Project Settings > Plugins) adds this autoload beside
## GameServer. It asks Survival Servers for your game's servers and hands you rows to draw in your own menu: Official
## (your studio's servers) and Community (servers your players rented from Survival Servers), with the Rent your own
## server link when there is one. It runs in game clients; a dedicated server never needs it.
##
##     GameServerList.app_id = "app_..."              # or the project setting survival_servers/app_id
##     var list := await GameServerList.find_servers({"region": "europe-west"})
##     for server in list["servers"]:
##         add_row(server)                            # names in a Label, never a RichTextLabel
##     rent_button.visible = GameServerList.can_rent()
##     rent_button.pressed.connect(GameServerList.open_rent_page)   # only ever from the player's press
##
## Nothing here blocks a frame, writes a file, shows a window or stops your game: a call that fails hands back the last
## good list (or an empty one) and a status. The one list call is the only thing it ever fetches.

## A new list: after every find_servers() and refresh(), automatic refreshes included.
signal list_updated(list: Dictionary)
signal _call_done

## The words of the Rent button, for a game that draws its own (it may translate them).
const RENT_BUTTON_TEXT := "Rent your own server"
## Our name, never translated.
const BRAND_NAME := "Survival Servers"
## The one start a Rent link may have. A link that does not start so is never shown or opened.
const RENT_LINK_START := "https://www.survivalservers.com/services/game_servers/"
## The list's address. A test may send the call elsewhere with set_list_address(); it is never a setting.
const LIST_ADDRESS := "https://studio.survivalservers.com/players/v0"
## Sent with the list call, and nothing about the player.
const USER_AGENT := "survival-servers-godot-addon/0.2.0"

## The limits every Survival Servers kit keeps. They are code, not settings: a game may ask less often, never more.
const TIMEOUT_SECONDS := 10
const MAX_BODY_BYTES := 1048576
const MAX_ROWS := 200
const MAX_PORTS := 16
const MAX_DEPTH := 8
const MAX_TEXT := 64
const MAX_LINK := 300
const SAME_FILTER_SECONDS := 10
const CALLS_PER_MINUTE := 10
const AUTO_REFRESH_SECONDS := 30
const AUTO_REFRESH_MOST_SECONDS := 600
const RETRY_AFTER_LEAST := 5
const RETRY_AFTER_MOST := 300
const RETRY_AFTER_DEFAULT := 30
const MAX_KEPT := 8
## The Rent page opens at most once in this many seconds, so a game that calls it by mistake cannot open a tab a frame.
const RENT_OPEN_GAP_SECONDS := 5

## The six pictures, in the art folder beside this script.
const ART := ["rent-button.png", "rent-button-2x.png", "mark-light.png", "mark-light-2x.png", "mark-dark.png",
	"mark-dark-2x.png"]

## Your app's ID (app_ and letters and digits). Set it once, or set the project setting survival_servers/app_id.
var app_id := ""
## The last result find_servers() or refresh() handed back.
var list: Dictionary = {"status": "unavailable", "servers": [], "rent": null, "from_cache": false, "retry_after": 0}

var _list_address := ""
var _address_problem := ""
var _called := false
var _rent_url := ""
var _rent_host := ""
var _last_filter: Dictionary = {}
var _auto_filter: Dictionary = {}
var _refresh := Refresh.new(SAME_FILTER_SECONDS, CALLS_PER_MINUTE, MAX_KEPT, AUTO_REFRESH_MOST_SECONDS / AUTO_REFRESH_SECONDS,
	RENT_OPEN_GAP_SECONDS)
var _in_flight: Dictionary = {}
var _auto: Timer = null
var _art: Dictionary = {}


func _init() -> void:
	# A paused game (a pause menu) still lists: the call and the refresh timer run while the tree is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS


## Asks for your game's servers once and returns the result; await it. Every filter key is optional: region and
## continent (such as "europe-west", "europe"), players_below (0 to 1000000), kind ("official" or "community", picked
## from the rows here and never sent) and limit (1 to 200, default 100). Asked again inside 10 seconds, it hands back
## the list it has at once, with from_cache true, and makes no call.
##
## The result: {"status": "ok", "unavailable", "limited" or "invalid", "servers": [...], "rent": {"url", "host"} or
## null, "from_cache": bool, "retry_after": seconds}. A server holds the list's own keys: name (or null), kind, host
## (or null), region, app, address {ipv4 (or null), hostname (or null), ports {name: {port, protocol, tls}}}, players
## {count, limit (or null)}, state and started_at (or null).
func find_servers(filter := {}) -> Dictionary:
	return await _find(filter, true)


## The same question as the last find_servers() again (or the whole list, the first time).
func refresh() -> Dictionary:
	return await _find(_last_filter, true)


## True when the list the game holds now came from the real list with a Rent link that passes the kit's rule. Draw the
## Rent button only then. Never with an address set by set_list_address().
func can_rent() -> bool:
	return _list_address == "" and rent_link_allowed(_rent_url)


## Opens Survival Servers' order page for your game in the player's own browser. Call it only from the player's press
## of the Rent button: never at start-up, on a refresh or from a timer. Returns false, and opens nothing, when there is
## no Rent link, the link does not pass the kit's rule, or the page was opened less than 5 seconds ago.
func open_rent_page() -> bool:
	if not can_rent():
		push_warning("GameServerList: no Rent link to open")
		return false
	if not _refresh.may_open(_now()):
		return false
	return OS.shell_open(_rent_url) == OK


## The address to join for the port named `port_name`, such as 203.0.113.10:31000; the row's only port when it has
## just one and none of that name; empty otherwise.
static func join_address(server: Dictionary, port_name := "game") -> String:
	var address = server.get("address")
	if not (address is Dictionary):
		return ""
	var ip = address.get("ipv4")
	var ports = address.get("ports")
	if not (ip is String) or ip == "" or not (ports is Dictionary):
		return ""
	var port = ports.get(port_name)
	if port == null and ports.size() == 1:
		port = ports.values()[0]
	if not (port is Dictionary) or not (port.get("port") is int):
		return ""
	return "%s:%d" % [ip, port["port"]]


## The whole Rent button as a picture: "Rent your own server" with our mark and name. two_x: the double-size one.
## Null when the art folder is not in the game.
func rent_button_texture(two_x := false) -> Texture2D:
	return _picture(ART[1] if two_x else ART[0])


## Our mark and name alone, for a game that draws or translates its own button: light ink for a dark menu
## (dark_background true), dark ink for a light one. Null when the art folder is not in the game.
func brand_mark_texture(dark_background := true, two_x := false) -> Texture2D:
	if dark_background:
		return _picture(ART[3] if two_x else ART[2])
	return _picture(ART[5] if two_x else ART[4])


## Refreshes the last find_servers() question by itself every 30 seconds, until stop_auto_refresh() or for 10 minutes
## at most. Off until you start it. list_updated fires with each new list.
func start_auto_refresh() -> void:
	_auto_filter = _last_filter.duplicate()
	_refresh.auto_start()
	if _auto == null:
		_auto = Timer.new()
		_auto.wait_time = AUTO_REFRESH_SECONDS
		_auto.timeout.connect(_auto_tick)
		add_child(_auto)
	_auto.start()


## Stops the automatic refresh.
func stop_auto_refresh() -> void:
	_refresh.auto_stop()
	if _auto != null:
		_auto.stop()


## For tests only: send the list call to another address (https, or plain http to 127.0.0.1, localhost or [::1]).
## Pass it from your own code before the first find_servers(): the kit never reads it from a setting, a file, the
## command line or the environment, and refuses a change once a call was made. While another address is set the kit
## offers no Rent and opens nothing. An address it refuses makes every find_servers() invalid, with no call, until a
## good one is set.
func set_list_address(address: String) -> bool:
	if _called:
		push_warning("GameServerList: the list address can only be set before the first call")
		return false
	_address_problem = address_problem(address)
	if _address_problem != "":
		push_warning("GameServerList: " + _address_problem)
		return false
	_list_address = "" if address_is_fixed(address) else address
	return true


func _find(filter: Dictionary, remember: bool) -> Dictionary:
	var app := _app()
	var problem := _address_problem
	if problem == "":
		problem = filter_problem(filter)
	if problem == "":
		problem = app_id_problem(app)
	if problem != "":
		push_warning("GameServerList: " + problem + "; no call made")
		return _publish(_result("invalid"), {})
	if remember:
		_last_filter = filter.duplicate()
	var key := list_key(app, filter)
	while _in_flight.has(key):
		await _call_done
	var now := _now()
	var plan: Array = _refresh.ask(key, now)
	if plan[0] != Refresh.CALL:
		return _publish(plan[1], filter)
	_refresh.called(key, now)
	_in_flight[key] = true
	_called = true
	var fixed := _list_address == ""
	var answer: Array = await _fetch(list_url(LIST_ADDRESS if fixed else _list_address, app, filter))
	var result: Dictionary = await _read(answer, fixed)
	var held := _take_reply(key, result)
	# A caller waiting on this same call wakes now and finds the reply already counted: it gets the kept list.
	_in_flight.erase(key)
	_call_done.emit()
	return _publish(held, filter)


## What the game holds after one reply: the budget's view of it. An answer from another address never carries Rent
## (read_answer leaves it out, and can_rent() refuses while one is set).
func _take_reply(key: String, result: Dictionary) -> Dictionary:
	if result["status"] == "invalid":
		push_warning("GameServerList: the list's answer was refused: " + str(result["detail"]))
	return _refresh.reply(key, result, _now())


func _auto_tick() -> void:
	if not _refresh.auto_tick():
		if _auto != null:
			_auto.stop()
		return
	_find(_auto_filter, false)


func _app() -> String:
	if app_id != "":
		return app_id
	return str(ProjectSettings.get_setting("survival_servers/app_id", ""))


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _picture(file: String) -> Texture2D:
	if not _art.has(file):
		var path := (get_script() as Script).resource_path.get_base_dir().path_join("art").path_join(file)
		var texture: Texture2D = null
		if ResourceLoader.exists(path):
			texture = load(path) as Texture2D
		_art[file] = texture
	return _art[file]


## The one GET. Returns [code, content type, body, retry after]: code 0 when the call did not complete, -1 when it was
## stopped for a limit (a redirect, the size).
func _fetch(url: String) -> Array:
	var request := HTTPRequest.new()
	request.timeout = TIMEOUT_SECONDS
	request.body_size_limit = MAX_BODY_BYTES
	request.max_redirects = 0
	request.accept_gzip = false
	add_child(request)
	var headers := PackedStringArray(["Accept: application/json", "User-Agent: " + USER_AGENT])
	if request.request(url, headers, HTTPClient.METHOD_GET) != OK:
		request.queue_free()
		return [0, "", PackedByteArray(), ""]
	var done: Array = await request.request_completed
	request.queue_free()
	var outcome: int = done[0]
	if (outcome == HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED or outcome == HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED
			or outcome == HTTPRequest.RESULT_BODY_DECOMPRESS_FAILED or outcome == HTTPRequest.RESULT_CHUNKED_BODY_SIZE_MISMATCH):
		return [-1, "", PackedByteArray(), ""]
	if outcome != HTTPRequest.RESULT_SUCCESS:
		return [0, "", PackedByteArray(), ""]
	return [done[1], _header(done[2], "content-type"), done[3], _header(done[2], "retry-after")]


## Reads the answer on a worker thread, so a large one never holds a frame.
func _read(answer: Array, fixed: bool) -> Dictionary:
	var out := [null]
	var task := WorkerThreadPool.add_task(func() -> void: out[0] = read_answer(answer[0], answer[1], answer[2], answer[3], fixed))
	while not WorkerThreadPool.is_task_completed(task):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	return out[0]


## The result the game gets: the kept answer whole, with Official only or Community only applied on the way out. The
## Rent button goes with this list: its own Rent link, or none.
func _publish(result: Dictionary, filter: Dictionary) -> Dictionary:
	var kind = filter.get("kind", "")
	var servers: Array = []
	for server in result["servers"]:
		if kind == null or kind == "" or server["kind"] == kind:
			servers.append(server)
	var held = result["rent"]
	_rent_url = held["url"] if held is Dictionary else ""
	_rent_host = held["host"] if held is Dictionary else ""
	var rent = null
	if can_rent():
		rent = {"url": _rent_url, "host": _rent_host}
	list = {"status": result["status"], "servers": servers, "rent": rent, "from_cache": result["from_cache"],
		"retry_after": result["retry_after"]}
	list_updated.emit(list)
	return list


static func _header(headers: PackedStringArray, wanted: String) -> String:
	for each in headers:
		var line: String = each
		var colon := line.find(":")
		if colon > 0 and line.substr(0, colon).strip_edges().to_lower() == wanted:
			return line.substr(colon + 1).strip_edges()
	return ""


static func _result(status: String) -> Dictionary:
	return {"status": status, "servers": [], "rent": null, "from_cache": false, "retry_after": 0, "detail": ""}

# The rules. Plain functions with no state: the tests run each one over the shared tables. -----------------------------


## What is wrong with an app ID, or "" when nothing is: app_ and 1 to 60 letters and digits. Checked before any call,
## so a pasted key never leaves the game.
static func app_id_problem(id: String) -> String:
	if not id.begins_with("app_") or id.length() < 5 or id.length() > 64:
		return "the app ID must be app_ and 1 to 60 letters and digits"
	for i in range(4, id.length()):
		var c := id.unicode_at(i)
		if not ((c >= 0x30 and c <= 0x39) or (c >= 0x41 and c <= 0x5A) or (c >= 0x61 and c <= 0x7A)):
			return "the app ID must be app_ and 1 to 60 letters and digits"
	return ""


## What is wrong with a filter, or "" when nothing is.
static func filter_problem(filter: Dictionary) -> String:
	for key in filter:
		var value = filter[key]
		if value == null:
			continue
		match key:
			"region", "continent":
				if not (value is String) or (value != "" and not _id_ok(value)):
					return "%s must be lowercase letters, digits and dashes, 63 at most" % key
			"players_below":
				if _whole(value, 0, 1000000) == null:
					return "players_below must be a whole number from 0 to 1000000"
			"limit":
				if _whole(value, 1, MAX_ROWS) == null:
					return "limit must be a whole number from 1 to 200"
			"kind":
				if not (value is String) or not (value in ["", "official", "community"]):
					return "kind must be \"official\" or \"community\""
			_:
				return "the filter has no key \"%s\"" % str(key)
	return ""


## The query the call sends for a filter: the names in alphabetical order, limit always, kind never.
static func filter_key(filter: Dictionary) -> String:
	var parts := PackedStringArray()
	var continent = filter.get("continent")
	if continent is String and continent != "":
		parts.append("continent=" + continent)
	var limit = _whole(filter.get("limit"), 1, MAX_ROWS)
	parts.append("limit=%d" % (100 if limit == null else limit))
	var below = _whole(filter.get("players_below"), 0, 1000000)
	if below != null:
		parts.append("players_below=%d" % below)
	var region = filter.get("region")
	if region is String and region != "":
		parts.append("region=" + region)
	return "&".join(parts)


## What the kit keeps one answer under: the app and the query (Official only or Community only is not part of it).
static func list_key(app: String, filter: Dictionary) -> String:
	return app + "?" + filter_key(filter)


## True for the fixed list address, written exactly or left empty. Any other address is a test address: no Rent.
static func address_is_fixed(address: String) -> bool:
	return address == "" or address == LIST_ADDRESS


## The list call's whole address for a list address, an app ID and a filter, all already checked.
static func list_url(address: String, app: String, filter: Dictionary) -> String:
	var base := LIST_ADDRESS if address == "" else address
	return base.trim_suffix("/") + "/apps/" + app + "/game-servers?" + filter_key(filter)


## What is wrong with a list address for set_list_address(), or "" when nothing is: https to a host in lowercase, or
## plain http to 127.0.0.1, localhost or [::1] only; a port from 1 to 65535; a path; no user, query or # part.
static func address_problem(address: String) -> String:
	if address_is_fixed(address):
		return ""
	var refused := "the list address must be https, or plain http to 127.0.0.1, localhost or [::1]"
	var rest := ""
	var secure := false
	if address.begins_with("https://"):
		rest = address.substr(8)
		secure = true
	elif address.begins_with("http://"):
		rest = address.substr(7)
	else:
		return refused
	var slash := rest.find("/")
	var authority := rest if slash < 0 else rest.substr(0, slash)
	var path := "" if slash < 0 else rest.substr(slash)
	var host := authority
	var port := ""
	if authority.begins_with("["):
		var close := authority.find("]")
		if close < 0:
			return refused
		host = authority.substr(0, close + 1)
		var after := authority.substr(close + 1)
		if after != "":
			if not after.begins_with(":"):
				return refused
			port = after.substr(1)
			if port == "":
				return refused
		if host != "[::1]":
			return refused
	else:
		var colon := authority.find(":")
		if colon >= 0:
			host = authority.substr(0, colon)
			port = authority.substr(colon + 1)
			if port == "":
				return refused
		if host == "" or host.begins_with(".") or host.ends_with(".") or host.begins_with("-"):
			return refused
		for i in host.length():
			var c := host.unicode_at(i)
			if not ((c >= 0x61 and c <= 0x7A) or (c >= 0x30 and c <= 0x39) or c == 0x2D or c == 0x2E):
				return refused
	if port != "":
		if port.length() > 5 or not _digits(port) or port.to_int() < 1 or port.to_int() > 65535:
			return refused
	if not secure and not (host in ["127.0.0.1", "localhost", "[::1]"]):
		return refused
	for i in path.length():
		var c := path.unicode_at(i)
		if not ((c >= 0x61 and c <= 0x7A) or (c >= 0x41 and c <= 0x5A) or (c >= 0x30 and c <= 0x39) or c == 0x2D
				or c == 0x2E or c == 0x5F or c == 0x7E or c == 0x2F):
			return refused
	return ""


## Rule 1: a Rent link is shown and opened only when it is ours. It starts with RENT_LINK_START exactly (compared
## character by character: no parsing, no lower-casing); it is 300 characters at most; after the start every character
## is one of A-Z a-z 0-9 - . _ ~ / ? = & % +; every % is followed by two hex digits and never encodes a dot, a slash, a
## backslash or a control character; and no part of the path is . or ..
static func rent_link_allowed(url: String) -> bool:
	if not url.begins_with(RENT_LINK_START) or url.length() > MAX_LINK:
		return false
	var start := RENT_LINK_START.length()
	var n := url.length()
	var i := start
	while i < n:
		var c := url.unicode_at(i)
		if c == 0x25:
			if i + 2 >= n or _hex(url.unicode_at(i + 1)) < 0 or _hex(url.unicode_at(i + 2)) < 0:
				return false
			var value := _hex(url.unicode_at(i + 1)) * 16 + _hex(url.unicode_at(i + 2))
			if value <= 0x1F or value == 0x7F or value == 0x2E or value == 0x2F or value == 0x5C:
				return false
			i += 3
			continue
		if not ((c >= 0x41 and c <= 0x5A) or (c >= 0x61 and c <= 0x7A) or (c >= 0x30 and c <= 0x39) or c == 0x2D
				or c == 0x2E or c == 0x5F or c == 0x7E or c == 0x2F or c == 0x3F or c == 0x3D or c == 0x26 or c == 0x2B):
			return false
		i += 1
	var path := url.substr(start)
	var query := path.find("?")
	if query >= 0:
		path = path.substr(0, query)
	for part in path.split("/"):
		if part == "." or part == "..":
			return false
	return true


## Rule 6: a name or host is shown only when it is 1 to 64 characters, not blank, and holds no control, invisible,
## line-breaking or direction-changing character. Otherwise it is none (null). Shown, it is plain text: put it in a
## Label, never a RichTextLabel.
static func text_allowed(text: String) -> bool:
	var count := text.length()
	if count < 1 or count > MAX_TEXT:
		return false
	var blank := true
	for i in count:
		var c := text.unicode_at(i)
		if (c <= 0x1F or (c >= 0x7F and c <= 0x9F) or (c >= 0x200B and c <= 0x200F) or (c >= 0x202A and c <= 0x202E)
				or (c >= 0x2060 and c <= 0x206F) or c == 0xFEFF or c == 0x061C or c == 0x180E or c == 0x2028 or c == 0x2029
				or (c >= 0xD800 and c <= 0xDFFF) or c > 0x10FFFF):
			return false
		if not (c == 0x20 or c == 0xA0 or c == 0x1680 or (c >= 0x2000 and c <= 0x200A) or c == 0x2028 or c == 0x2029
				or c == 0x202F or c == 0x205F or c == 0x3000):
			blank = false
	return not blank


## Bytes as text when they are UTF-8 with no U+0000 in them; null otherwise.
static func utf8_text(bytes: PackedByteArray) -> Variant:
	var i := 0
	var n := bytes.size()
	while i < n:
		var c: int = bytes[i]
		if c == 0:
			return null
		if c < 0x80:
			i += 1
			continue
		var size := AnswerReader.utf8_size(bytes, i, n)
		if size == 0:
			return null
		i += size
	return AnswerReader.decode(bytes, 0, n)


## How long to wait after a 429: Retry-After in whole seconds, held to 5 to 300; missing or unreadable, 30.
static func retry_after_seconds(text: String) -> int:
	var t := text.strip_edges()
	if t == "" or not _digits(t):
		return RETRY_AFTER_DEFAULT
	t = t.lstrip("0")
	if t.length() > 6:
		return RETRY_AFTER_MOST
	return clampi(t.to_int(), RETRY_AFTER_LEAST, RETRY_AFTER_MOST)


## What one answer from the list means. code: the HTTP status, 0 when the call did not complete, -1 when Godot stopped
## it for a limit (a redirect, the size). fixed: false for an answer from another address set with set_list_address(),
## which never carries Rent. The result is find_servers()'s, plus "detail" (why, for the game's log; never shown).
static func read_answer(code: int, content_type: String, body: PackedByteArray, retry_after: String, fixed := true) -> Dictionary:
	var out := _result("invalid")
	if code == 0 or code == 404 or (code >= 500 and code <= 599):
		out["status"] = "unavailable"
		out["detail"] = "no answer" if code == 0 else "status %d" % code
		return out
	if code == 429:
		out["status"] = "limited"
		out["retry_after"] = retry_after_seconds(retry_after)
		return out
	if code != 200:
		out["detail"] = "a redirect or a limit" if code == -1 else "status %d" % code
		return out
	if content_type.get_slice(";", 0).strip_edges().to_lower() != "application/json":
		out["detail"] = "not application/json"
		return out
	if body.size() > MAX_BODY_BYTES:
		out["detail"] = "over 1048576 bytes"
		return out
	var reader := AnswerReader.new(body, MAX_DEPTH)
	var top = reader.read()
	if reader.why != "":
		out["detail"] = reader.why
		return out
	if not (top is Dictionary):
		out["detail"] = "a key given twice at the top" if top is StringName else "not an object"
		return out
	for key in top:
		if key != "data" and key != "rent" and _marked(top[key], 0):
			out["detail"] = "a key given twice outside the rows"
			return out
	var data = top.get("data")
	if not (data is Array):
		out["detail"] = "no list of rows"
		return out
	var servers: Array = []
	for i in mini(data.size(), MAX_ROWS):
		var server = _read_row(data[i])
		if server != null:
			servers.append(server)
	out["status"] = "ok"
	out["servers"] = servers
	if fixed:
		out["rent"] = _read_rent(top.get("rent"))
	return out


## One row, or null to drop it. Rule 7: a wrong type, a missing part, a bad value or a key given twice anywhere in it
## drops the row; a bad port drops that port; a bad name or host becomes null; unknown fields are ignored.
static func _read_row(value: Variant) -> Variant:
	if not (value is Dictionary) or _marked(value, 0):
		return null
	var row: Dictionary = value
	for key in ["name", "app", "region", "address", "players", "state", "started_at"]:
		if not row.has(key):
			return null
	var name = _shown(row["name"])
	var host = _shown(row.get("host"))
	if name is bool or host is bool:
		return null
	var kind = row.get("kind", "official")
	if not (kind is String) or not (kind in ["official", "community"]):
		return null
	var app = row["app"]
	var region = row["region"]
	var state = row["state"]
	if not (app is String) or app_id_problem(app) != "" or not (region is String) or not text_allowed(region):
		return null
	if not (state is String) or not _word_ok(state):
		return null
	var started = row["started_at"]
	if started != null and (not (started is String) or not _time_ok(started)):
		return null
	var address = row["address"]
	if not (address is Dictionary) or not address.has("ipv4") or not address.has("ports"):
		return null
	var ipv4 = address["ipv4"]
	if ipv4 != null and (not (ipv4 is String) or not _ipv4_ok(ipv4)):
		return null
	var hostname = address.get("hostname")
	if hostname != null and (not (hostname is String) or not _hostname_ok(hostname)):
		return null
	var ports = address["ports"]
	if not (ports is Dictionary) or ports.size() > MAX_PORTS:
		return null
	var kept_ports := {}
	for port_name in ports:
		var port = _read_port(port_name, ports[port_name])
		if port != null:
			kept_ports[port_name] = port
	var players = row["players"]
	if not (players is Dictionary) or not players.has("count") or not players.has("limit"):
		return null
	var count = _whole(players["count"], 0, 1000000)
	var most = null
	if players["limit"] != null:
		most = _whole(players["limit"], 1, 1000000)
		if most == null:
			return null
	if count == null:
		return null
	return {"name": name, "kind": kind, "host": host, "region": region, "app": app,
		"address": {"ipv4": ipv4, "hostname": hostname, "ports": kept_ports},
		"players": {"count": count, "limit": most}, "state": state, "started_at": started}


## A name or host: the text, null for none, or false when it is not text at all (the row is dropped).
static func _shown(value: Variant) -> Variant:
	if value == null:
		return null
	if value is String:
		return value if text_allowed(value) else null
	if value is StringName and value == AnswerReader.BROKEN:
		return null
	return false


static func _read_port(port_name: Variant, value: Variant) -> Variant:
	if not (port_name is String) or not _word_ok(port_name) or not (value is Dictionary):
		return null
	var number = _whole(value.get("port"), 1, 65535)
	var protocol = value.get("protocol")
	var tls = value.get("tls", false)
	if tls == null:
		tls = false
	if number == null or not (protocol is String) or not (protocol in ["udp", "tcp"]) or not (tls is bool):
		return null
	return {"port": number, "protocol": protocol, "tls": tls}


## The Rent link and its host's name, or null: dropped quietly when either breaks its rule (the list stays ok).
static func _read_rent(value: Variant) -> Variant:
	if not (value is Dictionary) or _marked(value, 0):
		return null
	var url = value.get("url")
	var host = value.get("host")
	if not (url is String) or not rent_link_allowed(url) or not (host is String) or not text_allowed(host):
		return null
	return {"url": url, "host": host}


## True when a key was given twice anywhere inside value.
static func _marked(value: Variant, level: int) -> bool:
	if value is StringName:
		return value == AnswerReader.REPEATED
	if level > MAX_DEPTH:
		return false
	if value is Dictionary:
		for each in value.values():
			if _marked(each, level + 1):
				return true
	elif value is Array:
		for each in value:
			if _marked(each, level + 1):
				return true
	return false


## A whole number from least to most, however it was written (12, 12.0, 1.2e1), or null.
static func _whole(value: Variant, least: int, most: int) -> Variant:
	if value is int:
		return value if value >= least and value <= most else null
	if value is float:
		if is_nan(value) or is_inf(value) or value != floorf(value) or value < least or value > most:
			return null
		return int(value)
	return null


## A region, continent or similar ID: a lowercase letter or digit, then up to 62 of those and dashes.
static func _id_ok(text: String) -> bool:
	if text.length() < 1 or text.length() > 63:
		return false
	for i in text.length():
		var c := text.unicode_at(i)
		var ok := (c >= 0x61 and c <= 0x7A) or (c >= 0x30 and c <= 0x39) or (c == 0x2D and i > 0)
		if not ok:
			return false
	return true


## A port name or a state: a lowercase letter, then up to 31 lowercase letters, digits and underscores.
static func _word_ok(text: String) -> bool:
	if text.length() < 1 or text.length() > 32:
		return false
	for i in text.length():
		var c := text.unicode_at(i)
		var ok := (c >= 0x61 and c <= 0x7A) or (i > 0 and ((c >= 0x30 and c <= 0x39) or c == 0x5F))
		if not ok:
			return false
	return true


## Four numbers from 0 to 255 with dots, written without leading zeros.
static func _ipv4_ok(text: String) -> bool:
	var parts := text.split(".")
	if parts.size() != 4:
		return false
	for each in parts:
		var part: String = each
		if part.length() < 1 or part.length() > 3 or not _digits(part) or (part.length() > 1 and part.begins_with("0")):
			return false
		if part.to_int() > 255:
			return false
	return true


## A host name: lowercase labels of letters, digits and dashes, 1 to 63 long, joined by dots.
static func _hostname_ok(text: String) -> bool:
	if text == "":
		return false
	for each in text.split("."):
		var label: String = each
		if label.length() < 1 or label.length() > 63 or label.begins_with("-") or label.ends_with("-"):
			return false
		for i in label.length():
			var c := label.unicode_at(i)
			if not ((c >= 0x61 and c <= 0x7A) or (c >= 0x30 and c <= 0x39) or c == 0x2D):
				return false
	return true


## A time as the list writes it (RFC 3339): 2026-11-14T18:00:00Z, with a fraction of a second after a point and Z or an
## offset such as +02:00; a real date, from 1970 on.
static func _time_ok(text: String) -> bool:
	if text.length() < 20:
		return false
	var shape := "dddd-dd-ddTdd:dd:dd"
	for i in shape.length():
		var want := shape.unicode_at(i)
		var c := text.unicode_at(i)
		if want == 0x64:
			if c < 0x30 or c > 0x39:
				return false
		elif c != want:
			return false
	var rest := text.substr(19)
	if rest.begins_with("."):
		var k := 1
		while k < rest.length() and rest.unicode_at(k) >= 0x30 and rest.unicode_at(k) <= 0x39:
			k += 1
		if k == 1 or k > 10:
			return false
		rest = rest.substr(k)
	var offset := 0
	if rest != "Z":
		if rest.length() != 6 or not (rest.begins_with("+") or rest.begins_with("-")) or rest.unicode_at(3) != 0x3A:
			return false
		if not _digits(rest.substr(1, 2)) or not _digits(rest.substr(4, 2)):
			return false
		var offset_hours := rest.substr(1, 2).to_int()
		var offset_minutes := rest.substr(4, 2).to_int()
		if offset_hours > 23 or offset_minutes > 59:
			return false
		offset = (offset_hours * 3600 + offset_minutes * 60) * (1 if rest.begins_with("+") else -1)
	var year := text.substr(0, 4).to_int()
	var month := text.substr(5, 2).to_int()
	var day := text.substr(8, 2).to_int()
	var hour := text.substr(11, 2).to_int()
	var minute := text.substr(14, 2).to_int()
	var second := text.substr(17, 2).to_int()
	var days := [31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
	if month < 1 or month > 12 or day < 1 or day > days[month - 1] or hour > 23 or minute > 59 or second > 59:
		return false
	if month == 2 and day == 29 and not (year % 4 == 0 and (year % 100 != 0 or year % 400 == 0)):
		return false
	var when := Time.get_unix_time_from_datetime_dict({"year": year, "month": month, "day": day, "hour": hour,
		"minute": minute, "second": second})
	return when - offset >= 0


static func _digits(text: String) -> bool:
	if text == "":
		return false
	for i in text.length():
		var c := text.unicode_at(i)
		if c < 0x30 or c > 0x39:
			return false
	return true


static func _hex(c: int) -> int:
	if c >= 0x30 and c <= 0x39:
		return c - 0x30
	if c >= 0x41 and c <= 0x46:
		return c - 0x41 + 10
	if c >= 0x61 and c <= 0x66:
		return c - 0x61 + 10
	return -1


## Reads one answer's bytes as JSON, strictly: UTF-8 checked inside strings, nesting held to `most` levels (the top
## object is level 1), no trailing commas, nothing after the end. A key given twice in one object turns that object into
## REPEATED, whatever a parser would have kept; text that is not UTF-8, or holds a lone surrogate or U+0000, turns into
## BROKEN. Godot's own JSON class is not used here: it keeps one copy of a repeated key without a word.
class AnswerReader:
	const REPEATED := &"a key given twice"
	const BROKEN := &"text that is not UTF-8"

	var why := ""
	var _b: PackedByteArray
	var _n := 0
	var _i := 0
	var _most := 8

	func _init(bytes: PackedByteArray, most: int) -> void:
		_b = bytes
		_n = bytes.size()
		_most = most

	func read() -> Variant:
		_space()
		var value: Variant = _value(1)
		if why != "":
			return null
		_space()
		if _i != _n:
			return _fail("text after the answer")
		return value

	## Checked UTF-8 bytes as text, every U+FEFF kept: Godot's own decoding drops one at the start of the bytes it is
	## given, which would let a name that starts with it pass the text rule.
	static func decode(bytes: PackedByteArray, from: int, to: int) -> String:
		var parts := PackedStringArray()
		var start := from
		var i := from
		while i + 2 < to:
			if bytes[i] == 0xEF and bytes[i + 1] == 0xBB and bytes[i + 2] == 0xBF:
				if i > start:
					parts.append(bytes.slice(start, i).get_string_from_utf8())
				parts.append(char(0xFEFF))
				i += 3
				start = i
			else:
				i += 1
		if to > start:
			parts.append(bytes.slice(start, to).get_string_from_utf8())
		return "".join(parts)

	## The length of the UTF-8 letter that starts at bytes[i] (2 to 4), or 0 when the bytes there are not UTF-8.
	static func utf8_size(bytes: PackedByteArray, i: int, n: int) -> int:
		var c: int = bytes[i]
		var size := 0
		var low := 0x80
		var high := 0xBF
		if c >= 0xC2 and c <= 0xDF:
			size = 2
		elif c == 0xE0:
			size = 3
			low = 0xA0
		elif (c >= 0xE1 and c <= 0xEC) or c == 0xEE or c == 0xEF:
			size = 3
		elif c == 0xED:
			size = 3
			high = 0x9F
		elif c == 0xF0:
			size = 4
			low = 0x90
		elif c >= 0xF1 and c <= 0xF3:
			size = 4
		elif c == 0xF4:
			size = 4
			high = 0x8F
		else:
			return 0
		if i + size > n:
			return 0
		var second: int = bytes[i + 1]
		if second < low or second > high:
			return 0
		for k in range(2, size):
			var next: int = bytes[i + k]
			if next < 0x80 or next > 0xBF:
				return 0
		return size

	func _fail(text: String) -> Variant:
		if why == "":
			why = "%s (byte %d)" % [text, _i]
		return null

	func _space() -> void:
		while _i < _n:
			var c: int = _b[_i]
			if c != 0x20 and c != 0x09 and c != 0x0A and c != 0x0D:
				return
			_i += 1

	func _value(level: int) -> Variant:
		if _i >= _n:
			return _fail("cut off")
		var c: int = _b[_i]
		if c == 0x7B:
			return _object(level)
		if c == 0x5B:
			return _array(level)
		if c == 0x22:
			return _string()
		if c == 0x2D or (c >= 0x30 and c <= 0x39):
			return _number()
		if _word("true"):
			return true
		if _word("false"):
			return false
		if _word("null"):
			return null
		return _fail("not JSON")

	func _word(word: String) -> bool:
		var size := word.length()
		if _i + size > _n:
			return false
		for k in size:
			if _b[_i + k] != word.unicode_at(k):
				return false
		_i += size
		return true

	func _object(level: int) -> Variant:
		if level > _most:
			return _fail("nested more than %d levels" % _most)
		_i += 1
		var out := {}
		var broken_keys := {}
		var twice := false
		_space()
		if _i < _n and _b[_i] == 0x7D:
			_i += 1
			return out
		while true:
			_space()
			if _i >= _n or _b[_i] != 0x22:
				return _fail("a key was expected")
			var key_start := _i
			var key: Variant = _string()
			if why != "":
				return null
			var key_end := _i
			_space()
			if _i >= _n or _b[_i] != 0x3A:
				return _fail("a colon was expected")
			_i += 1
			_space()
			var value: Variant = _value(level + 1)
			if why != "":
				return null
			if key is String:
				if out.has(key):
					twice = true
				else:
					out[key] = value
			else:
				# A key that is not UTF-8 is never one the kit reads; only a second copy of it counts.
				var raw := _b.slice(key_start, key_end).hex_encode()
				if broken_keys.has(raw):
					twice = true
				broken_keys[raw] = true
			_space()
			if _i >= _n:
				return _fail("cut off")
			var c: int = _b[_i]
			if c == 0x7D:
				_i += 1
				break
			if c != 0x2C:
				return _fail("a comma or a closing brace was expected")
			_i += 1
		if twice:
			return REPEATED
		return out

	func _array(level: int) -> Variant:
		if level > _most:
			return _fail("nested more than %d levels" % _most)
		_i += 1
		var out := []
		_space()
		if _i < _n and _b[_i] == 0x5D:
			_i += 1
			return out
		while true:
			_space()
			var value: Variant = _value(level + 1)
			if why != "":
				return null
			out.append(value)
			_space()
			if _i >= _n:
				return _fail("cut off")
			var c: int = _b[_i]
			if c == 0x5D:
				_i += 1
				break
			if c != 0x2C:
				return _fail("a comma or a closing bracket was expected")
			_i += 1
		return out

	func _string() -> Variant:
		_i += 1
		var parts := PackedStringArray()
		var start := _i
		var broken := false
		while true:
			if _i >= _n:
				return _fail("cut off inside a string")
			var c: int = _b[_i]
			if c == 0x22:
				break
			if c < 0x20:
				return _fail("a control character inside a string")
			if c == 0x5C:
				if not broken:
					parts.append(decode(_b, start, _i))
				_i += 1
				if _i >= _n:
					return _fail("cut off inside a string")
				var e: int = _b[_i]
				_i += 1
				var text := ""
				if e == 0x22:
					text = "\""
				elif e == 0x5C:
					text = "\\"
				elif e == 0x2F:
					text = "/"
				elif e == 0x62:
					text = char(8)
				elif e == 0x66:
					text = char(12)
				elif e == 0x6E:
					text = "\n"
				elif e == 0x72:
					text = "\r"
				elif e == 0x74:
					text = "\t"
				elif e == 0x75:
					var code := _hex4()
					if code < 0:
						return _fail("a bad \\u escape")
					if code >= 0xD800 and code <= 0xDBFF and _i + 1 < _n and _b[_i] == 0x5C and _b[_i + 1] == 0x75:
						var back := _i
						_i += 2
						var low := _hex4()
						if low >= 0xDC00 and low <= 0xDFFF:
							code = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00)
						else:
							_i = back  # read again as its own escape
					if (code >= 0xD800 and code <= 0xDFFF) or code == 0:
						broken = true
					else:
						text = char(code)
				else:
					return _fail("a bad escape")
				if not broken:
					parts.append(text)
				start = _i
				continue
			if c < 0x80:
				_i += 1
				continue
			var size := utf8_size(_b, _i, _n)
			if size == 0:
				broken = true
				_i += 1
			else:
				_i += size
		if not broken:
			parts.append(decode(_b, start, _i))
		_i += 1
		if broken:
			return BROKEN
		return "".join(parts)

	func _hex4() -> int:
		if _i + 4 > _n:
			return -1
		var code := 0
		for k in 4:
			var d := _hex_digit(_b[_i + k])
			if d < 0:
				return -1
			code = code * 16 + d
		_i += 4
		return code

	static func _hex_digit(c: int) -> int:
		if c >= 0x30 and c <= 0x39:
			return c - 0x30
		if c >= 0x41 and c <= 0x46:
			return c - 0x41 + 10
		if c >= 0x61 and c <= 0x66:
			return c - 0x61 + 10
		return -1

	func _number() -> Variant:
		var start := _i
		if _b[_i] == 0x2D:
			_i += 1
		if _i >= _n or not _digit(_b[_i]):
			return _fail("a digit was expected")
		if _b[_i] == 0x30:
			_i += 1
		else:
			while _i < _n and _digit(_b[_i]):
				_i += 1
		var whole := true
		if _i < _n and _b[_i] == 0x2E:
			whole = false
			_i += 1
			if _i >= _n or not _digit(_b[_i]):
				return _fail("a digit was expected after the point")
			while _i < _n and _digit(_b[_i]):
				_i += 1
		if _i < _n and (_b[_i] == 0x65 or _b[_i] == 0x45):
			whole = false
			_i += 1
			if _i < _n and (_b[_i] == 0x2B or _b[_i] == 0x2D):
				_i += 1
			if _i >= _n or not _digit(_b[_i]):
				return _fail("a digit was expected in the exponent")
			while _i < _n and _digit(_b[_i]):
				_i += 1
		var text := _b.slice(start, _i).get_string_from_ascii()
		if whole and _i - start <= 15:
			return text.to_int()
		return text.to_float()

	static func _digit(c: int) -> bool:
		return c >= 0x30 and c <= 0x39


## Section 2's refresh rules, with the clock passed in, in the order they are checked each time the game (or its own
## timer) asks: a 429's wait holds every filter; this filter's last call under 10 seconds ago with an ok answer still
## kept hands that list back; 10 calls in the last 60 seconds make the game wait; otherwise a call. It also keeps the
## last good list of 8 filter sets at most, and counts the automatic refresh's runs.
class Refresh:
	const CALL := "call"
	const KEPT := "kept"
	const WAIT := "wait"

	var _same := 10.0
	var _per_minute := 10
	var _most_kept := 8
	var _auto_most := 20
	var _limited_until := -1.0
	var _calls: Array[float] = []
	var _last_call: Dictionary = {}
	var _last_ok: Dictionary = {}
	var _kept: Dictionary = {}
	var _kept_order: Array[String] = []
	var _auto_runs := -1
	var _gap := 5.0
	var _opened_at := -1000000.0

	func _init(same_seconds: int, per_minute: int, most_kept: int, auto_runs: int, open_gap: int) -> void:
		_same = same_seconds
		_per_minute = per_minute
		_most_kept = most_kept
		_auto_most = auto_runs
		_gap = open_gap

	## [CALL, {}], or [KEPT or WAIT, what the game holds].
	func ask(key: String, now: float) -> Array:
		if now < _limited_until:
			return [WAIT, held(key, "limited", ceili(_limited_until - now), true)]
		if _last_call.has(key) and now - float(_last_call[key]) < _same and _last_ok.get(key, false) and _kept.has(key):
			return [KEPT, held(key, "ok", 0, true)]
		while not _calls.is_empty() and now - _calls[0] >= 60.0:
			_calls.pop_front()
		if _calls.size() >= _per_minute:
			return [WAIT, held(key, "limited", maxi(1, ceili(_calls[0] + 60.0 - now)), true)]
		return [CALL, {}]

	func called(key: String, now: float) -> void:
		_last_call[key] = now
		_calls.append(now)

	## What the game holds after a reply: an ok list is kept for its filter; any other reply hands back the filter's
	## last good list with its own status. A 429 holds every call until its wait has passed.
	func reply(key: String, result: Dictionary, now: float) -> Dictionary:
		var status: String = result["status"]
		_last_ok[key] = status == "ok"
		if status == "ok":
			_kept_order.erase(key)
			_kept_order.append(key)
			_kept[key] = result
			while _kept_order.size() > _most_kept:
				_kept.erase(_kept_order.pop_front())
			return held(key, "ok", 0, false)
		var wait := 0
		if status == "limited":
			wait = result["retry_after"]
			_limited_until = now + wait
		return held(key, status, wait, false)

	func held(key: String, status: String, retry_after: int, from_cache: bool) -> Dictionary:
		var kept: Dictionary = _kept.get(key, {})
		return {"status": status, "servers": kept.get("servers", []), "rent": kept.get("rent"), "from_cache": from_cache,
			"retry_after": retry_after, "detail": ""}

	## True when the Rent page may open now (and counts it): at most once in `open_gap` seconds; exactly then it may.
	func may_open(now: float) -> bool:
		if now - _opened_at < _gap:
			return false
		_opened_at = now
		return true

	func auto_start() -> void:
		_auto_runs = 0

	func auto_stop() -> void:
		_auto_runs = -1

	## True when this tick of the 30-second timer refreshes: the twentieth (10 minutes after the start) is the last.
	func auto_tick() -> bool:
		if _auto_runs < 0:
			return false
		_auto_runs += 1
		if _auto_runs > _auto_most:
			_auto_runs = -1
			return false
		return true
