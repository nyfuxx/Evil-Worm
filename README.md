# Evil Worm — Garry's Mod Addon

**Steam Workshop:** [https://steamcommunity.com](https://steamcommunity.com)

A procedural horror worm entity for **Garry's Mod** built on **Evil API** (`Syhgma's Evil Entities`). It uses a custom multi-segment chain physics solver, procedural skin generation, and adaptive hunting AI.

---

## Features / Características

* **Adaptive Hunting AI (`sv_feel.lua`):** Tracks players and NPCs using sight, footstep noise, scent, and breadcrumb trails. Learns player habits per map (hiding spots, escape routes, armed threats) to ambush, dodge, or flank.
* **Ambush & Constriction:** Bites prey, drags them toward dark, roofed, and enclosed spaces, coils around them to crush and swallow them, and grows longer and thicker with each meal.
* **Swallow Alive (optional):** Turn on `Swallows prey alive` (`evil_worm_swallow_alive 1`) and the worm opens a leech mouth with 3D fangs (you watch yourself from outside the whole time), chews the body for a few seconds while pulling it in, then digests it alive inside over the digestion time. Players mash jump to break free while being chewed or from inside. Killing the worm frees anyone still alive.
* **Egg-Laying Lifecycle (`sv_eggs.lua`):** After digesting prey, the worm searches for secluded, unwatched corners or sheltered spots to lay eggs that hatch into new worms.
* **Procedural Skin System (`skin.lua`):** Generates dynamic 512x512 segmented textures on the client with **6 selectable visual styles** (Pink, Dark Crawler, Pale Parasite, Raw Flesh, Abyssal, and Rotting).
* **Custom Chain Physics (`sv_chain.lua`):** Supports wall and ceiling climbing, swimming, squeezing through tight spaces, self-collision avoidance, and Physgun grabbing/freezing for admins.
* **Included Entities:**
  * `Evil Worm` — Spawns the worm directly where you aim.
  * `Evil Worm (somewhere)` — Spawns the worm hidden out of sight somewhere on the map.

---

## Console Commands & ConVars / Comandos de Consola

### Client / Cliente
* `evil_worm_cl_look <1-6>` — Changes the worm's procedural skin style (`1` pink, `2` dark, `3` pale parasite, `4` raw flesh, `5` abyssal, `6` rotting).

### Admin / Servidor
* `evil_worm_lay` — Forces all active worms to become ready to lay an egg.
* `evil_worm_smart` — Sets the worm's learned AI level against current players to 100%.
* `evil_worm_forget` — Clears the stored AI memory for the current map.
* `evil_worm_debug_eggs <0/1>` — Toggles debug overlays and console reports for egg-laying spot checks (requires `developer 1` on client).

---

## Requirements / Requisitos
* **Garry's Mod**
* **Evil API** (required for grip, stomach, presence, and hitbox systems).

## Sounds

The worm uses the same Half-Life 2 sounds as Evil Snake, including its slither loops.
