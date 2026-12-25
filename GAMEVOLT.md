# GAMEVOLT.md — Project Specification & Development Guide

> **This document is the single source of truth for the GameVolt.io project.**
> Any AI assistant (Claude Code, Claude Chat, etc.) should read this file before making changes to the project. If you are Claude, follow the conventions and patterns described here.

---

## Project Overview

**GameVolt.io** is a curated HTML5 game portal featuring original games built by Martin (SmartProc Consulting AB). The rebrand from the previous domain is complete; the old domain was let expire in 2026-09.

**Martin's role:** Creative director, game designer, solo developer. Uses AI (Claude) for implementation. Has a full-time procurement job, so development time is limited — efficiency matters.

**Core principle:** "Play free. Log in for more." All games work without an account. Logged-in users get cloud saves, leaderboards, achievements, and a profile.

---

## Tech Stack

| Layer | Technology | Notes |
|---|---|---|
| Frontend / Hosting | GitHub Pages | Free, deploy via git push |
| Domain | GameVolt.io | Currently at One.com, may transfer to Cloudflare |
| Auth & Database | Supabase (free tier) | PostgreSQL, Auth, auto-generated API |
| Games | Vanilla JS / ES6 / Phaser 3 | Single-file HTML games |
| Game engine | Phaser 3 (some games), vanilla Canvas (others) | No build step, no bundler |
| Deployment | Git push → GitHub Pages | Automatic |
| Previous domain | expired 2026-09 | Rebrand complete; no redirect, don't link to it |

---

## Code Conventions

When writing code for this project, follow these rules:

- **Vanilla JS / ES6** — No TypeScript, no React, no build tools
- **Single-file games** — Each game is one self-contained HTML file (HTML + CSS + JS)
- **No npm/bundler in games** — Games must run as-is in a browser, no build step
- **Supabase via CDN** — Load Supabase client from CDN, not npm
- **English in code** — Variable names, comments, and function names in English
- **Swedish OK in UI** — Game UI text can be English (preferred for portal submissions)
- **localStorage as fallback** — Always works without network/auth
- **Graceful degradation** — Everything must work without the GameVolt SDK loaded
- **Mobile-first** — All games must work on touch devices

---

## Game Catalog

**Canonical game count: 31 live portal games.** The table below has 32 numbered
rows, but row #7 (Flappy Bird) is the hidden 404-page easter egg — NOT a portal
game. So the count shown on the site (homepage hero stat + "All Games" pill,
about-page copy) = catalog rows − Flappy Bird = **31**. Cross-check: 31
`.game-card` entries on the homepage, 31 `.game-item` entries in the about
lineup. When you add a game, bump all of these together.

> Adding the game to the about page's *footer* link column is not the same as
> adding it to the `.game-list` lineup. Short Circuit shipped in the footer only,
> leaving the page claiming 23 games above a list of 22. Count `.game-item`, not
> the footer links.

Status legend: ✅ = init + leaderboard + achievements + registerMigration, ⚠️ = partial, ❌ = not yet.
Last verified by auditing the code on 2026-07-09.

| # | Game | Status | SDK |
|---|---|---|---|
| 1 | Breakout | ✅ Live | ✅ Full |
| 2 | TapRush | ✅ Live | ✅ Full (31 trophies, added 2026-04-17) |
| 3 | BlockStorm (Tetris) | ✅ Live | ✅ Full |
| 4 | Solitaire Collection | ✅ Live | ✅ Full (leaderboard migrated Firebase → Supabase SDK 2026-07-24; game id `solitaire`, mode per variant) |
| 5 | Snake Neo (3 modes) | ✅ Live | ✅ Full (31 trophies + leaderboard, added 2026-07-09) |
| 6 | Connect 4 | ✅ Live | ✅ Full |
| 7 | Flappy Bird (404 page) | ✅ Live | ❌ Not yet (not planned) |
| 8 | HoverDash | ✅ Live | ✅ Full (pilot) |
| 9 | Axeluga | ✅ Live | ✅ Full |
| 10 | Gravity Well | ✅ Live | ✅ Full |
| 11 | Sudoku | ✅ Live | ✅ Full |
| 12 | Manga Match | ✅ Live | ✅ Full (registerMigration added 2026-04-17) |
| 13 | Golden Glyphs | ✅ Live | ✅ Full |
| 14 | One Stroke | ✅ Live | ✅ Full |
| 15 | Minesweeper | ✅ Live | ✅ Full (31 trophies, added 2026-05-15) |
| 16 | Asteroid Storm | ✅ Live | ✅ Full |
| 17 | Type or Die | ✅ Live | ⚠️ init + achievements + migration via SDK; leaderboard via its own Supabase edge function (`tod-submit-run`, server-validated) — intentional, not the SDK path |
| 18 | Chain Reaction | ✅ Live | ✅ Full |
| 19 | Livewire | ✅ Live | ✅ Full (endless leaderboard added 2026-07-09) |
| 20 | Vector Hexagon | ✅ Live | ✅ Full (two-tab climb/endless leaderboards) |
| 21 | Gridburn | ✅ Live | ✅ Full (31 trophies, solo leaderboard, online lockstep multiplayer) |
| 22 | Spinburn | ✅ Live | ✅ Full (31 trophies, career-points leaderboard, online mirror-per-client multiplayer) |
| 23 | Manny the Mole | ✅ Live | ✅ Full (31 trophies synced via cabinet↔SDK, two leaderboards 'score' + 'daily-streak', registerMigration; platinum is 'Twelve Golds' rather than an unlock-all meta trophy — deliberate, the game shipped with exactly 31; added 2026-08-14) |
| 24 | Short Circuit | ✅ Live | ✅ Full (31 trophies, 'daily-streak' leaderboard; circuit-lock puzzle from Manny the Mole built out into its own game with a 24-lock campaign, Daily Lock and live 1v1 duels; added 2026-08-19) |

| 25 | INK | ✅ Live | ✅ Full (optional SDK, 31 trophies, migration; game and trophy definitions registered in Supabase 2026-09-06, free and daily-streak boards verified). Imported from `martingrahn-cmd/Black` on 2026-09-06. |
| 26 | Slipstream Vector | ✅ Live | ✅ Full (flagship anti-gravity racer, 31 trophies, `sql/slipstream-vector-achievements.sql`). Row added 2026-10-12; the game was live but missing from this table. |
| 27 | Chrome Circuit | ✅ Live | ⚠️ init + 31 trophies + registerMigration + cloud backfill; no leaderboard (races rank by place, time trials by medal). Synced from `martingrahn-cmd/chrome-circuit` by `sync-chrome-circuit.yml` — see "Chrome Circuit" below. Trophy SQL in `sql/chrome-circuit-achievements.sql`, to run in Supabase. Added 2026-10-12. |
| 28 | Mini Mayhem | ✅ Live | ✅ Full (31 trophies, four world-run leaderboards ranked by strokes then time, registerMigration + cloud backfill; online multiplayer up to 4 via Supabase Realtime). Synced from `martingrahn-cmd/minigolf-3d` by `sync-mini-mayhem.yml` — see "Mini Mayhem" below. Trophy SQL in `sql/mini-mayhem-achievements.sql`. Added 2026-10-22. |
| 29 | LCD Classics | ✅ Live | ✅ Full (three Game & Watch-style handhelds in one game: Dock Drop, Crush Yard, Girder Jack; 31 shared trophies with backfill + registerMigration; six leaderboard modes `{dockdrop,crushyard,girderjack}-{a,b}`; keyboard, gamepad and touch. Menu music `lcd-classics/menu.ogg` (Opus) + `menu.m4a` (AAC fallback) — kontinuum, Free Synthwave Music Pack, royalty free. Trophy SQL in `sql/lcd-classics-achievements.sql`. Added 2026-11-08.) |
| 30 | Color Gate | ✅ Live | ✅ Full (one-tap Color Switch-style arcade: 8-segment rings/bars/crosses, five background zones, lives + checkpoints, combos; 31 trophies with backfill + registerMigration; one `default` leaderboard that packs stars and run time into one INT — `stars * 100000 + (99999 - tenths)`, decoded in `js/gv-leaderboard-config.js`. Trophy SQL in `sql/color-gate-achievements.sql`. Added 2026-11-24.) |
| 31 | Cube Snake | ✅ Live | ✅ Full (3D snake on a cube: 48 levels in six worlds, Endless, Daily Challenge, online versus over Supabase Realtime room codes; 31 trophies + registerMigration; leaderboards `default` = Endless gems and `daily-YYYY-MM-DD` = that UTC day's Daily Challenge). Source lives in `../snake_2` and is built into `cube-snake/index.html` by `snake_2/tools/build-gamevolt.py` — don't edit the built file by hand. Added 2026-12-15. |
| 32 | Växelkung | ✅ Live | ⚠️ Fully wired, waiting for its database rows: run `sql/vaxelkung-achievements.sql` in the Supabase SQL editor. The game asks `achievements.getAll()` at start and stays local-only (no scores, saves or trophies sent, no sync warnings) until those definitions exist; after that it turns the cloud on by itself and migrates local progress, with no code change. Comic-book drag racer: ten worlds, 74 races, 18 cars, missions, test drive, English/Swedish picker, 31 trophies, one `default` leaderboard = best 400 m time trial as `100000 - ms`, decoded in `js/gv-leaderboard-config.js`. Added 2026-12-25. |

**Remaining work:** none for database registration — INK and its 31 trophies were registered on 2026-09-06. The Solitaire leaderboard is on the Supabase SDK
path (migrated 2026-07-24); every game leaderboard is on Supabase.

---

## Experimental demos

`/demos/` is a deliberately low-profile section for playable experiments and
works in progress that should not appear in the regular game catalog. The first
entry is `/demos/new-dollarton/`, the presentation page for the SimBuild city
builder experiment.

The playable build lives at `/simbuild/` and is replaced in full by
`.github/workflows/sync-simbuild.yml` whenever the external SimBuild repository
changes. Keep all editorial pages and permanent media outside that directory.
Use `/simbuild/?mode=demo` for the populated Lindham demo city and
`/simbuild/?mode=play` for an empty map.

## Chrome Circuit (synced from its own repository)

Chrome Circuit is developed in `martingrahn-cmd/chrome-circuit` and deployed there to
GitHub Pages. `/chrome-circuit/` here is a published copy that
`.github/workflows/sync-chrome-circuit.yml` replaces whenever the game's `main` branch
moves (it checks twice an hour, and can be run by hand). The workflow runs
`scripts/publish-chrome-circuit.py`, which copies the game's runtime files and its
`preview.mp4`, swaps the game's own head for GameVolt's (`scripts/chrome-circuit/head.html`:
analytics, title, canonical, Open Graph, JSON-LD and the SDK) and adds the `#seo-content`
block (`scripts/chrome-circuit/seo-content.html`). **Edit those templates, never the
published copy** — the next sync overwrites it. The script stamps the build into the
game's `sw.js` and `version.json`, so its offline cache and update chip work here too.

The game loads the SDK only on gamevolt.io, calls `init('chrome-circuit')`, registers a
migration for its trophies and stats, and back-fills cloud trophies on sign-in. Its 31
trophy definitions are generated from the game's own list into
`sql/chrome-circuit-achievements.sql`; run that once in the Supabase SQL editor.

## Mini Mayhem (synced from its own repository)

Mini Mayhem is developed in `martingrahn-cmd/minigolf-3d` (a Vite + Three.js game,
not single-file) and deployed there to GitHub Pages. `/mini-mayhem/` here is a
published copy that `.github/workflows/sync-mini-mayhem.yml` replaces whenever the
game's `main` branch moves (it checks twice an hour, and can be run by hand). The
workflow builds the game (`npm ci`, `npm test`, `npm run build`) and runs
`scripts/publish-mini-mayhem.py`, which:

- copies the build as it is; it uses relative paths, so it runs under `/mini-mayhem/`;
- copies the game's `promo/preview.mp4`;
- swaps the game's own title and description for GameVolt's head
  (`scripts/mini-mayhem/head.html`: analytics, title, canonical, Open Graph, JSON-LD
  and the SDK) and adds the `#seo-content` block (`scripts/mini-mayhem/seo-content.html`).

**Edit those templates, never the published copy** — the next sync overwrites it.
The game keeps its own `version.json` for its update chip; `source.json` records the
commit the copy was built from.

The game finds the SDK on the page, calls `init('mini-mayhem')`, registers a migration
for its trophies, stats and best rounds, and back-fills cloud trophies on sign-in. It
posts `game_start`, `game_over` (per hole) and `high_score` (a new best world run) to
the player.

Its leaderboards are one per world, modes `clockwork-run`, `forest-run`, `moon-run` and
`halloween-run`. A round is the world played in a row: the fewest strokes wins and the
faster time breaks a tie, stored as `(1000 − strokes) · 100000 + (99999 − tenths of a
second)`. The portal shows `clockwork-run`; the game's own board has a tab per world.

Its online multiplayer (up to four players) runs on GameVolt's Supabase project over
Realtime broadcast and presence, with the public anon key in the game.

The game generates its own GameVolt files (`scripts/gamevolt-export.mjs` there):
- the 31 trophy definitions, kept here as `sql/mini-mayhem-achievements.sql`;
- the `TROPHY_CATALOG` entry;
- the leaderboard format.

Run the SQL once in the Supabase SQL editor; scores need the `games` row.

The homepage "Just added" banner shows the Halloween art
(`mini-mayhem-hero-halloween.webp`) until Halloween; after that it swaps to
`mini-mayhem-hero.webp`.

## Big Picture controller library

`/big-picture/` is the controller collection, linked from the homepage navigation
and category pills. Its catalog in `big-picture/app.js` includes the nine games
with Gamepad API handlers: Slipstream Vector, Chrome Circuit, HoverDash, Axeluga,
Snake Neo, BlockStorm, Asteroid Storm, Gridburn and Manny the Mole. Keep this list aligned with actual game support;
controller gameplay does not guarantee every in-game menu works without a mouse.

The library supports keyboard, touch and standard-mapped gamepads. It embeds
the existing `/play/` player with `big-picture=1` and `from=big_picture`, preserving
the usual SDK and gameplay attribution. The outer shell owns fullscreen and unloads
the player on return. Hold View / Share for one second to return using a controller.
Holding Menu / Options for 1.5 seconds is the fallback for pads without View / Share;
View + Menu / Share + Options returns faster. The shell polls the controller outside
the nested game iframe, so return works regardless of the game's own menus or focus.
X / Square opens a simplified Big Picture profile. It reuses the site's active SDK
session and shows the player's avatar, trophy progress and best scores for controller
games; D-pad scrolls and B / Circle returns to the library. Logged-out players see a
guest state explaining that they can sign in on the standard site before entering
Big Picture. In the library, D-pad Up moves focus from the game row to Profile;
Left / Right then moves through the top menu, Down returns to the selected game and
A / Cross activates the focused item.
On the guest profile, Down moves from Back to Sign in and A / Cross opens the SDK
login dialog with QR sign-in focused first. Up / Down moves through the dialog controls,
A / Cross activates a control and B / Circle closes the dialog. Email and verification
code entry still require a physical or operating-system keyboard.
Tests: `node --test big-picture/*.test.js`.

The homepage loads `js/gv-big-picture-prompt.js`. When it detects a connected,
standard-mapped gamepad, it reveals the Big Picture invitation below the header.
A / Cross opens Big Picture and B / Circle dismisses the invitation for seven days.
The first sampled button state is treated as already held, preventing the button used
to wake or connect a controller from launching Big Picture by accident.
Tests: `node --test js/gv-big-picture-prompt.test.js`.

### QR device sign-in

The standard SDK login modal and Big Picture both offer QR sign-in. The TV calls
the `device-auth` Edge Function to create a five-minute request. Its QR URL contains
the request id and a strong approval token, while a separate polling token remains
only in the TV's memory. `/auth/device/` verifies the request on the phone, displays
the server-provided six-digit comparison code and requires an authenticated user to
press **Approve this screen**. The Edge Function then creates a short-lived Supabase
email token hash; the TV retrieves it with its polling token and calls `verifyOtp` to
establish the local session. Access and refresh tokens are never placed in the QR or
the device-auth table.

Before release, apply `sql/device-auth.sql`, then deploy the function with
`supabase functions deploy device-auth`. `supabase/config.toml` deliberately sets
`verify_jwt = false` because request creation and TV polling start anonymously; the
approval action separately validates the phone's bearer token with `getUser()`.
The QR renderer is the vendored MIT-licensed qrcode.js in `js/qrcode.min.js`.
Tests: `node --test js/gv-device-auth.test.js`.

## GameVolt SDK

The SDK is a lightweight JavaScript library that every game on GameVolt.io includes. It handles auth, cloud saves, leaderboards, and achievements.

### Critical Design Rule: Optional by default

The SDK must NEVER be required for a game to function. Games are also submitted to Poki, CrazyGames, and other portals where the SDK does not exist. Therefore:

```javascript
// ✅ CORRECT — Always check if SDK exists
function onGameOver(score) {
  showGameOverScreen(score);
  
  if (window.GameVolt) {
    GameVolt.leaderboard.submit(score);
    GameVolt.save.set({ highscore: score });
    if (score > 10000) GameVolt.achievements.unlock('speed-demon');
  }
}

// ❌ WRONG — Never assume SDK is loaded
function onGameOver(score) {
  GameVolt.leaderboard.submit(score);  // Crashes on Poki/CrazyGames
}
```

### How different platforms work — ONE codebase

```
GameVolt.io     →  loads gamevolt-sdk.js  →  cloud saves, leaderboards, achievements
Poki            →  loads poki-sdk.js      →  Poki monetization (if accepted)
CrazyGames      →  loads crazygames-sdk.js →  CrazyGames monetization (if accepted)
Standalone      →  no SDK loaded          →  localStorage only, still fully playable
```

Each platform gets its own index.html that includes different scripts. The game code itself is identical.

### SDK API Reference

#### Phase 1 — Auth & Cloud Save

```javascript
// Initialize — call once on game load
GameVolt.init('hoverdash');  // Game ID (slug)

// Auth
GameVolt.auth.login()              // Opens login modal
GameVolt.auth.logout()
GameVolt.auth.getUser()            // Returns { id, username, avatar_url } or null
GameVolt.auth.onStateChange(fn)    // Callback when login state changes

// Cloud Save (auto-fallback to localStorage for guests)
await GameVolt.save.set(data)      // { synced, savedLocally, error } for the current game
await GameVolt.save.get()          // Load save for current game
await GameVolt.save.migrate()      // Migrate localStorage → cloud (on first login)
```

#### Phase 2 — Leaderboards

```javascript
// Submit score (guest score waits for login during the session)
GameVolt.leaderboard.submit(score, { mode: 'default' })

// Get leaderboard
await GameVolt.leaderboard.get({ 
  mode: 'default',        // game mode
  period: 'weekly',       // 'weekly' | 'alltime'
  limit: 50 
})

// Get current user's rank
await GameVolt.leaderboard.getRank({ mode: 'default' })
```

> **Score direction — read before adding a time-based board.** `get_leaderboard`
> always ranks `score DESC`, i.e. **higher is better**. For a game where *lower
> is better* (a clear time, fewest moves), submitting the raw value silently puts
> the WORST run on top. Store it inverted instead — `score = 100000 - seconds` —
> and decode it for display with `format`. Sudoku and Minesweeper both do this.
> Higher-is-better values (points, survival time, count solved) are submitted
> as-is. Changing an existing board's encoding needs a fresh `mode` name
> (e.g. `easy-v2`), otherwise old and new rows are ranked on different scales.

**Standardized board UI:** every game shows its leaderboard through
`GameVolt.ui.leaderboard({...})` — one shared component (rank + avatar face +
name + score, own-row highlight, sign-in prompt, tabs, states). Pass `container`
to mount it inline in the game's own panel, omit it for the standard modal. Only
supply data + accent; never re-implement rows. See the SDK for the full options.

#### Phase 3 — Achievements & Daily Challenges

```javascript
// Unlock achievement (stored locally for guests, synced on login)
GameVolt.achievements.unlock('hoverdash-wave-10')

// Get all achievements for current game
await GameVolt.achievements.getAll()

// Get all achievements across all games (for profile)
await GameVolt.achievements.getProfile()

// Play streak — consecutive days the player played anything, on any game
await GameVolt.streak.record()         // count today; safe to call repeatedly
await GameVolt.streak.get()            // { current: 5, longest: 12, lastDay: '2026-07-28' }
```

`record()` is called for you from `js/gv-ga4.js` at the moment real play begins,
so a game does not need to call it — that is the one place on the site that knows
play started rather than a page loading, for all 21 games. Days are UTC, matching
Golden Glyphs; Short Circuit and Livewire use local calendar days for their own
daily puzzles. Guests get the same behaviour from localStorage. A chain
whose last day is older than yesterday reports 0 while the stored `longest`
survives. Server side: `sql/streaks.sql`.

> **Not built yet:** there is no `GameVolt.daily` module. Five games
> (golden-glyphs, manga-match3, livewire, minesweeper, one-stroke) each run their
> own daily in localStorage, and the `daily_challenges` / `daily_completions`
> tables in the schema have never been written to. Note that `daily_challenges`
> is keyed `date PRIMARY KEY` — one challenge per day for the whole site — which
> does not fit five games each having their own; that table needs redesigning
> before it is used.

#### Phase 4 — Ratings & Ads

```javascript
GameVolt.rating.submit(4)              // 1-5 stars
GameVolt.favorites.toggle()            // Add/remove from favorites
GameVolt.ads.showRewarded(callback)    // Optional rewarded video ad
```

### Behavior: Guest vs Logged-in

| SDK Method | Guest (no account) | Logged in |
|---|---|---|
| `save.set()` | localStorage | Account-scoped local backup + durable outbox → Supabase |
| `save.get()` | localStorage | Pending local save first, then Supabase; account backup on read failure |
| `leaderboard.submit()` | Pending score + sign-in prompt | Durable outbox → global board |
| `achievements.unlock()` | Stored in localStorage | Saved to Supabase |
| `auth.login()` | Opens login modal | No-op |

When a guest creates an account, `save.migrate()` copies localStorage data to the cloud.

SDK `2026.09.06-1`: signed-in saves, scores, trophies and favorite changes are
queued under the owning account. `save.set`, `leaderboard.submit` and
`achievements.unlock` resolve `{ synced, savedLocally, error }` rather than
throwing into games that do not await the SDK. A visible Retry notice explains
pending sync; failed writes retry on reconnect, focus, login and every 60 seconds
while pending. `GameVolt.sync.status()` reads status; `.retry()` flushes the queue.
A failed trophy is not marked cloud-confirmed. Favorite toggles return `null` if
the initial read fails, so the UI keeps its previous state. Storage quota errors
explicitly tell the player to keep the page open.

`sql/score-submission-id.sql` adds a nullable UUID and unique index to scores.
**Applied and verified in production 2026-09-06, before SDK deployment.** Each
normal score run retains its UUID across retries, using INSERT ON CONFLICT DO
NOTHING. Existing SDK clients keep working without the new field. Never drop
this column while the new SDK is in use.

Profile definitions include all 27 trophy games; additions must also update the profile
catalog. `js/gv-reliability.test.js` compares INK/Gridburn/Spinburn IDs to SQL and
checks the catalog size. Primary portal leaderboard modes and score formatting
live in `js/gv-leaderboard-config.js`; update it when a game's scoring changes.
INK migration transfers parsed guest stats and trophies; this is not a complete
cross-device checkpoint restore system.

---

## Achievement System

Each game defines its own achievements. There are also global GameVolt achievements.

### Standard tier structure (per game)

Every game follows the same tier system with **31 achievements**:

| Tier | Count | Color | Difficulty | Examples |
|------|-------|-------|------------|----------|
| Bronze | 15 | 🥉 | Natural gameplay, beginner goals | "Play your first game", "Score 1,000 points" |
| Silver | 10 | 🥈 | Requires skill/dedication | "Clear 50 levels", "Win 10 games in a row" |
| Gold | 5 | 🥇 | Hard, hardcore players only | "Perfect score on a level", "Beat the game on hard" |
| Platinum | 1 | 💎 | Unlock all 30 other achievements | Always: "{Game} Master" |

**Design guidelines:**
- Bronze should unlock through normal play — players get a few per session
- Silver requires intentional effort — most players earn some over time
- Gold is aspirational — only dedicated players get these
- Platinum is the completionist reward — automatically unlocks when all others are done
- Achievement IDs follow: `{game-slug}-{achievement-id}` (e.g. `breakout-first-clear`)

### Defining achievements for a game

When adding achievements to a game, define them in the game's section of the database:

```javascript
// These are registered in Supabase, not in game code
// Game code only calls: GameVolt.achievements.unlock('achievement-id')

// Achievement definition format:
// {game}-{id}    "Name"    Description    tier: bronze|silver|gold|platinum
```

### In-game achievement toast

Each game keeps its own visual toast notification. The existing toast system (like in Connect 4 and HoverDash) stays — the SDK just handles persistence. The toast should show the tier color/icon to make bronze/silver/gold feel different.

### Profile display structure

```
🏆 Player Profile — 42/248 achievements (17%)
│
├── 🏎️ HoverDash — 18/31
│   ├── 💎 Platinum: 0/1
│   ├── 🥇 Gold: 2/5
│   ├── 🥈 Silver: 6/10
│   └── 🥉 Bronze: 10/15
│
├── 🧱 Breakout — 12/31
│   ├── 💎 Platinum: 0/1
│   ├── 🥇 Gold: 0/5
│   ├── 🥈 Silver: 3/10
│   └── 🥉 Bronze: 9/15
│
├── 🌐 GameVolt Global — 5/31
│   └── ...
│
└── 📊 Total: 42/248 (17%)
    🥉 34 Bronze  🥈 6 Silver  🥇 2 Gold  💎 0 Platinum
```

---

## Database Schema (Supabase / PostgreSQL)

Run this SQL in Supabase SQL Editor to set up the database:

```sql
-- Users (extends Supabase auth.users)
CREATE TABLE profiles (
    id UUID REFERENCES auth.users PRIMARY KEY,
    username TEXT UNIQUE NOT NULL,
    avatar_url TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    last_seen TIMESTAMPTZ DEFAULT NOW(),
    current_streak INT DEFAULT 0,
    longest_streak INT DEFAULT 0,
    last_play_date DATE,              -- added by sql/streaks.sql
    total_play_time_seconds INT DEFAULT 0
);

-- Games registry
CREATE TABLE games (
    id TEXT PRIMARY KEY,
    title TEXT NOT NULL,
    description TEXT,
    thumbnail_url TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    play_count INT DEFAULT 0
);

-- Cloud saves
CREATE TABLE saves (
    user_id UUID REFERENCES profiles(id),
    game_id TEXT REFERENCES games(id),
    save_data JSONB NOT NULL,
    updated_at TIMESTAMPTZ DEFAULT NOW(),
    PRIMARY KEY (user_id, game_id)
);

-- Highscores
CREATE TABLE scores (
    id SERIAL PRIMARY KEY,
    client_submission_id UUID UNIQUE,
    user_id UUID REFERENCES profiles(id),
    game_id TEXT REFERENCES games(id),
    mode TEXT DEFAULT 'default',
    score INT NOT NULL,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Achievement definitions
CREATE TABLE achievement_defs (
    id TEXT PRIMARY KEY,
    game_id TEXT REFERENCES games(id),  -- NULL for global achievements
    title TEXT NOT NULL,
    description TEXT,
    icon TEXT,
    sort_order INT DEFAULT 0
);

-- User achievements
CREATE TABLE user_achievements (
    user_id UUID REFERENCES profiles(id),
    achievement_id TEXT REFERENCES achievement_defs(id),
    unlocked_at TIMESTAMPTZ DEFAULT NOW(),
    PRIMARY KEY (user_id, achievement_id)
);

-- Daily challenges
CREATE TABLE daily_challenges (
    date DATE PRIMARY KEY,
    game_id TEXT REFERENCES games(id),
    challenge_type TEXT NOT NULL,
    target_value INT NOT NULL,
    description TEXT NOT NULL
);

-- Daily challenge completions
CREATE TABLE daily_completions (
    user_id UUID REFERENCES profiles(id),
    date DATE REFERENCES daily_challenges(date),
    completed_at TIMESTAMPTZ DEFAULT NOW(),
    PRIMARY KEY (user_id, date)
);

-- Game ratings
CREATE TABLE ratings (
    user_id UUID REFERENCES profiles(id),
    game_id TEXT REFERENCES games(id),
    rating INT CHECK (rating BETWEEN 1 AND 5),
    PRIMARY KEY (user_id, game_id)
);

-- Favorites
CREATE TABLE favorites (
    user_id UUID REFERENCES profiles(id),
    game_id TEXT REFERENCES games(id),
    created_at TIMESTAMPTZ DEFAULT NOW(),
    PRIMARY KEY (user_id, game_id)
);

-- Indexes
CREATE INDEX idx_scores_game_mode ON scores(game_id, mode, score DESC);
CREATE INDEX idx_scores_user ON scores(user_id);
CREATE INDEX idx_achievements_user ON user_achievements(user_id);
```

### Writing a SECURITY DEFINER function

Adding `GRANT EXECUTE ... TO authenticated` does **not** keep `anon` out. Two
independent defaults hand it access, and revoking one leaves the other:

- PostgreSQL grants `EXECUTE` on every new function to `PUBLIC`
- Supabase additionally runs `ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT
  EXECUTE ON FUNCTIONS TO anon, authenticated, service_role`, which writes
  `anon` into the ACL **by name**

So a signed-in-only function needs the revoke first, naming both:

```sql
REVOKE EXECUTE ON FUNCTION my_function() FROM PUBLIC, anon;
GRANT  EXECUTE ON FUNCTION my_function() TO authenticated;
```

Leave `service_role` alone — it is the backend key, never exposed to a browser.

**Confirm with the ACL, not with a call.** A function that checks `auth.uid()`
returns an empty array to `anon` whether or not the grant was removed, so a
`200 []` proves nothing:

```sql
SELECT proname, proacl FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public' AND proname = 'my_function';
```

Locked down correctly, `anon` is absent:
`{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

This cost three attempts on `sql/streaks.sql` (2026-07-28). A scratch Postgres
without Supabase's default privileges passed a revoke that did nothing in
production — if you test grants locally, set the same `ALTER DEFAULT PRIVILEGES`
first or the test is checking a database you don't have.

---

## Rollout Phases

### Phase 1 — Foundation (MVP) ✅
Spec, rebranding, Supabase, SDK v1, HoverDash pilot — all done.
- [x] Upload Golden Glyphs to portal

### Phase 2 — Engagement (in progress)
SDK + leaderboards + profile page done. All games integrated (see catalog).
- [x] Roll out SDK to remaining games (Snake done 2026-07-09; Solitaire Firebase→Supabase leaderboard migration done 2026-07-24 — all games now on the Supabase SDK)
- [x] Submit to CrazyGames (clean versions without SDK) — done 2026-07, and the
      answer was mostly no. **Rejected:** HoverDash, Golden Glyphs,
      Breakout: Neon Drift, Tap Rush: Reflex. **Still open:** SpinBurn, sitting
      at "Awaiting review — pending build/art update", which means CrazyGames is
      waiting on us for a new build or artwork, not the other way round.
- [ ] SpinBurn: supply the build/art update CrazyGames is waiting for

### Phase 3 — Retention (partially done)
Achievements API + trophy catalog + per-game definitions done (HoverDash, Breakout, Connect 4).
- [ ] Add daily challenges system
- [ ] Add streak tracking

### Phase 4 — Community & Monetization
- [ ] Add ratings/favorites
- [ ] Trending/most played sorting on portal
- [ ] Ad integration (non-intrusive, opt-in rewarded ads)

---

## Proposals — considered, not committed

Ideas that have been looked at and deliberately parked, with the reasoning,
so they do not get re-proposed as if they were new.

### BlockStorm: hold piece — PROPOSED, not decided (2026-10-25)
BlockStorm follows the guideline on nearly everything — SRS kicks with wall
kicks, 7-bag, lock delay with 15 resets, T-spins, combos, back-to-back — but
has **no hold**, which has been standard since 2001. It is most missed in
versus, where you cannot save an I-piece for a tetris while digging out of
garbage, which is the decision that makes defending possible at all.

Safe for versus if built: hold changes which piece you take from the bag, not
the bag's order, so the shared seed still produces identical sequences on both
boards. Needs a key and a pad button, a slot in the sidebar, the once-per-piece
rule, and a decision about whether a held piece survives a restart.

Martin has not decided he wants it (2026-10-25). Do not build it without asking.

### BlockStorm: next-piece queue of five — PROPOSED, not decided
The sidebar shows one next piece; the guideline shows five. With one, a player
reacts rather than builds. Same reasoning as hold on versus safety: the bag
order is untouched, only how much of it is visible. Tied to the hold decision.

### Daily challenges per game — PROPOSED (Phase 3 carry-over)
The play streak shipped 2026-07-28 (`GameVolt.streak`, `sql/streaks.sql`); the
per-game daily is the part still missing. Shape discussed: one seed shared by
everyone that day, a leaderboard for that day alone, so there is a reason to
come back tomorrow rather than only 27 games to play once.

### BlockStorm Versus: a fuller match log — PROPOSED (2026-10-25)
The callouts over the board say what *you* did and what landed on you, but
nothing about the other player until they top out. Martin wants more of a
running commentary: "Amandus cleared 2 lines", "Amandus is on a 4 combo" — the
Tetrinet-style feed that makes a match feel like it is being played against
someone rather than against incoming numbers.

Needs a message type carrying what the opponent cleared (not just the attack
that resulted), since a single or a double sends nothing and would otherwise
never be mentioned. Cheap to send: one line per lock, same channel.

### Menu music — PROPOSED (2026-10-25)
BlockStorm's music starts when a game starts; the menu is silent. A separate,
quieter menu track, or the same track at low volume, with the existing sound
toggle governing it. Worth checking against the SFX/volume split that caused
the silent-effects bug before adding a third audio switch.

### Achievements stay solo — DECIDED (2026-10-25)
No versus or multiplayer trophies. Martin's call: every trophy must be
collectable on your own, without needing a second player. BlockStorm Versus
therefore unlocks nothing, which is also how it is built — the achievement
code lives in `blockstorm/index.html` and the versus page never loads it.

---

## Multi-Platform Strategy

HoverDash (and future games) target multiple platforms from one codebase:

```
/games/hoverdash/
├── game.js              ← All game logic (shared)
├── style.css            ← All styling (shared)
├── assets/              ← Images, sounds (shared)
├── index.html           ← GameVolt version (loads gamevolt-sdk.js)
├── index-standalone.html ← Clean version for Poki/CrazyGames/standalone
└── index-poki.html      ← Poki version (loads poki-sdk.js) — if accepted
```

**Rule:** `game.js` never imports or requires any SDK directly. All SDK interaction happens through `if (window.GameVolt)`, `if (window.PokiSDK)`, etc.

---

## Migration Checklist

### Completed ✅
- Rebrand to GameVolt (repo, branding, code, domain, HTTPS, CNAME)
- Supabase set up (auth, schema, RLS, magic link)
- SDK built & integrated in HoverDash (pilot), Breakout, Connect 4
- All games live on gamevolt.io, auth/cloud save/guest mode verified
- OG images updated (portal + Axeluga)

### Remaining
- [x] Old domain: let it expire (decided 2026-09-02, renewal not worth it for ~34 referral users/month)
- [x] Migrate the Solitaire leaderboard from legacy Firebase to the Supabase SDK path (done 2026-07-24; scores reset with the fresh Supabase boards)
- [ ] Update GameMonetize developer profile with new URL
- [ ] Update portal submissions / social media with new URL

---

## Game Upload Checklist

Use this checklist every time a new game is added to GameVolt, or when an existing game is updated for iframe/portal play.

### 1. HTML & Viewport

- [ ] Single-file HTML (or proper file structure with shared `game.js`)
- [ ] Viewport meta tag:
  ```html
  <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no, viewport-fit=cover">
  ```
- [ ] Mobile web app meta tags (if applicable):
  ```html
  <meta name="apple-mobile-web-app-capable" content="yes">
  <meta name="mobile-web-app-capable" content="yes">
  ```

### 2. Touch & Input

- [ ] `touch-action: none` on the game wrapper/container element
  ```css
  #game-wrapper { touch-action: none; }
  ```
- [ ] Touch event listeners use `{ passive: false }` to allow `preventDefault()`
- [ ] Touch and mouse input both work (unified input handler)
- [ ] Game receives focus in iframe — input works immediately after load
  > Note: The game player already calls `iframe.focus()` on load, but the game
  > should not require a click to activate if possible.

### 3. Orientation

- [ ] Decide: does this game require **landscape** or work in **portrait**?
- [ ] If landscape-required: add the game slug to the list in `/js/gv-game-hints.js`
  > This shared list adds "Landscape on mobile" to portal cards and controls the
  > player's rotation notice. The notice includes a keyboard-accessible link back
  > to the catalog and keeps the obscured game/navigation out of the focus order.
  > The game does NOT need its own rotate screen — the player handles it.
- [ ] If portrait: no flag needed, game plays as-is in portrait
- [ ] Game canvas resizes responsively to fill available space
- [ ] Add or update the goal and touch/desktop controls in `/js/gv-player-support.js`.
  > The player has a shared How to play dialog and a reload action. Its loading
  > notice offers retry/back/keep waiting after 15 seconds without an iframe load.
  > Reloading preserves daily/challenge parameters and replaces the iframe.

### 4. Canvas & Responsive Sizing

- [ ] Canvas scales to fit container (use `getBoundingClientRect()` or `resize` listener)
- [ ] Don't assume fixed dimensions — the iframe can be any size
- [ ] Cap `devicePixelRatio` at ~1.5 for mobile performance if using canvas
- [ ] Test on both narrow phones and wide screens

### 5. SEO Content (iframe detection)

Every game should have SEO content (description, breadcrumbs, related games) that is:
- **Visible** when loaded standalone (for Google indexing)
- **Hidden** when loaded inside the game player iframe

- [ ] Wrap all SEO content in `<div id="seo-content">`:
  ```html
  <div id="seo-content">
    <!-- breadcrumbs, game info, "You Might Also Like", footer -->
  </div>
  ```
- [ ] Add iframe-hide script before `</body>`:
  ```html
  <script>
  if (window.parent !== window) {
    document.getElementById('seo-content').style.display = 'none';
  }
  </script>
  ```
> **If `body` is `display:flex`** (Short Circuit is), the SEO block becomes a flex
> sibling and lands *beside* the game instead of under it. Add `body { flex-wrap:
> wrap; }` and `#seo-content { flex:0 0 100%; }` inside the block's own `<style>` —
> it fixes the flow without touching the game's centring.

- [ ] If the game reveals SEO content via JS (like HoverDash), guard it:
  ```javascript
  if (window.parent === window) {
    document.getElementById('seo-content').style.display = 'block';
    document.body.style.overflowY = 'auto';
    document.body.style.overflowX = 'hidden';
  }
  ```

### 5a. Head tags every game page needs

Short Circuit shipped with `og:`/`twitter:` tags and a `VideoGame` block but no
canonical and no breadcrumb, which is the easy half to remember and the easy half
to forget. Check all four:

- [ ] `<link rel="canonical" href="https://gamevolt.io/{slug}/">` — every other
      game page has one; without it the `/play/?game=` URL can compete with the
      canonical page
- [ ] `og:image` + `twitter:image` pointing at `/assets/thumbnails/{slug}.webp`,
      with `og:image:width` / `og:image:height` matching the file's real pixels
- [ ] `VideoGame` JSON-LD — name, description, url, image, genre, offers, publisher
- [ ] `BreadcrumbList` JSON-LD — Home › {Category} Games › {Game}, mirroring the
      visible breadcrumb in `#seo-content`
- [ ] An `<h1>` that reads as a search result, not a logo. `<h1>` wrapping the
      styled title mark ("Short ⚡Circuit") indexes nothing; the pattern that works
      is `{Game} — Free Online {Genre} Game`, in `#seo-content`.

> Quick check that beats reading the markup: load the page and count the rendered
> text — `document.body.innerText.length`. A game with real SEO content lands
> around 2 000+ characters. Short Circuit shipped at 300.

### 5b. Describe the aesthetic in words (AI / mood discovery)

People increasingly search AI assistants (ChatGPT, Perplexity, Bing) by **vibe**,
not just genre — "mystical otherworldly puzzle game", "neon synthwave shooter",
"cozy pixel-art game". A screenshot is invisible to a text model; words aren't. So
every game's aesthetic must be **machine-readable**, not just implied by the art —
this is what turns "I built a nice-looking game" into "the game shows up when
someone describes its mood."

When you ship (or update) a game, write one line describing **what it feels like** —
2–4 mood cues: genre lineage + visual feel + colour/mood — and put it in:
- [ ] the `<meta name="description">` (front-load the mood words; Google truncates
  the SERP snippet at ~155 chars, but AI crawlers read the whole thing)
- [ ] `og:description` + `twitter:description`
- [ ] the on-page `#seo-content` intro paragraph
- [ ] the game's line in `/llms.txt`

Describe the **feeling**, not just the mechanics — and keep it **true to the actual
look**; don't invent a vibe the game doesn't have.

> Example (Axeluga): *"a classic shoot-em-up with a neon retro-arcade feel —
> synthwave glow, CRT scanlines and star-drenched space, in the lineage of Galaga
> and Space Invaders."*

### 6. postMessage Integration

Games communicate with the player page via `postMessage`. This enables session tracking, high scores, and achievements in the portal.

Homepage entry measurement lives in `/js/gv-discovery.js`. The player adds
`selection_source`, `game_id` and `entry_mode` to existing GA4 game events and
accepts them only from its current iframe. See [discovery analytics](docs/discovery-analytics.md)
for the event contract, GA4 custom-dimension setup and the comparison funnel.

Homepage daily cards use `/js/gv-daily-progress.js` to read the games' existing
browser saves without marking anything complete. Short Circuit reads
`short-circuit:daily` (local date); Golden Glyphs reads `daily_complete_YYYY-MM-DD`
and `goldenGlyphsDailyResults` (UTC date); Livewire reads `fb_daily_done`,
`fb_daily_streak` and the dated `{date, timeMs, stars}` record `fb_daily_result`
(local date). Livewire's legacy `fb_daily_best` and `fb_daily_stars` are all-time
stats and must not be displayed as today's result. Cards refresh on return,
storage changes and local/UTC midnight. This is progress in the current browser,
not a cross-game cloud daily system. The play streak above remains separate.

Run `node --test js/gv-player-experience.test.js js/gv-discovery.test.js` when
changing player help, loading/retry behavior or these daily-save contracts.

- [ ] Add the `gvPost` helper function:
  ```javascript
  function gvPost(action, payload) {
    if (window.parent !== window) {
      try {
        window.parent.postMessage({
          type: 'gamevolt',
          action: action,
          gameId: 'YOUR-GAME-SLUG',
          payload: payload || {}
        }, '*');
      } catch (e) {}
    }
  }
  ```
- [ ] Send `game_start` when a new round/game begins
- [ ] Send `game_over` with `{ score, mode, stats }` on game end
- [ ] Send `high_score` with `{ score, mode }` when a new record is set
- [ ] Send `achievement` with `{ id, name }` when an achievement unlocks
- [ ] (Optional) Send `level_complete` on level completion

### 7. SDK / GameVolt Check

- [ ] All SDK calls wrapped in `if (window.GameVolt)` — never assume it exists
- [ ] localStorage used as fallback for everything (saves, high scores, achievements)
- [ ] Game is fully playable without SDK, without login, without network

### 8. Portal Registration

When adding a new game to the portal:

- [ ] Add thumbnail: `/assets/thumbnails/{game-slug}.webp` (16:9, ~400x225px)
- [ ] Add entry to GAMES config in `/play/index.html`:
  ```javascript
  yourGame: {
    name: "Your Game",
    category: "Arcade",       // Arcade | Action | Puzzle | Board
    path: "/your-game/",
    thumb: "/assets/thumbnails/your-game.webp",
    landscape: false           // true if landscape-only
  }
  ```
- [ ] Add game card to portal homepage (`/index.html`)
- [ ] Add game to relevant category page (`/arcade-games/`, `/action-games/`, etc.)
- [ ] Update GAME_META in portal homepage JS (for "Continue Playing" section)
- [ ] Update game catalog table in this file (GAMEVOLT.md), and bump the canonical
      game count in its header note **and** in CLAUDE.md
- [ ] Add the game to `/about/` — both the `.game-list` lineup **and** the footer
      link column, and update the "lineup of N original browser games" sentence.
      Footer-only is the mistake Short Circuit made
- [ ] Add a `<url>` block to `sitemap.xml` with `loc`, `lastmod` (today), `changefreq`
      and `priority`. Paste the whole block — inserting `</url><url><loc>` in the
      middle of the neighbouring entry leaves that game without `lastmod` and gives
      the new one the wrong date. The XML stays well-formed either way, so nothing
      warns you. Verify: every `<url>` must have all four children
- [ ] Add a line to `/llms.txt` under "Original games", newest first. This is the
      file AI assistants actually read, and `robots.txt` explicitly invites GPTBot,
      ClaudeBot, PerplexityBot and Google-Extended — a game missing here is invisible
      to them no matter how good the on-page SEO is
- [ ] Convert the key art to WebP at `/assets/thumbnails/{slug}.webp`. Shipping a
      PNG inside the game folder is the recurring miss: HoverDash sat at 619 KB and
      Short Circuit at 1 106 KB, both ~90 % larger than the WebP, and both are
      preloaded with `fetchpriority="high"` on the homepage

### 9. Performance Optimization

- [ ] Game loop uses `requestAnimationFrame` (never `setInterval`/`setTimeout`)
- [ ] Cap `devicePixelRatio` at 1.5–2 for mobile:
  ```javascript
  var dpr = Math.min(window.devicePixelRatio || 1, 1.5);
  ```
- [ ] Canvas context created with `{ alpha: false }` if no transparency needed
- [ ] Object pooling for frequently created/destroyed objects (particles, bullets)
- [ ] Minimize garbage collection: reuse objects, avoid allocations in hot loops
- [ ] Images: use WebP format, compress to appropriate size (not 2000px for a 200px sprite)
- [ ] Audio: short clips in MP3, preloaded before gameplay
- [ ] No heavy DOM manipulation during gameplay (canvas-based rendering preferred)
- [ ] Avoid `filter`, `box-shadow`, `backdrop-filter` on frequently animated elements
- [ ] Test on a low-end device (or throttle CPU in DevTools) — aim for solid 60fps

### 10. GameVolt SDK Integration

Every game that wants cloud save, leaderboards, and trophies needs these steps:

**A. Load SDK (BEFORE game script, no defer):**
```html
<script src="/sdk/gamevolt.js"></script>
<script>
  // Your game code here...
</script>
```
> **IMPORTANT:** The SDK must load synchronously before your game script.
> Do NOT use `defer` or place it after your `</script>`. If `window.GameVolt`
> is `undefined` when your code runs, the SDK loaded too late.

**B. Init + Migration (inside your game script):**
```javascript
if (window.GameVolt) {
    GameVolt.init('your-game-slug');  // Must match games table id
    GameVolt.save.registerMigration({
        keys: ['yourGame_stats', 'yourGame_achievements'],
        merge: function(local, cloud) { /* merge logic */ },
        getScores: function(local) {
            // Return array: [{ score: 1234, mode: 'default' }]
        },
        getAchievements: function(local) {
            // Return array: [{ id: 'trophy_id', unlocked_at: Date.now() }]
        }
    });
}
```
> **Method name:** It's `save.registerMigration()`, NOT `save.setup()`.

**C. Submit scores on game over:**
```javascript
if (window.GameVolt) GameVolt.leaderboard.submit(score, { mode: 'default' });
```

**D. Unlock trophies when earned:**
```javascript
if (window.GameVolt) GameVolt.achievements.unlock('trophy_id');
```
> The SDK auto-prefixes with gameId: `unlock('first_win')` → `connect4-first_win`

> ⚠️ **`unlock()` only PERSISTS the trophy (localStorage for guests, Supabase
> when signed in). It does NOT show a toast.** The player-facing notification is
> a separate call — either the SDK's standard toast or the game's own in-game
> notification. Every game MUST show one on the unlock path, or trophies unlock
> silently:
> ```javascript
> if (window.GameVolt && GameVolt.ui && GameVolt.ui.achievementToast) {
>   GameVolt.ui.achievementToast({ icon: '🏆', name: 'Trophy Name', tier: 'bronze' });
> }
> ```
> Toast fields: `{ icon, name (or title), tier }`. Games with their own animated
> notification (e.g. golden-glyphs on canvas, vector-hexagon/chain-reaction toast
> queues) can use that instead — the requirement is that *something* visible fires.

**E. postMessage to portal:**
```javascript
function gvPost(action, payload) {
    try { window.parent.postMessage({ type: 'gamevolt', action: action, gameId: 'your-slug', payload: payload }, '*'); } catch(e) {}
}
gvPost('score', { score: 1234 });
gvPost('achievement', { id: 'trophy_id', name: 'Name', tier: 'bronze' });
```

**F. Cross-device trophy sync (REQUIRED for any game with trophies):**

Trophy toasts are gated on the game's own localStorage flags, and the SDK
migration only ever runs local → cloud. So without this step, a signed-in
player who earned trophies on device A and then plays on device B (fresh
localStorage) gets every already-earned trophy **re-toasted** when its
condition is met again. Correctness isn't affected (the DB upsert ignores
duplicates) but it's an annoying UX bug.

The SDK caches the player's already-earned trophy ids on login and exposes:

```javascript
GameVolt.achievements.getUnlockedIds()  // → Promise<Set<bareId>> (cloud-earned)
GameVolt.achievements.isUnlocked(id)    // → bool, sync, from the cached set
```

Every game MUST do two things (all `id`s are the BARE id passed to `unlock()`):

1. **Gate the toast on `isUnlocked` too** — in the game's "already earned?"
   check inside its unlock/toast function:
   ```javascript
   function unlock(id) {
     if (earned(id) ||
         (window.GameVolt && GameVolt.achievements.isUnlocked && GameVolt.achievements.isUnlocked(id))) return;
     // ...set local flag, show toast, GameVolt.achievements.unlock(id)...
   }
   ```

2. **Back-fill local flags from the cloud on login** — so `earned(id)` is
   true on the new device (fixes trophy counts + the toast-before-cache race).
   Register on `auth.onStateChange` (fires with the cache already loaded):
   ```javascript
   if (window.GameVolt) {
     function backfillTrophies(user) {
       if (!user || !GameVolt.achievements.getUnlockedIds) return;
       GameVolt.achievements.getUnlockedIds().then(function (ids) {
         if (!ids || !ids.forEach) return;
         ids.forEach(function (id) { /* merge id into the game's local earned store, then persist */ });
         // refresh any visible trophy count/panel
       });
     }
     GameVolt.auth.onStateChange(backfillTrophies);
     if (GameVolt.auth.getUser) { var u = GameVolt.auth.getUser(); if (u) backfillTrophies(u); }
   }
   ```

> Reference implementation: `vector-hexagon/index.html` (search `backfillTrophies`).
> Both hooks are guarded by `window.GameVolt`, so standalone/guest play is unaffected.

**Common pitfalls:**
- `GameVolt.init()` is required — without it, Supabase never connects
- SDK script must load BEFORE game script (no `defer`, no placement after game)
- Method is `registerMigration`, not `setup`
- Use `maybeSingle()` instead of `single()` when a row may not exist (avoids 406)
- Trophy IDs should be simple slugs: `first_win`, not `connect4-first_win` (SDK adds prefix)
- Standard tier system: 15 bronze, 10 silver, 5 gold, 1 platinum = 31 total
- `user_achievements` must NOT have a foreign key to `achievement_defs` — trophies are defined client-side, not in the DB. A leftover FK constraint causes 409/23503 errors on unlock. If you see "foreign key violation" (error 23503), run: `ALTER TABLE user_achievements DROP CONSTRAINT IF EXISTS user_achievements_achievement_id_fkey;`

### 11. Final Testing

- [ ] Desktop: game loads and plays in iframe at `/play/?game=slug`
- [ ] Desktop: fullscreen toggle works (includes game bar with exit button)
- [ ] Mobile portrait: game fills viewport, compact bottom bar visible
- [ ] Mobile landscape: game fills viewport, thin side bar on left
- [ ] Mobile: touch controls work inside iframe
- [ ] Standalone: game loads directly at `/game-slug/` with SEO content visible
- [ ] Sidebar: thumbnail loads correctly
- [ ] Session tracking: time counter works in game bar
- [ ] postMessage: events appear in GVTracker localStorage (`gv_portal` key)
- [ ] SDK: `window.GameVolt` exists when game code runs (check console)
- [ ] SDK: score appears in Supabase `scores` table after game over
- [ ] SDK: trophies appear in `user_achievements` after unlock (no 409 errors)
- [ ] SDK: migration works (existing localStorage data syncs on first login)

### 12. Announce it

A launch is not finished until it has been announced. Every game before Short
Circuit got a news post — Vector Hexagon, Gridburn, Spinburn, Manny the Mole —
and Short Circuit shipped without one, so RSS subscribers and AI assistants had
no idea it existed. The steps live in the **News Publishing Checklist** below;
this entry exists so you hit them while you still have the game fresh in mind.

- [ ] Write `/news/{slug}-launch/index.html` and register it in all six places
      (news index, `feed.xml`, homepage strip, `sitemap.xml`, `llms.txt`
      "Latest:" line) — see the News Publishing Checklist for the detail
- [ ] Fact-check the article against the game's own code. The interesting copy
      is usually in the trophy conditions and engine comments — that is where
      Short Circuit's 6×6 boards, welded conductors and 20%-slower-per-retry
      wear came from, none of which were obvious from playing a few locks

---

## News Publishing Checklist

Use this every time a game launches or gets a major update. The News section lives
at `/news/` — a hand-maintained static section (no generator), so every step below
is manual. Articles are written in English, fact-checked against the actual game
code (never invent features).

### 1. Write the article

- [ ] Create `/news/{slug}/index.html` — copy an existing article
  (`/news/vector-hexagon-launch/` for launches, `/news/snake-neo-trophies-update/`
  for updates) and replace the content
- [ ] Update in `<head>`: `<title>`, meta description, canonical URL, OG tags
  (`og:url`, `og:title`, `og:description`, `og:image`, `article:published_time`),
  Twitter card
- [ ] Update the `NewsArticle` JSON-LD: `headline`, `description`, `url`,
  `mainEntityOfPage`, `image`, `datePublished`/`dateModified`, and the `about`
  VideoGame object (name + url of the game)
- [ ] Update the `BreadcrumbList` JSON-LD (Home › News › {Article})
- [ ] Body: date/category label ("New Game" or "Update"), h1, lead, hero image,
  sections, play CTA button (`/play/?game=slug`), link to the game page
  `/{slug}/` with a descriptive anchor
- [ ] Only verified facts — check the game's code/meta before claiming features

### 2. Register the article everywhere

- [ ] `/news/index.html` — add a news card at the TOP of the list (newest first)
- [ ] `/news/feed.xml` — add an `<item>` at the top (title, link, guid, pubDate in
  RFC 822 format e.g. `Thu, 09 Jul 2026 12:00:00 GMT`, description); update
  `<lastBuildDate>` to the same date. RFC 822 carries the **weekday**, so check
  it against a calendar rather than copying the neighbouring item's — a wrong
  day is still well-formed XML and no validator here will catch it
- [ ] Homepage `index.html` — update the "Latest News" strip: add the new card at
  the top, drop the oldest. The grid is `repeat(auto-fit, minmax(300px, 1fr))`
  and has carried **three** cards in practice, not two — count what is there
  rather than trusting this line
- [ ] `sitemap.xml` — add the article URL (`changefreq yearly`), bump `lastmod`
  on `/news/`, the homepage, and the game page the article links to
- [ ] `llms.txt` — update the "Latest:" line in the News section

### 3. Verify

- [ ] Article loads without JS errors, JSON-LD parses as valid JSON
- [ ] All internal links point at canonical `/{slug}/` paths (never `/games/…`)
- [ ] Images referenced actually exist in the repo
- [ ] `sitemap.xml` and `feed.xml` are well-formed XML

---

## Open Questions

- [ ] Transfer GameVolt.io to Cloudflare or keep at One.com?
- [ ] Avatar system: upload custom vs pick from preset gallery?
- [ ] Customize Supabase email template
- [ ] Global leaderboard UI in game tabs
- [ ] Hover-preview on game cards: show short gameplay video/GIF when hovering over a game thumbnail on the portal

---

## Cost Summary

| Item | Year 1 | Year 2+ |
|---|---|---|
| GitHub Pages | Free | Free |
| Supabase (free tier) | Free | Free |
| GameVolt.io domain (One.com) | ~699 kr | ~699 kr |
| **Total** | **~699 kr** | **~699 kr** |

Optional: Transfer domain to Cloudflare to save ~100-200 kr/year.

---

## File Structure (Actual)

```
/GameVolt/
├── index.html                    ← Portal landing page
├── GAMEVOLT.md                   ← This file (project spec)
├── CLAUDE.md                     ← Claude Code instructions
├── CNAME                         ← gamevolt.io
├── sdk/
│   └── gamevolt.js               ← GameVolt SDK
├── js/
│   └── gv-tracker.js             ← localStorage tracker (gv_portal key)
├── sql/
│   └── schema.sql                ← Supabase DB schema (idempotent)
├── play/
│   └── index.html                ← Game player (iframe loader, sidebar, session timer)
├── profile/
│   └── index.html                ← User profile page (trophy catalog)
├── auth/
│   └── callback/
│       └── index.html            ← Supabase auth callback
├── assets/
│   ├── og-image.jpg              ← Portal OG image (1200x630)
│   ├── favicon.png
│   └── thumbnails/               ← Game thumbnails (.webp)
├── golden-glyphs/                ← Block puzzle (ES6 modules, SDK integrated)
├── axeluga/                      ← Space shooter (standalone game)
├── breakout/                     ← Breakout (multi-file ES6 modules)
│   └── js/                       ← UI.js, Achievements.js, etc.
├── blockstorm/                   ← Tetris clone
├── connect4/                     ← Connect 4
├── hoverdash/                    ← HoverDash (SDK pilot)
├── minesweeper/                  ← Minesweeper (no-guess mode + daily)
├── snake/                        ← Snake Neo (3 modes)
├── solitaire/                    ← Solitaire Collection
├── taprush/                      ← TapRush (was ClickRush)
├── news/                         ← News section (index + one folder per article + feed.xml)
├── action-games/                 ← Category landing page
├── arcade-games/                 ← Category landing page
├── board-games/                  ← Category landing page
├── puzzle-games/                 ← Category landing page
└── 404.html                      ← Flappy Bird easter egg
```

> **Note:** Games are at root level (not in a `/games/` folder). Each game is a self-contained folder except Breakout which uses ES6 modules.
