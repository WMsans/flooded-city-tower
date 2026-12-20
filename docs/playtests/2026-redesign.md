# No-enemies redesign playtests (Dawn 1 to Dawn 6)

The `redesign` branch (`docs/superpowers/specs/2026-12-19-no-enemies-redesign-design.md`): no enemies, a harmful night
flood, constrained climbing, eight weather fronts with squalls, 38 relics, and a 1.5× world. Claude cannot play; the
runs are the creator's to fill in. Every number is live and tunable; write down what feels dull or unfair below.

## What to try by hand

**Stages 1–2: body rules**
- Climb a dry wall: you get ~7 m of grip (standard 4.5 m/s, sprint 6.5 m/s at 1.5× drain), then drop. Rest on a
  ledge for 0.25 s, refill in 1.5 s.
- Try the hands: you cannot siphon or spray while clinging. Try shedding on wet, oiled, frosted, smooth
  (Concrete/Steel/Ice/Glass/Sludge) and overhanging faces.
- Fall 5 m (free), 10 m and 15 m onto Foam, Timber, Glass and Concrete. Drop into deep daytime water from height:
  free. At night the same water hurts 14 HP/s.
- Stand on Rubber: walking is normal; landing takes no fall damage and bounces you at 0.8 of landing speed; press
  jump on it to launch 6–8 m. Stand on Charged Rubber and jump: 14–18 m along the pad normal.
- Let the night water take your raft: Foam is gone in ~25 s, Timber ~75 s, Rubber takes about four times as long but
  still does not survive the night; Sea-Ice melts in ~10 s (~5 s in Surge). Try a 120 m³ raft at the size cap.

**Stage 3: tank and sprayer**
- Fill a tank with one material, then siphon a different one: the full tank displaces proportionally, never wraps,
  and carries no state decay.
- Fire a low tank (1 unit) and check the shot is still full size. Try the soft caps with wide relics later.
- Try the close-range pulse, and spray-to-build stairs and shelves with foam, timber and water.

**Stage 4: chemistry**
- Oil a roof or wall and run Downpour on it: it stays dry. Light it with Fire (0.4 s sizzle) or a Charge spark
  (instant): it detonates and launches you ~18–25 m; frost-gel it first and it does not go off.
- Make a Steam Geyser with Water + Fire: it lifts you 12–16 m with 0 damage and soaks you and the walls.
- Charge Rubber with a charged shot, charged neighbour or lightning and jump; magnet-pull steel fragments, a
  steel-ballasted raft and a dropped relic from ~9 m.
- Sprinkle Frost on open sea for a stepping-stone crust; spray Oil on water for a slick; shoot Fire at water for a
  geyser.
- Check Glass sinks (2500) and Timber floats (650) in a raft.

**Stage 5: weather**
- Read the midday horizon (`FrontSky`): tonight's front(s) and heading show from Day 2 onward. Watch the 2 s
  telegraph before lightning, the debris shadows before impacts, wind streaks before gusts, white vs. dark-red
  steam, and the exposure vignettes.
- Try each primary front at low and high altitude: Cold Snap (fire within 6 m clears cold), Heatwave (keep moving,
  wet footing), Storm Debris (H3 roof patches, H5 holds), Cyclone (leeward wall occludes), Surge (1.5× rise,
  scalding steam in low roofed hollows at 18 HP/s base), Thunderstorm (rubber canopy, steel rod, wet floor shock).
- Try Fog: sight closes to ~8–15 m at height; firelight and crackles cut through. Try Downpour on wet vs. oiled
  walls. Verify only how hard fronts hit scales with height, not how often; Harmful Night Water, burning, fall and
  explosions do not scale.
- Check the seeded 5-night schedule: night 1 clear, no primary repeats, clashes forbidden, night 5 pairs fronts.
- Try a full night on a raft: storm chop rolls it while erosion ramps ×1 to ×4.

**Stage 6: world**
- Sail the start bay and look for Rubber fenders and unlit oil pools/fuel drums on the POIs. Check landmarks stop
  when the flood covers them, and some relic spots sit on thin supports you can undermine to drop them.
- Explore Floating Islands (135–195 m), Seawall crowns, Glass panes and the Beacon Spire at the 1.5× scale.

**Stage 7: relics**
- Collect relics across tiers: wisps show tier colour, look-at shows Title + blurb, HUD relic row uses tier colours.
- Stack the extreme cases: 15× Deep Tank, 10× Scatter + 10× Echo, 20× Wide Bore. Check the tank never wraps, pulls
  stay at most 18 projectiles, radii respect the soft caps, nothing errors.
- Try the new hooks: `on_bounce`, `on_air_tick`, `on_land` (rubber/charged jumps, airborne, landing).

**Restarts and the full run**
- Press R or hit the end screen at any phase: the new run is clean (no charged rubber, built cells, exposure,
  squall state, erosion clocks, fog sight or surge rise from the old one).
- Play one run from Dawn 1 to Dawn 6 (or death) solo: strict permadeath, no passive regen, full heal at Dawn, one
  end screen at the first death.

## Runs

| Date | Seed | Night reached | What was dull | What was unfair | Notes |
|---|---|---|---|---|---|
| | | | | | |
| | | | | | |
| | | | | | |
