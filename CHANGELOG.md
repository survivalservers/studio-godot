# Changes

What changed in each release of the Godot add-on, newest first.

## 0.2.0 (not yet released)

- `GameServer.wait_rooms()` reads the game server's open rooms when its version holds several matches in one game
  server (`rooms_per_process`): the whole list each time, under a version that only goes up. Where rooms are not
  available (an agent older than rooms answers 404, or a run by hand) `rooms_available` is false and the call answers
  `{}` at once, never an error.
- The server list for your game's own menu: the `GameServerList` autoload (Official and Community rows, refresh, the
  Rent your own server link, the button's pictures and our name) and a sample menu, `demo/server_list_menu.tscn`.

## 0.1.0 (not yet released)

- The first release.
