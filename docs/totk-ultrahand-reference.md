# TotK's Ultrahand and Zonai devices: a reference to judge the build system against

What Tears of the Kingdom does, for the playground's findings (`docs/playtests/build-playground-findings.md`) to point
at. Each line says where it comes from: **[web]** a guide or wiki (linked), **[RE]** the game's code
(`exefs/main` v1.2.1, converted with `tk-building-engine/tools/nso2elf.py`, base `0x7100000000`), **[tk_build]**
earlier analysis recorded in `addons/tk_build/README.md` ("What the analysis of the game found").

## Grabbing and carrying

- Grabbable things glow green; once held, the glow turns a faint green. **[web]** [SI](https://videogames.si.com/guides/zelda-tears-of-the-kingdom-ultrahand), [Sportskeeda](https://www.sportskeeda.com/esports/the-legend-zelda-tears-kingdom-guide-ultrahand-builds-tips-beginners)
- The held build moves only with the hold point, and the hold point moves at **limited speeds**: front/back
  (push/pull) 7.2, vertical 7.2, horizontal 1.2, gyro 12 / 1.2; stick input ×1. **[RE]** the reflection visitor
  `0x7100BB5898` pairs these names with the float table at `0x7102D0A1D0`:
  `UltraHandMoveSpeedVertical` 7.2 (`…a210`), `UltraHandMoveSpeedHorizontal` 1.2 (`…a214`),
  `UltraHandMoveSpeedFrontBack` 7.2 (`…a218`), `UltraHandMoveSpeedGyroV` 12 (`…a21c`), `UltraHandMoveSpeedGyroH` 1.2
  (`…a220`), `UltraHandMoveStickInputMul{X,Y}` 1, 1. Units are not in the table; m/s for the linear ones is an inference.
  Push/pull is a held button that moves the build steadily, not a jump per press.
- Hold range 1–20 m, 8.9 m up / 6.1 m down from the camera; the hand lets go past 28 m far, 6 m back, 16.9 up,
  14.1 down, and **warns first** at `UltraHandCancelNoticeRange` 4.5 m (+1 extra). **[RE]**/**[tk_build]**
- A held build keeps its level: looking up or down never tilts it. **[tk_build]**
- Letting go: the build drops where it is. Nothing documents it flying off; the hold point moves at the speeds above,
  so nothing builds up speed to fling. **[RE]** (inference from the move speeds)

## Rotating

- Hold R and press the D-pad: **45° a press**; up/down turns it vertically, left/right horizontally. ZL resets the
  rotation. **[web]** [SI](https://videogames.si.com/guides/zelda-tears-of-the-kingdom-ultrahand), [Sportskeeda](https://www.sportskeeda.com/esports/the-legend-zelda-tears-kingdom-guide-ultrahand-builds-tips-beginners)
- In play the turn is animated over a few frames, not a jump (the parameter table has rotation speeds such as
  `AfterRotateSpeedRad` and `EnableUltraHandSpRotAxis`; which one the hand uses was not traced). **[RE]** names only

## Gluing

- Bring the held thing close to another; a **glue-like substance** appears between them (the attach point looks like
  green glue), the target glows (orange/yellow), and A glues. **[web]** [Nintendo's guide](https://www.nintendo.com/jp/zelda/totk/guide/en/index.html), [SI](https://videogames.si.com/guides/zelda-tears-of-the-kingdom-ultrahand)
- Search length 3 m (`UltraHandBondConnectLength`); a face within 20° of flush is laid flush
  (`UltraHandAdjustNormalAngle`), a join within 10° of square is squared (`UltraHandAdjustAxisAngle`). **[RE]**
- The glue string's curve rate is 0.2 (`UltraHandStringEffectCurveRate`), its shot speed 27, delay 0.16 s. **[RE]**
- **There is no gluing to bare terrain.** No guide describes it; builds are fixed to the ground with stakes, which are
  parts made for that. ZL lays a held object flat to set it down. **[web]** [Automaton](https://automaton-media.com/en/news/20231120-23121/), [SI](https://videogames.si.com/guides/zelda-tears-of-the-kingdom-ultrahand). (This game's
  anchor-to-the-world glue is its own design: see the README's "Anchoring and the lift rule".)
- A build is at most 21 parts; bonds are pairwise. **[tk_build]** (blueprint format)
- Shake the held part to unglue it. **[web]** [Shacknews](https://shacknews.com/article/135470/how-to-detach-items-ultrahand-zelda-totk)

## Zonai devices

- **A device is switched on and off by hitting it** (a weapon strike); hitting it again turns it off. It runs on the
  Energy Cell, shows a battery gauge, and stops when the energy runs out. **[web]** [GameRant](https://gamerant.com/zelda-tears-of-the-kingdom-how-use-zonai-devices-activate-what-to-do-totk-tloz/), [GamePressure](https://www.gamepressure.com/the-legend-of-zelda-tears-of-the-kingdom/how-to-use-energy-cell/za10bd3)
- **Gluing does not switch a device on.** The tutorial raft is: glue the fan, then turn it on to sail. **[web]** [GameRant](https://gamerant.com/zelda-tears-of-the-kingdom-how-use-zonai-devices-activate-what-to-do-totk-tloz/)
- The Energy Cell drains slowly while devices run, faster with more of them, and refills over time; a Zonai Battery
  on the build is used before the cell. **[web]** [GameSpot](https://www.gamespot.com/articles/zelda-tears-of-the-kingdom-energy-cell-upgrade/1100-6514035/), [Zelda Wiki](https://zeldawiki.wiki/wiki/Batteries)
- **Steering stick:** glue it to a build, stand at it, and the left stick steers; it **switches every device of the
  build on at once** and moves nothing itself. Put it in the middle, where Link stands. **[web]** [Zelda Wiki](https://zeldawiki.wiki/wiki/Steering_Stick), [ProGameGuides](https://progameguides.com/zelda-tears-of-the-kingdom/how-to-steer-vehicles-in-zelda-tears-of-the-kingdom-totk/)
- A time bomb's blast switches other devices on. **[web]** [Game8](https://game8.co/games/Zelda-Tears-of-the-Kingdom/archives/412221)
- Each device pushes with an acceleration of its own mass; masses: stick 100, fan and rocket 300, cart 400, balloon
  600, wheel 700, spring 1000, hover stone 2500 kg. The wheel drives through constraints to the ground along its own
  axle. **[tk_build]**
- Link weighs 10 kg (contact mass ×0.1): he barely moves what he stands on. **[tk_build]**

## What was not settled

- How long a 45° turn takes, and how the held build follows the hold point (spring, speed cap, or both): the move
  speeds are known, the controller was not decompiled.
- How the camera keeps a big held build out of the way (no source found).
