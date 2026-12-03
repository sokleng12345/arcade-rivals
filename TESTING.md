# Testing report

Tests ran on Godot 4.7.2 on Linux. Re-run from the project root after importing resources.

| Check | Observed result |
| --- | --- |
| `godot --headless --script tests/core.gd` | Passed countdown, damage, blocking, energy, timer, draw replay, round scoring, ultimate cost and a five-hit chain. |
| `godot --headless --script tests/ui.gd` | Passed menu navigation, difficulty, fighter and stage selection, battle entry, injected simultaneous touches, training toggles and reset, control relocation and preferences reset. |
| `tests/run_network.sh` | Passed direct LAN host and guest over loopback ENet, match input and movement, synchronized local rematch and disconnect cleanup. Also passed online room creation and code join using the actual dedicated server entry point, ready state, character and stage synchronization, movement, RTT and disconnect cleanup. |
| Linux native rendering | OpenGL compatibility mode ran through the main menu and scripted UI checks on Mesa llvmpipe. The menu and training HUD were captured and visually inspected. The cloud environment had no audio output device. |
| Android export | Godot exported the ARM64 debug APK. Android SDK tools verified its signature, ZIP contents and metadata, including landscape, ARM64, package ID and permissions. |

## Known gaps and unverified behavior

- No Android handset or emulator was available for installation, touch ergonomics, vibration, sound output, safe-area or 60 FPS profiling. The APK has build and signature verification only.
- Network tests used multiple real Godot processes on one machine. Cross-network play, routing, Android Wi-Fi isolation and packet-loss behavior still need physical or remote testing. The package includes a configurable headless server. It requires its own reachable UDP host.
- Disconnections end the current match. Players can manually rejoin an available room and start another match. The project does not resume an in-progress match or support rollback. LAN uses manually entered IP addresses.
- English covers the full interface. Spanish currently translates selected navigation labels only.
- Round events have original synthesized audio cues. Spoken announcer lines are outstanding.
- The roster uses original procedural sprite sheets with four frames per pose. More hand-authored animation frames and broader balance playtesting would improve polish.

## Fighter look update · 0.2.0

- Re-ran the core, UI and separate LAN/online process suites on Godot 4.7.2. All passed.
- Rendered and inspected the roster, versus screen, and all four specials and ultimates with the native OpenGL compatibility renderer.
- Re-exported the ARM64 APK, verified its signature, and confirmed the version and package ID with Android SDK tools.
- Android handset rendering and performance remain untested.

## Play Together Update · 0.3.0

- Headless UI tests covered diagonal joystick movement, dead zone, simultaneous attack input, release, layout editing and two independent players in a same-screen match and rematch.
- Separate Godot processes verified broadcast discovery, joining a discovered LAN game, synchronized rematches, and private-room movement and disconnect cleanup over both UDP and the local WebSocket server.
- Phone hotspot and Wi-Fi discovery still need Android handset verification. The WebSocket transport was exercised on loopback. There is no public game server configured for this release.
- Visually checked the single virtual joystick, the two-player layout and the Multiplayer menu in Godot's native compatibility renderer. Verified the 0.3.0 APK signature, package ID, alignment and archive integrity.

## Hosted server package

The Docker image built and its health endpoint responded locally. Two Godot test clients connected through the container's WebSocket proxy and verified room creation and join, fighter and arena selection, ready state, movement, ping, and disconnect cleanup. Public hosting still requires a connected provider and verification over its HTTPS endpoint.

## Server link update · 0.3.1

The app accepts pasted HTTPS game-server addresses and converts them to secure WebSocket URLs. Tests cover preserved paths and query strings, existing WebSocket URLs, invalid links and the prior IP-address path. The APK was rebuilt and signed. A reachable public Arcade Rivals server is still needed to verify the full flow between phones on separate networks.
