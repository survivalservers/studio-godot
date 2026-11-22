extends Control
## A server list for your game's own menu, drawn from the GameServerList autoload: Official and Community rows, a Join
## button for each, Refresh, and the Rent your own server button when the list offers one.
##
## Run it with: godot --path . res://demo/server_list_menu.tscn (set survival_servers/app_id, or GameServerList.app_id,
## to your app's ID first). Copy what you need: every server name goes in a Label, never a RichTextLabel, and the
## Rent button opens the page only from the player's press.

@onready var _rows: VBoxContainer = $List/Rows
@onready var _note: Label = $List/Note
@onready var _refresh: Button = $List/Buttons/Refresh
@onready var _rent: TextureButton = $List/Rent
@onready var _rent_words: Button = $List/RentWords


func _ready() -> void:
	_rent.texture_normal = GameServerList.rent_button_texture(true)
	_rent_words.text = GameServerList.RENT_BUTTON_TEXT
	_rent.pressed.connect(_on_rent_pressed)
	_rent_words.pressed.connect(_on_rent_pressed)
	_refresh.pressed.connect(_on_refresh_pressed)
	GameServerList.list_updated.connect(_show_list)
	_show_list(GameServerList.list)
	await GameServerList.find_servers()
	GameServerList.start_auto_refresh()


func _exit_tree() -> void:
	GameServerList.stop_auto_refresh()


func _on_refresh_pressed() -> void:
	GameServerList.refresh()


func _on_rent_pressed() -> void:
	GameServerList.open_rent_page()


func _show_list(list: Dictionary) -> void:
	for child in _rows.get_children():
		child.queue_free()
	var servers: Array = list.get("servers", [])
	var community := 0
	for server in servers:
		_rows.add_child(_row(server))
		if server["kind"] == "community":
			community += 1
	match list.get("status", ""):
		"ok":
			if servers.is_empty():
				_note.text = "No servers yet."
			elif community == 0:
				_note.text = "No community servers yet."
			else:
				_note.text = ""
		"limited":
			_note.text = "Refreshing again in %d seconds." % list.get("retry_after", 0)
		_:
			_note.text = "No servers to show right now." if servers.is_empty() else ""
	var can_rent := GameServerList.can_rent()
	_rent.visible = can_rent and _rent.texture_normal != null
	_rent_words.visible = can_rent and _rent.texture_normal == null
	# What the menu drew, one line each, so a test (or you) can read it from the output.
	print("menu: %d rows, %s, rent button %s" % [servers.size(), list.get("status", ""), "shown" if can_rent else "hidden"])


func _row(server: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	var players: Dictionary = server["players"]
	var count := str(players["count"]) if players["limit"] == null else "%d / %d" % [players["count"], players["limit"]]
	var kind := "Community" if server["kind"] == "community" else "Official"
	row.add_child(_cell(server["name"] if server["name"] != null else "Unnamed server"))
	row.add_child(_cell(kind))
	row.add_child(_cell(count))
	row.add_child(_cell(server["region"]))
	var join := Button.new()
	join.text = "Join"
	join.pressed.connect(func() -> void: print("join ", GameServerList.join_address(server)))
	row.add_child(join)
	print("menu row: ", server["name"], " | ", kind, " | ", count, " | ", server["region"])
	return row


## Text from the list stays text: a plain Label, never a RichTextLabel, and never looked up as a translation key.
func _cell(text: String) -> Label:
	var cell := Label.new()
	cell.text = text
	cell.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.clip_text = true
	return cell
