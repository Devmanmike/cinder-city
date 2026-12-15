# Cinder City

A Godot 4.3 prototype that mixes souls-like combat with a small open city you can drive around, and has online co-op.

**Play:** https://devmanmike.github.io/cinder-city/

## Features
- Stamina-based combat: light and heavy attacks, a dodge roll with i-frames, blocking with guard break, lock-on, and 4 healing flasks
- Enemies telegraph their attacks (the weapon glows red), and they have poise and can be staggered
- Cinder Fires are checkpoints. Resting heals you, refills your flasks, respawns enemies and lets you level up (Vigor, Endurance, Strength)
- When you die you drop your cash where you fell, and you can go back and pick it up
- Boss: Varga at the Foundry, with 2 phases (below 50% HP she gets faster and adds a shockwave and a charge)
- A city of 5x5 blocks with 7 drivable cars (arcade handling, handbrake drift, running enemies over), a compass and a minimap
- Jobs from the JOBS board in Ember Square: clear the Rat Nest, deliver a package, kill the Foundry boss
- Online co-op for up to 6 players: host a room, share the 4-letter code, and friends join through a Cloudflare Worker WebSocket relay

## Controls
| Action | Keyboard / Mouse | Gamepad |
|---|---|---|
| Move / Look | WASD / Mouse | Left stick / Right stick |
| Light attack | LMB or J | RB |
| Heavy attack | F or K | RT (also gas in a car) |
| Block | RMB or L | LB (LT brakes in a car) |
| Roll / Handbrake | Space | B |
| Sprint | Shift | A |
| Lock-on | Q / Tab / Middle mouse | R3 |
| Flask | R | X |
| Use (car, fire, job board) | E | Y |
| Level up at a fire | 1 / 2 / 3 | D-pad |
| Free the mouse | Esc | |

On touch screens you get a virtual stick on the left, drag on the right side to look, and on-screen buttons.

## Project layout
- `scripts/`: all game code. The world is built in code, starting from `main.gd`.
- `docs/`: the web export (single-threaded, GL Compatibility), served by GitHub Pages.
- `relay/`: the Cloudflare Worker and Durable Object room relay (`wrangler deploy`).
- `tools/`: Playwright test scripts.

## Build
```
godot --headless --path . --export-release "Web" docs/index.html
```
