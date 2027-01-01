# Typed Damage Design

Date: 2027-01-01. Size: small change.

## Intent
Every hit stays on the health bar as what caused it, instead of all becoming one red Injury.
Only falls are plain damage. A glance should tell the player what is hurting them and how to respond.

## Goals
- Every cause of damage names its type; the bar shows one section per type.
- Non-fall damage fades slowly, faster with the right remedy. Fall damage stays until dawn.

**Non-goals:** changing how hard anything hits, new hazards, damage numbers, changes to weather Frost/Scorch rates.
**Anti-goal:** lava, fire or the night flood becoming something to shrug off.

## Types and recovery

| Type | Causes | HP/s with remedy |
|---|---|---|
| fall | landings | never fades |
| burn | on fire, lava, brazier, steam leak, scalding water, explosions | 5 wet; 3 near ice/cold |
| frost | cryo vent | 5 near fire |
| flood | swimming in harmful night water | none |
| shock | lightning bolt and pulse, pylon, grate, spark box, charged body | 5 standing on rubber |
| poison | thorn vines | none |
| bruise | storm debris | none |

- Fading starts 3 s after the last hit of that type, at 1 HP/s; a remedy replaces that rate.
- Wet and near ice together: water's rate applies; they do not add up.
- All types and the weather meters add up; a full bar is still death. Dawn clears everything.

## Approaches
1. **One tally per type, kept by the player (chosen by Jeremy).** Each cause names its type; one table holds the rates.
   Easy to tune; every damage call needs a small edit.
2. **Each type a self-contained effect, like relics.** Room for special behaviour, but more to build and balance,
   and nothing asked for needs it.

Ruled out: reusing the weather Frost/Scorch meters. They empty in about 3 s.

## Design
- `Player.hurt(amount, type)`: the type is required, so no cause can silently fall back to plain damage.
- `Player.health` stays readable and settable, derived as 100 minus all tallies. Setting it directly counts as
  fall damage; setting it to full clears the tallies.
- Remedies reuse what exists: body wetness, the exposure fire and cold probes, and the surface underfoot.
  Probes run at most every 0.25 s, and only while a tally needs them.
- Fading does not emit `health_changed`, which would pulse the bar every frame; the HUD already refreshes at 20 Hz.
- Lava and cryo vents keep filling the weather meters as they do now, as well as their own type.

## Calls made by the builder (correct any of these)
- Heatwave Scorch stays separate from burn and keeps its rules. It gets a sun icon and a lighter amber, because burn takes
  its current flame and orange-red.
- Frost damage and weather Frost share one cyan section; each keeps its own recovery speed.
- Bloody Burn heals fall damage first, then the largest other type. It never heals flood, since nothing helps flood.
- Colours: fall red, burn orange-red, flood deep blue, shock yellow, poison purple, bruise slate.
- The red screen edge follows fall, poison and bruise; burn, frost, shock and flood use their existing edge tints.

## Testing
One focused check, run once at the end: each cause fills its own type, fade delay and rates, water beating ice on
burns, nothing speeding up flood, falls not fading, dawn clearing all. Re-run `verify_hazards_and_chemistry.gd`,
since it covers the hazards being edited.
