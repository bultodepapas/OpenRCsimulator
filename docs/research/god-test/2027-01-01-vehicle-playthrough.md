# Vehicle playthrough on the Intel UHD 630, 1 January 2027

Status: in progress. This page is updated as findings arrive.

## Setup

| Item | Value |
| --- | --- |
| Game | commit `dea0572e7` (clean export) plus the GodTest changes described below |
| Machine | Primis test container: 6 CPU cores, 6 GB of memory, Intel UHD 630 |
| Display | 1920×1080 borderless, Compatibility renderer (OpenGL), the game's automatic graphics settings |
| Physics | native libraries built from this commit; all 22 flight-kernel parity checks passed on this machine |
| Engine | Godot 4.8 beta 2, the pinned build |

## Findings

### P1. Heron 110 N120 flies in slow motion

**Severity: high.** On the lake at Low detail, the glow-powered Heron runs at 15 FPS and 77 % of real speed. The gasoline and
electric versions run at 33 and 36 FPS with dips to 50 ms.

The cause is physics, not graphics. Floatplanes have no native physics, so they use the GDScript reference. Timed without a
display on the development machine, where the budget for one 240 Hz step is 4.17 ms:

| Version | Idle | 35 % power | Full power |
| --- | --- | --- | --- |
| N120 (glow) | **5.13 ms** | **5.53 ms** | **4.70 ms** |
| G30 (gasoline) | 3.65 ms | 3.25 ms | 2.88 ms |
| E6S (electric) | 2.90 ms | 3.60 ms | 2.83 ms |

The N120 cannot run in real time on that processor. Each slow frame then asks for more physics steps, up to the project limit of
12, and every frame becomes slow.

A script profile shows no single hot spot. The largest entries are the water hull (`physics/boat/model.gd:hull_loads`), the
propeller wash (`physics/slipstream.gd`) and the glow engine (`physics/glow/flight.gd`). Native floatplane support would remove
all three from GDScript.

Reproduce: `godtest run heron-taxi --vehicle heron-110-n120 --graphics automatic --scene-detail low`, then read `sim_wall` for
`floatplane_taxi` in `summary.json`. Evidence: `fleet-day/003` to `005`.

### P2. One-second freezes in the first flight of an electric airplane

**Severity: high for new players.** The first time the A-10 and the Impulso XL flew on this machine, the picture froze for 1.09 s
and 0.98 s within the first ten seconds of flight. On the A-10's second run the worst freeze was 131 ms, because the graphics
driver had stored its compiled shaders by then.

Evidence: `w-a10` (frames 1409 and 1751) and `fleet-day/002`. Cause under investigation.

### P3. MoonRunner tumbles for 14 seconds after a spin

**Severity: medium.** After four seconds of full rudder and elevator with the motor off, releasing every stick leaves the
MoonRunner rotating flat, at 80 to 175 degrees to the airflow, for 14.3 s and 135 m. The electric Stik recovers in 0.8 s and the
Turbo Lumber in 1.3 s from the same inputs. Full down elevator recovers the MoonRunner in 1.4 s. In a longer stunt sequence it hit
the ground from 208 m.

