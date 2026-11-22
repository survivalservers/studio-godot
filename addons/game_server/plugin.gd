@tool
extends EditorPlugin
## Turning the add-on on adds the GameServer and GameServerList autoloads; turning it off removes them. Nothing else runs
## in the editor.

const AUTOLOAD := "GameServer"
const LIST_AUTOLOAD := "GameServerList"


func _enable_plugin() -> void:
	var folder: String = get_script().resource_path.get_base_dir()
	add_autoload_singleton(AUTOLOAD, folder.path_join("game_server.gd"))
	add_autoload_singleton(LIST_AUTOLOAD, folder.path_join("server_list.gd"))


func _disable_plugin() -> void:
	remove_autoload_singleton(LIST_AUTOLOAD)
	remove_autoload_singleton(AUTOLOAD)
