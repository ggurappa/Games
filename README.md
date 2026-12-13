# Family Dots & Boxes

A local multiplayer Dots & Boxes game that runs in the browser. One PowerShell script serves the page and stores games and profiles as JSON files, so everyone on the same network can play from phones, tablets, or other computers without installing anything else.

## What you need

- Windows with PowerShell
- A browser on each device that will play
- Administrator rights the first time you start the server (so it can open the firewall port)

## Start the server

From this folder:

```powershell
powershell -ExecutionPolicy Bypass -File .\start.ps1
```

If the window is not already elevated, the script relaunches itself as Administrator. It then:

1. Creates `data\` and `data\profiles\` if they are missing
2. Adds an inbound firewall rule named `DotsAndBoxes` for TCP port **8080** (only if that rule does not already exist)
3. Loads any saved games and profiles
4. Listens on `http://+:8080/` and prints `http://localhost:8080` plus the machine’s LAN addresses

Open one of those addresses on each device. Press **Ctrl+C** in the server window to stop it.

## How to play

1. **Pick or create a profile.** Each person gets a name (up to 16 characters), an emoji, or a photo. The photo is cropped to a small square before it is saved. The chosen profile is remembered in the browser (`localStorage`).
2. **Create a game.** Choose a name, a board of 3×3, 4×4, 5×5, or 6×6 boxes, and 2, 3, or 4 players. Or play alone against the computer (Easy, Normal, or Hard).
3. **Join from other devices.** Other people open the same address, pick their own profile, and tap **Join**. A game starts on its own when the player slots are full. The creator can also start early once at least two people have joined. Anyone can watch without taking a seat.
4. **Draw lines.** On your turn, tap a dashed edge between two dots. If that line closes one or two boxes, you score them and take another turn. The last line drawn pulses so everyone can see what just happened.
5. **Finish.** When every box is claimed, the page shows rankings and confetti. Finished games stay in **History**, where you can replay them move by move (including auto-play) or delete them.

The creator of a running game can restart it (same players, empty board) or delete it for everyone.

### Computer opponent

A solo game adds a **Computer** seat and starts immediately. The computer waits briefly, then plays:

| Level | Behavior |
| --- | --- |
| Easy | Random legal line |
| Normal | Takes a box when it can, otherwise avoids giving one away |
| Hard | Same as Normal, and when it must give a box away it chooses the line that hands over the fewest boxes |

## Data

Everything lives under `data\`:

| Path | Contents |
| --- | --- |
| `data\<game-id>.json` | One game: name, board size, players, move log, scores, and version |
| `data\profiles\<profile-id>.json` | One profile: name, emoji or photo, and version |

Each file looks like `{"v":1,"data":{ ... }}`. The version number is used so two devices do not overwrite each other. A save sends the version it last saw (`X-Base-Version`). If that no longer matches the file, the server answers **409** and the page reloads the latest state.

Games are stored as a move log (`h:index:player` or `v:index:player`). The board, scores, and whose turn it is are rebuilt from that log in the browser, including during replay.

Deleting a game or profile removes its JSON file. Deleting a profile does not rewrite old games; those still show the name that was saved on the game.

## API

The page talks only to this server. Responses are not cached.

| Method | Path | What it does |
| --- | --- | --- |
| `GET` | `/` or `/index.html` | Serves the game page |
| `GET` | `/api/games` | All games, keyed by id |
| `GET` | `/api/profiles` | All profiles, keyed by id |
| `PUT` | `/api/games/{id}` | Create or update a game (ids are 1–40 lowercase letters or digits) |
| `PUT` | `/api/profiles/{id}` | Create or update a profile |
| `DELETE` | `/api/games/{id}` | Delete a game |
| `DELETE` | `/api/profiles/{id}` | Delete a profile |

`PUT` bodies must be JSON objects and at most 300,000 characters. Include header `X-Base-Version` with the version you last read (`0` for a new id).

The browser polls `/api/games` about every 1.5 seconds and `/api/profiles` about every 5 seconds, so moves and new players show up on the other devices without a refresh.

## Files

| File | Role |
| --- | --- |
| `index.html` | The whole game: lobby, profiles, board, computer player, and replay |
| `start.ps1` | HTTP server, firewall setup, and JSON storage |
| `data\` | Saved games and profiles (created on first run) |
