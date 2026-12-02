# The Second Shadow

[Leer en español](README.md)

I'm **TheDalex**, and this is my mod for playing **Little Nightmares II in local co-op**. Two people sit at the same PC and play the campaign together, either as two Monos or with the second player controlling **Six**, which is how I recommend playing it.

**v0.8.0 Alpha · Windows x64 · original Steam edition · MIT**

This is still an alpha. I have tested the full Wilderness chapter in co-op, the start of the School with a bully head for each player, keyboard and gamepad controls, and that settings are saved. The rest of the campaign is still being tested. [Known bugs](docs/PENDIENTES.md) (Spanish).

## Play as Six

If this is your first time with the mod, start here. One player is Mono and the other controls the Six from the story, with her own outfit, animations and scenes. When the story separates them, player 2 keeps playing as **Dark Six** until she comes back. Her outfit switches on its own between her starting clothes, the yellow raincoat and Dark Six.

It is also the mode that works best right now. The game already accounts for Six in its puzzles and cutscenes, so there is less to adapt than with two Monos.

To turn it on, open **F6 → 4 → 5** from the game's main menu, then load or start a save.

## What you can do together

- **Offer a hand.** Press **F1** (P1), **F2** (P2) or **LB** on a gamepad once. If your partner is hanging from a ledge or falling in front of you within reach, you grab them and pull them up automatically. Press again to lower your hand.
- **Boost your partner.** Turn it on in **F6 → 4 → 3**. Press **F3** (P1) or **F4** (P2) to crouch. Your partner walks up in front, presses grab and gets launched upwards.
- **Call your partner.** Shout to call them. A notice appears and, if they are off screen, an arrow points to them. **F9** and **F10** teleport one player to the other with a TV effect.
- **Shared checkpoints.** If one player dies, both go back to the last checkpoint and P2 respawns with their settings. Optional *dangerous separation* distorts the screen if you drift too far apart and can cost you the checkpoint.

You can play on a shared keyboard, keyboard + gamepad, or two gamepads. The camera can be the original shared camera, a stable shared camera, or **split screen** (horizontal or vertical), with an option to fill the screen.

### What P2 can do on their own

**P2 Events** are on by default. Player 2 can use keys on padlocks, pull levers, pick up and wear their own bully head in the School, and squeeze through narrow passages. The game keeps track of who did what.

Several story moments were also changed so P2 takes part: arriving through the TV in the Wilderness intro, sitting and waking up at checkpoints, Six's table, shooting the Hunter, the raft, the Pale City TVs, the music box and the final bridge. In the Hospital P2 has their own flashlight, and in the Pale City their own remote.

The menu is in English and Spanish (**F6 → 4 → 6 · Language**). You can rebind P2's keys, give P2 hats when playing with two Monos, and your settings are kept between sessions.

## Coming next

- **Mod achievements.** There is already an **Achievements** tab in the game menu. The Steam tab shows your Steam achievements; The Second Shadow tab is being filled in, and one achievement unlocks an extra ending.
- **Online mode.** Shown as "In development" in **F6 → 1 → 2**. [How it will work](docs/EN-LINEA.md) (Spanish).

## Play with a friend online (Remote Play Together)

Little Nightmares II has no Remote Play Together on Steam, but you can start it through a free Steam app that does (for example RetroArch): put `"<game folder>\Helios\Binaries\Win64\Little Nightmares II.exe" %command%` in that app's **Launch Options**, launch the app from Steam, then invite your friend with **Shift + Tab → Remote Play Together**. Only the host needs the game and the mod. Press **F7** to add P2 and give your friend's controller to P2 in **F6 → 7**. Not yet tested in game. [Full guide](docs/JUGAR-A-DISTANCIA.md) (Spanish).
- **Fixes.** Known bugs, including ones that can block progress, are listed in [the bug list](docs/PENDIENTES.md).

## Download and install

You need the **original Steam edition of Little Nightmares II** and the matching **UE4SS** build. The game and UE4SS are downloaded separately. Only the original Steam edition has been verified so far; the Enhanced Edition and others are still untested. [Exact compatibility](docs/compatibilidad.json).

From the release assets, download **`The-Second-Shadow-v0.8.0-alpha.zip`** (not the automatic *Source code* ZIP). [Download v0.8.0 Alpha](https://github.com/TheDeniol1/The-Second-Shadow/releases/tag/v0.8.0-alpha).

1. Download UE4SS exactly as [zDEV-UE4SS_v3.0.1-1161-g6eb3d9bc.zip](https://github.com/UE4SS-RE/RE-UE4SS/releases/download/experimental/zDEV-UE4SS_v3.0.1-1161-g6eb3d9bc.zip). Do not extract it.
2. Extract the mod ZIP into its own folder, open PowerShell there and run, with your own paths:
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\Instalar.ps1 -GameDirectory "D:\Games\Little Nightmares II" -RuntimeZip "D:\Downloads\zDEV-UE4SS_v3.0.1-1161-g6eb3d9bc.zip"
   ```
   The installer checks the game version and the UE4SS ZIP before copying anything, and stops if it finds an existing UE4SS install so it does not overwrite it. The full guide, including updating an existing install, is in [INSTALACION.md](docs/INSTALACION.md) (Spanish).
3. In game, press **F7** to add P2 and **F6** to open the menu. For both players to start from the intro, add P2 before starting a new game.

All keys and options are in the [controls guide](docs/CONTROLES.md) (Spanish).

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
| Call partner | **M** |
| Boost partner | **F4** |
| Offer a hand | **F2** |

On a gamepad P2 uses: left stick move, **A** jump, **RT** grab, **LT** crouch, **X** run, **Y** use/throw, **B** flashlight/remote, **LB** offer a hand, **D-pad up** call. Gamepads exposed as Xbox controllers through Steam Input are supported. Assign gamepads in **F6 → 7**.

## Reporting a bug

Tell me which chapter or checkpoint it happened in, what each player was doing, whether you were playing as Six or two Monos, and which camera and controls you used. Steps to reproduce help a lot. [Open an issue](https://github.com/TheDeniol1/The-Second-Shadow/issues) — English or Spanish is fine.

You can attach the relevant part of `UE4SS.log` after removing personal paths. **F8** writes a marker in the log so you can find that moment.

## Credits and license

I'm **TheDalex**, author of The Second Shadow. I used AI tools to help build the mod.

Thanks to the authors of **SplitScreenMod** and the **UE4SS** team; their work was the starting point for the split screen. [Full credits and third-party notices](CREDITOS.md).

My code and documentation are under the [MIT](LICENSE) license. Little Nightmares II and its assets belong to their respective owners. This is an unofficial fan mod, not affiliated with Tarsier Studios or Bandai Namco Entertainment.
