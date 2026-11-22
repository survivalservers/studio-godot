# Survival Servers Studio add-on for Godot 4

> Godot add-on for [Survival Servers Studio](https://studio.survivalservers.com/), written in GDScript. For dedicated
> servers and for your game's own server list.

It adds two autoloads:

- **`GameServer`**, for your dedicated server: reads its port and its match, says when it's ready, reports players,
  hears shutdown notices, and ends the match. Run anywhere else, such as the editor or your own PC, every call does
  nothing, so the same export also runs as a plain local server.
- **`GameServerList`**, for your game client: the server list for your game's own menu. Official rows are your
  studio's servers. Community rows are servers your players rented from Survival Servers, with a Rent your own server
  button.

Plain GDScript over Godot's own `HTTPRequest`: no native code, nothing to build. Apache-2.0.

## Install

1. Copy `addons/game_server` into your project. The add-on isn't on the Asset Library yet.
2. In **Project > Project Settings > Plugins**, turn on **Survival Servers Studio**.

## Your dedicated server

Once your game port is bound:

```gdscript
func _ready() -> void:
	udp.bind(GameServer.port())                       # the game port, 7777 when not hosted
	GameServer.allocated.connect(_on_match)           # the match: ID, labels, settings, arguments
	GameServer.shutdown_requested.connect(_on_stop)   # save and quit before notice["deadline"]
	await GameServer.ready_for_players()


func _on_player_joined(id: String) -> void:
	GameServer.player_connect(id)


func _on_player_left(id: String) -> void:
	GameServer.player_disconnect(id)


func _on_match_over() -> void:
	await GameServer.stop("match_over")
	get_tree().quit(0)
```

| Call | What it does |
|---|---|
| `port(name = "game", fallback = 7777)` | The port to listen on |
| `public_address(name = "game")` | The address players connect to, such as `203.0.113.24:31042` |
| `ready_for_players()` | Says it's ready, then waits in the background for the match and for a shutdown notice |
| `allocated(allocation)` | Signal: a match took this game server |
| `shutdown_requested(notice)` | Signal: save and quit before `notice["deadline"]` |
| `player_connect(id)`, `player_disconnect(id)` | A player joined or left. IDs are 1 to 128 characters |
| `set_player_count(count)` | The player count, for games without player IDs |
| `set_label(name, value)`, `remove_label(name)` | Labels you can filter game servers by in the API |
| `tick(p50_ms, p99_ms, hz = 0)` | Frame times for the last second, shown beside the CPU and memory graphs |
| `health()` | Still alive, for a version whose health check is the local API |
| `stop(reason = "")` | Ends the match. Quit after it |

Godot doesn't catch SIGTERM, so set your Linux version to stop through the local API
(`"stop": {"method": "local_api"}`): connect `shutdown_requested`, save, and quit.

## Your game's server list

Set your app's ID once (project setting `survival_servers/app_id`), then:

```gdscript
func _ready() -> void:
	GameServerList.list_updated.connect(_draw_list)
	rent_button.texture_normal = GameServerList.rent_button_texture()
	rent_button.pressed.connect(GameServerList.open_rent_page)    # only from the player's press
	await GameServerList.find_servers({"region": "europe-west"})


func _draw_list(list: Dictionary) -> void:
	for server in list["servers"]:
		var label := Label.new()                                   # a plain Label, never a RichTextLabel
		label.text = server["name"] if server["name"] != null else "Unnamed server"
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		rows.add_child(label)
		# join with GameServerList.join_address(server), such as 203.0.113.10:31000
	rent_button.visible = GameServerList.can_rent()
```

- `find_servers(filter)` filters by `region`, `continent`, `players_below`, `kind` (`"official"` or `"community"`)
  and `limit`.
- `start_auto_refresh()` refreshes every 30 seconds, for up to 10 minutes.
- Show the Rent button only when `can_rent()` is true, and open the page only from the player's press.
- Server names come from players. Show them as plain text, never as BBCode, a format pattern or a translation key.
- A failed call hands back the last good list and a `status`. The add-on never stops your game or shows a window.
- Limits: the same question once every 10 seconds, 10 calls a minute in all. Each call has 10 seconds and 1 MiB, and
  follows no redirect.
- For tests, `set_list_address(address)` takes another list address (https, or plain http to 127.0.0.1, localhost or
  [::1]), from your own code before the first call. While it's set, there's no Rent button.

**For your privacy notice.** The list call goes from the player's PC to Survival Servers, so we see the player's
internet address, as with any internet request. We use it only for the call limit, and we never keep it with the
record of the call. The kit puts no player name, ID or other player data into the call.

The call uses Godot's own HTTP and the add-on sets no proxy of its own: on desktop and mobile Godot uses no system or
environment proxy, so the call goes straight to Survival Servers, and in a Web export the browser makes it with its
own settings.

If you export only selected scenes, add `addons/game_server/art` to the export's resources.

## Demo

```bash
godot --headless --path .                                  # a match server on UDP port 7777
godot --path . res://demo/server_list_menu.tscn            # the server list menu (set survival_servers/app_id first)
```

The tests sit beside this folder in the samples repository: `GODOT=/path/to/godot go test ./godot-addon-tests`.

## Known limitations

The server list hasn't run in an exported game yet.

## Links

- [Godot guide](https://studio.survivalservers.com/docs/get-started/godot/)
- [Local API](https://studio.survivalservers.com/docs/game-server/local-api/)

## License

Apache-2.0. See [LICENSE](LICENSE).
