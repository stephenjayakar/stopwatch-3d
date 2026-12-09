# Stopwatch 3D

A native macOS stopwatch written in **Swift + Metal**, featuring a Wind Waker-inspired 3D ocean backdrop, a 25-minute Pomodoro progress bar, daily max record tracking, and a built-in Record Viewer & Editor.

## Features

- **Wind Waker 3D Metal Ocean**: Periodic 6-wave Gerstner ocean with cel-shaded cerulean swells, swirling Voronoi cellular foam webbing, whitecaps, drifting 3D cumulus clouds, distant Great Sea islands, ringed sun, and curled wind ribbons that rush faster while sailing.
- **25-Minute Pomodoro Bar**: Live bottom progress bar tracking 25-minute focus blocks per uninterrupted run (automatically resetting whenever paused), completed Pomodoro counters, remaining cycle time, and an optional completion chime.
- **Per-Day Max Record Tracking**: Automatically keeps the maximum recorded duration for each calendar day.
- **Smart Reset & Previous-Day Assignment**: Pressing `R` checks whether yesterday already has a record — if not (or if a session carried over from yesterday and beats it), it prompts you to assign the recorded time to **Yesterday** or **Today** (or discard) without polluting today's max, with one-click Undo.
- **Record Viewer & Editor**: View stats (days logged, all-time best, 7-day average, streak), inspect the last 14 days at a glance, and add, edit, move, or delete any day's record and note.

## Keyboard Shortcuts

| Key | Action |
| --- | --- |
| `Space` | Start / Pause stopwatch |
| `S` | Set stopwatch to a custom value (`1:30:00`, `25m`, `1h 15m`, etc.) |
| `R` | Reset timer (prompts yesterday assignment when needed) |
| `E` / `⌘L` | Open Daily Record Viewer & Editor |
| `Esc` | Dismiss active modal |

## Build & Run

```bash
# Run unit tests
make test

# Build and launch the .app bundle
make open

# Install to /Applications/Stopwatch 3D.app
make install
```

## Persistence

Data is stored locally in `~/Library/Application Support/Stopwatch 3D/`:
- `records.json` — daily max records and notes
- `state.json` — active/paused timer state across launches
