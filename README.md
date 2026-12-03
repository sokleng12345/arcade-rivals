# Arcade Rivals

Arcade Rivals is an original landscape 2D fighting game for Android, built in Godot 4 with GDScript. The editable project also runs in the desktop Godot editor. Its compatibility renderer draws the game at 640 × 360 and preserves the 16:9 playfield.

## Fighter Look Update · 0.2.0

The four fighters have redesigned sprite sheets and illustrated portraits based on the project reference. The match renderer uses new elemental animation frames for Inferno Dragon, Storm Breaker, Mountain Crusher, Frozen Eclipse, and the standard specials. Combat timing and move behavior are unchanged.

## Install and play

Use the signed debug APK at `exports/ArcadeRivals.apk` on an ARM64 device running Android 7 or newer. Transfer the file to the device, open it from the device's file app, and allow installation from that source if Android prompts. A device connected over USB for development can use `adb install -r exports/ArcadeRivals.apk`.

To edit or play on desktop, import `project.godot` using Godot 4.7.2 and press **F6** from the main scene or **F5** from any scene. Use WASD or arrows for directions, J/K/L for attacks, I to block, U for special, O for ultimate, and Shift to dash. Hold crouch while pressing Special for the secondary ability. Standard Godot-mapped controllers use the D-pad or left stick, X/Y/B for attacks, LB to block, A for special, RB for ultimate, and L3 to dash.

On Android, adjust touch size and opacity under **Settings → Edit controls**. Drag each button in the layout editor. The training dummy stands still for move and combo practice. The three-fight arcade ladder advances after a win. Drawn rounds replay and the first fighter to two round wins takes the match.

## Play together nearby · 0.3.0

On two phones, connect both to the same Wi-Fi network or phone hotspot. In **Multiplayer**, one player taps **Host nearby game**. The other taps **Find nearby game** and selects the host. Both players choose fighters and tap **Ready**. If the host does not appear, try **Enter IP manually** with the IP shown in the host lobby. Some guest networks block devices from connecting to one another, even on the same Wi-Fi.

On one device, select **Multiplayer → Two players on this screen**. Pick a fighter for each side and an arena. Player 1 uses the left half of the touchscreen and Player 2 uses the right half. Both can move and attack at once. On a keyboard, Player 1 uses WASD and J/K/L/I/U/O, and Player 2 uses the arrow keys and Z/X/C/V/B/N. Each player can use a separate controller instead.

Drag the virtual joystick to move. Drag up to jump, down to crouch, and diagonally to combine movements. Lift your thumb to return it to neutral. Controls can be repositioned from **Settings → Edit controls**.

Nearby discovery uses UDP 24779. The host still runs the LAN match itself on UDP 24777. A disconnect returns the remaining player to the lobby, where the other player can rejoin and ready up.

## Online private rooms

Run the same project with a matching Godot binary on a Linux machine reachable by both clients:

```sh
godot --headless --editor --import --quit
godot --headless -- --server=24777
```

Allow inbound UDP on the selected port in the server's firewall and hosting platform. If the machine is behind a router, it needs a port forward or a reachable VPN endpoint. Both players enter the same server hostname or IPv4 address in **Multiplayer**. Append `:PORT` when using a different port. The room creator shares the six-character room code, and the other player selects **Join private room**. Room codes are lobby identifiers. Keep the server endpoint within the intended group.

### Online over a secure WebSocket

A host with an HTTPS domain can use WebSocket transport instead of opening a public UDP game port. Start the game server on the same machine as the TLS reverse proxy:

```sh
godot --headless -- --server-ws=24780
```

Forward WebSocket Upgrade requests from your public HTTPS domain to `127.0.0.1:24780` with your reverse proxy. For example, with Caddy on the server:

```text
play.example.org {
    reverse_proxy 127.0.0.1:24780
}
```

Use your own domain in place of the example. Both players paste the same public `https://` game-server link into Multiplayer. The app connects over secure WebSocket. Then use the six-character private room code. Direct `wss://` links also work. This download includes the server software. A hosted endpoint is required for play across separate networks.

The server manages up to 16 two-player rooms. Each room runs combat at 60 Hz, accepts only recognized input bits from a room member's own connection, and broadcasts authoritative snapshots at 20 Hz. Reliable messages manage lobby changes. Unreliable sequenced messages carry inputs and snapshots. Client rendering smooths remote movement. Ping is displayed in the lobby or battle HUD. A timeout clears stale held inputs. A peer that leaves can rejoin a room while another player remains connected. The game starts a fresh match on rejoin. Empty rooms are dropped. LAN hosting is independent of this service.

## Rebuild the APK

Use Godot 4.7.2 with matching export templates, OpenJDK 17 or a compatible OpenJDK installation, and the Android SDK. Install SDK platform 36, Build Tools 36.0.0, and Platform Tools. In **Editor Settings → Export → Android**, set the Java SDK and Android SDK directories and the debug keystore, alias and password. Configure the same signing key between builds if you want Android to update an installed copy. Then run:

```sh
godot --headless --editor --import --quit
godot --headless --export-debug Android exports/ArcadeRivals.apk
```

The supplied preset exports only ARM64, using the standard Android debug template. Its Android permissions are internet and optional vibration. Store publishing requires a separate release signing and distribution setup.

## Project layout and extension

- `scripts/combat/` contains the 60 Hz authoritative model and CPU decisions. `match.gd` keeps the attack frame data, collision rules and match state independent of the UI and network.
- `scripts/networking/rooms.gd` handles the Godot ENet session, lobbies, input validation, room simulation and snapshots.
- `scripts/ui/` contains navigation, drawing, input translation, touch layout and local preferences.
- `resources/` contains typed fighter and stage data. `assets/` contains editable source PNG sheets and layers, the font, the splash, and WAV audio.

**Add a fighter.** Create a `fighter.gd` resource with a display name, speed, power and armor multipliers, move names and descriptions, reach, stun, lunge or secondary defense data, palette color, portrait, and sprite sheet. The sheet uses four columns and eighteen rows with 96 × 96 cells. Rows 0–17 are idle, forward walk, jump, crouch, block, light, heavy, kick, dash, special, ultimate, hit reaction, KO, entrance, backward walk, landing, victory and defeat. Register the resource in the UI's `ROSTER` list. Update selection layout if adding more than four cards and update the network test fixture. All clients on a server need the same roster order.

**Add a stage.** Create two 640 × 360 layers and a `stage.gd` resource. Use floor art around y=249 with the existing standing baseline at y=265. Assign an existing atmosphere or add a drawing effect in `stage_draw`. Register the resource in `STAGES` and check that the stage picker fits the new list. Clients and server need matching stage order.

Optional regeneration of the sprite sheets and elemental effects requires Python 3 with Pillow. Run `python tools/generate_fighter_art.py` from the project. To regenerate those assets along with stages and sound, run `python tools/generate_assets.py`. The shipped illustrated portraits are separate PNG assets. Asset use and third-party notices are in `ASSET_LICENSES.md`. Verification and remaining gaps are in `TESTING.md`.
