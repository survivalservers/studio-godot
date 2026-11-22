# Godot Asset Library listing: draft

The words for the add-on's listing on the Godot Asset Library, one per form field, in the form's order.
This is a draft. Nothing is submitted. The words wait for a yes before they go anywhere.
The repository, the commit and the links to the icon and the previews are filled in once they exist.
`.gitattributes` keeps this file and the `store` folder (the icon) out of the add-on's download, as it keeps everything at the top but `addons/`.

## The form

| Field | What goes in |
|---|---|
| Asset Name | Survival Servers Studio |
| Category | Tools (an add-on, shown inside a project) |
| Godot version | 4.7 |
| Version | 0.2.0 |
| Repository host | GitHub |
| Repository URL | The add-on's own public repository, with this folder at its root. To fill. |
| Issues URL | Empty: the repository's own GitHub issues. |
| Download Commit | The full hash of the commit to list, in that repository. To fill. |
| Icon URL | A direct `raw.githubusercontent.com` link to `store/icon.png` in the repository, at the listed commit: our mark as a 128 x 128 PNG, the same picture as the Unreal plugin's icon. |
| License | Apache 2.0 |
| Description | The text below, as it is (the form takes plain text only). |
| Previews | Up to three, below. |

Why these picks:

- Godot version: the form takes one version per entry. 4.7 is the only one the add-on is tested with (4.7.2).
  The add-on carries Godot's `.uid` files, which Godot 4.4 and later write. Older 4.x versions are untested.
- Version: `plugin.cfg` and `CHANGELOG.md` say 0.2.0.
- License: `LICENSE` at the top and in `addons/game_server/` is Apache 2.0, each with its `NOTICE` beside it.

## Description

```text
Run your Godot 4 game as a dedicated server on Survival Servers Studio, and give your game's own menu a server list.

The add-on is plain GDScript over Godot's own HTTPRequest. There's no native code and nothing to build. Turn it on under Project > Project Settings > Plugins, and it adds two autoloads: GameServer and GameServerList.

GameServer is for your dedicated server.
- It reads the server's ports and its match: the match ID, labels, settings and arguments.
- It says when the server is ready for players.
- It reports players, labels and the last second's update times.
- It hears the shutdown notice, so your server can save and quit in time.
- It ends the match when the match is over.
Run anywhere else, such as the editor or your own PC, every call does nothing. The same export also runs as a plain local server.

GameServerList is for your game client.
- It lists your game's servers for the menu you draw yourself. Official rows are your studio's servers. Community rows are servers your players rented from Survival Servers.
- It hands you the Rent your own server button as a picture, and our name and mark.
- It opens our order page in the player's own browser when the player presses the button, and never on its own.
- It never stops your game, never shows a window and never writes a file.
- Its limits are fixed: the same question once every 10 seconds, 10 calls a minute, 10 seconds per call and an answer of at most 1 MiB.

For your privacy notice: the list call goes from the player's PC to Survival Servers, so we see the player's IP address, as with any request over the internet. We use it only for the call limit, and we never keep it with the record of the call. The add-on puts no player name, ID or other player data into the call.

The repository also holds a demo: a tiny match server and a server list menu. The demo stays out of the download.

Tested headless with Godot 4.7.2 on Linux, including the add-on copied into a fresh project and turned on in the editor.

Docs: https://studio.survivalservers.com/docs/get-started/godot/
```

## Previews

Each preview is a link to a picture or a YouTube video. These are real pictures we already have.
The paths are where our own source keeps them: the website's pictures (`site/product/img`) are not in the public repositories.
None of them shows Godot itself: we have no picture of the add-on in the Godot editor, or of the demo's menu.
Each needs a public direct link before it can go in the form. A preview's Thumbnail URL can be the same link.

| # | Picture (path in our source) | Size | What it shows |
|---|---|---|---|
| 1 | `oss/samples/godot-addon/addons/game_server/art/rent-button-2x.png` | 960 x 240 PNG | The Rent your own server button the add-on hands to a game's menu, with our name. |
| 2 | `site/product/img/panel-persistent.webp` | 2240 x 996 WebP | A persistent server's page in the studio panel: players, CPU, memory, and frame time against its 50 ms. The add-on's player and update time calls feed it. |
| 3 | `site/product/img/panel-console.webp` | 2240 x 420 WebP | A game server's live log in the studio panel: ready, the match allocated, and five players joining. |

The form names no picture format for previews. The icon field takes only PNG or JPG, so a PNG copy of 2 and 3 is the safe choice.
Those copies are made for the form and are not kept in the repository.

## Open before submitting

- The add-on's own public repository, with `.gitattributes` at its root, and the commit to list.
- The icon's direct link, at the listed commit.
- The Asset Library asks for a `LICENSE` with the full text and a copyright line with the year and the owner.
  Ours holds the Apache 2.0 text with its template line `Copyright [yyyy] [name of copyright owner]`.
  The filled line, `Copyright 2026 Survival Servers, LLC`, is in `NOTICE` beside it.
- The docs page the description links to: check that it answers and reads as final.
- The server list answers only once the platform's server list is turned on. Until then a list call is answered as
  an unknown address, so a menu shows no rows.
- Community rows and the Rent your own server link come only once community servers are turned on.
- One entry per Godot version: a second version (4.6, say) is a second submission, once it is tested.
