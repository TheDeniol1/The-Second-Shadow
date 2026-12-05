# The Second Shadow

[Leer en español](README.md)

I'm **TheDalex**, and this is my mod for playing **Little Nightmares II in local co-op**. Two people sit at the same PC and play the campaign together, either as two Monos or with the second player controlling **Six**, which is how I recommend playing it.

**v0.9.0 Alpha · Windows x64 · original Steam edition · MIT**

This is still an alpha. I have tested the full Wilderness chapter in co-op, the start of the School with a bully head for each player, keyboard and gamepad controls, and that settings are saved. The rest of the campaign is still being tested. [Known bugs](docs/PENDIENTES.md) (Spanish).

## Play as Six

If this is your first time with the mod, start here. One player is Mono and the other controls the Six from the story, with her own outfit, animations and scenes. When the story separates them, player 2 keeps playing as **Dark Six** until she comes back. Her outfit switches on its own between her starting clothes, the yellow raincoat and Dark Six.

It is also the mode that works best right now. The game already accounts for Six in its puzzles and cutscenes, so there is less to adapt than with two Monos.

To turn it on, open **Multiplayer → 4 → 5** from the game's main menu, then load or start a save.

## What you can do together

- **Offer a hand.** Press **F1** (P1), **F2** (P2) or **LB** on a gamepad once. If your partner is hanging from a ledge or falling in front of you within reach, you grab them and pull them up automatically. Press again to lower your hand.
- **Boost your partner.** Turn it on in **Multiplayer → 4 → 3**. Press **F3** (P1) or **F4** (P2) to crouch. Your partner walks up in front, presses grab and gets launched upwards.
- **Call your partner.** Shout to call them. A notice appears and, if they are off screen, an arrow points to them. **F9** and **F10** teleport one player to the other with a TV effect.
- **Shared checkpoints.** If one player dies, both go back to the last checkpoint and P2 respawns with their settings. Optional *Player distance* settings decide what happens when someone stays off camera too long: restart at the checkpoint (with screen distortion first) or regroup, which brings P2 next to P1. You pick the grace time and whether a countdown appears.

You can play on a shared keyboard, keyboard + gamepad, or two gamepads. The camera can be the stable shared camera, a shared framing that keeps both players in view, or **split screen** (horizontal or vertical), with options to fill the screen or keep the game's original framing.

### What P2 can do on their own

**P2 Events** are on by default. Player 2 can use keys on padlocks, pull levers, pick up and wear their own bully head in the School, and squeeze through narrow passages. The game keeps track of who did what.

Several story moments were also changed so P2 takes part: arriving through the TV in the Wilderness intro, sitting and waking up at checkpoints, Six's table, shooting the Hunter, the raft, the Pale City TVs, the music box and the final bridge. In the Hospital P2 has their own flashlight, and in the Pale City their own remote.

**Achievements.** **Multiplayer → 9** has 15 achievements of the mod's own to earn in co-op, some of them hidden, next to your Steam achievements.

The menu is in English and Spanish (**Multiplayer → 4 → 6 · Language**). You can rebind P2's keys or controller buttons, give P2 hats when playing with two Monos, and your settings are kept between sessions.

## Coming next

- **Online mode.** Shown as "In development" in **Multiplayer → 1 → 2**. [How it will work](docs/EN-LINEA.md) (Spanish).

## Play with a friend online (Remote Play Together)

Little Nightmares II has no Remote Play Together on Steam, but you can start it through a free Steam app that does (for example RetroArch): put `"<game folder>\Helios\Binaries\Win64\Little Nightmares II.exe" %command%` in that app's **Launch Options**, launch the app from Steam, then invite your friend with **Shift + Tab → Remote Play Together**. Only the host needs the game and the mod. Co-op is on by default; give your friend's controller to P2 in **Multiplayer → 7**. Not yet tested in game. [Full guide](docs/JUGAR-A-DISTANCIA.md) (Spanish).
- **Fixes.** Known bugs, including ones that can block progress, are listed in [the bug list](docs/PENDIENTES.md).

## Download and install

You need the **original Steam edition of Little Nightmares II**. UE4SS is already inside the ZIP, so there is nothing else to download. Only the original Steam edition has been verified so far; the Enhanced Edition and others are still untested. [Exact compatibility](docs/compatibilidad.json).

From the release assets, download **`The-Second-Shadow-v0.9.0-alpha.zip`** (not the automatic *Source code* ZIP). [Releases](https://github.com/TheDeniol1/The-Second-Shadow/releases).

1. Close the game. In Steam, right-click **Little Nightmares II → Manage → Browse local files**.
2. Open the ZIP and drag the **Helios** folder into that window. If Windows asks, choose **Replace**.
3. Start the game. The main menu and the pause menu now have a **Multiplayer** button with everything: add P2, camera, controllers, keys and Play as Six. **Esc** or **B** take you back to the game menu.
4. Co-op is on by default, so both players start from the intro of a new game. Turn it off in **Multiplayer** or with **F7**; the mod remembers your choice.

Updating works the same way and keeps your settings. All keys and options are in the [controls guide](docs/CONTROLES.md) (Spanish).

### Default P2 keyboard controls

| Action | Key |
| --- | --- |
| Move / climb | **I J K L** |
| Jump | **U** |
| Grab | **O** |
| Crouch | **P** |
| Run | **Right Shift** |
| Use / throw | **H** |
| Flashlight / remote | **Y** |
| Aim the flashlight / move the camera | **Num 8**, **Num 4**, **Num 5**, **Num 6** |
| Call partner | **M** |
| Boost partner | **F4** |
| Offer a hand | **F2** |

On a gamepad P2 uses: left stick move, **A** jump, **RT** grab, **LT** crouch, **X** run, **Y** use/throw, **B** flashlight/remote, **LB** offer a hand, **D-pad up** call, right stick aim the flashlight (and move P2's own camera in split screen). Aiming and the camera only work when P2 plays as Mono, not as Six. Gamepads exposed as Xbox controllers through Steam Input are supported. Assign gamepads in **Multiplayer → 7**.

## Reporting a bug

Tell me which chapter or checkpoint it happened in, what each player was doing, whether you were playing as Six or two Monos, and which camera and controls you used. Steps to reproduce help a lot. [Open an issue](https://github.com/TheDeniol1/The-Second-Shadow/issues) — English or Spanish is fine.

You can attach the relevant part of `UE4SS.log` after removing personal paths. **F8** writes a marker in the log so you can find that moment.

## Credits and license

I'm **TheDalex**, author of The Second Shadow. I used AI tools to help build the mod.

Thanks to the authors of **SplitScreenMod** and the **UE4SS** team; their work was the starting point for the split screen. [Full credits and third-party notices](CREDITOS.md).

My code and documentation are under the [MIT](LICENSE) license. Little Nightmares II and its assets belong to their respective owners. This is an unofficial fan mod, not affiliated with Tarsier Studios or Bandai Namco Entertainment.
