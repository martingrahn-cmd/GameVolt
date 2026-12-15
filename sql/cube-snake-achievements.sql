-- ============================================================
-- Cube Snake: game row + 31 achievement definitions (English)
-- 15 bronze, 10 silver, 5 gold, 1 platinum — 1:1 with the in-game cabinet.
-- Run in Supabase SQL Editor.
-- IDs match GameVolt.achievements.unlock(trophyId) -> 'cube-snake-<id>'.
-- Idempotent: safe to re-run.
--
-- Leaderboard modes (rows land in scores via the SDK):
--   'default'          — Endless: gems eaten in one run, higher is better
--   'daily-YYYY-MM-DD' — Daily Challenge for that UTC day, gems, higher is better
-- ============================================================

-- Game row (required — scores/achievements FK to games.id)
INSERT INTO games (id, title, thumbnail_url) VALUES
  ('cube-snake', 'Cube Snake', '/assets/thumbnails/cube-snake.webp')
ON CONFLICT (id) DO NOTHING;

-- Achievement definitions
DELETE FROM achievement_defs WHERE game_id = 'cube-snake';

INSERT INTO achievement_defs (id, game_id, title, description, icon, tier, sort_order) VALUES
  ('cube-snake-first_bite', 'cube-snake', 'First Bite', 'Eat your first snack', '🍎', 'bronze', 1),
  ('cube-snake-first_win', 'cube-snake', 'Off You Go', 'Complete a level', '🏁', 'bronze', 2),
  ('cube-snake-around_bend', 'cube-snake', 'Around the Bend', 'Crawl over an edge onto another face', '🧊', 'bronze', 3),
  ('cube-snake-three_stars', 'cube-snake', 'Star Pupil', 'Earn 3 stars on a level', '⭐', 'bronze', 4),
  ('cube-snake-garden_done', 'cube-snake', 'Green Thumb', 'Complete The Garden', '🌳', 'bronze', 5),
  ('cube-snake-ice_done', 'cube-snake', 'Cool Customer', 'Complete Frost Peaks', '❄️', 'bronze', 6),
  ('cube-snake-ocean_done', 'cube-snake', 'Sea Legs', 'Complete Coral Lagoon', '🐚', 'bronze', 7),
  ('cube-snake-slide', 'cube-snake', 'Slip ’n’ Slide', 'Slide across the ice', '⛸️', 'bronze', 8),
  ('cube-snake-thin_ice', 'cube-snake', 'Skating on Thin Ice', 'Leave a hole in the thin ice behind you', '💧', 'bronze', 9),
  ('cube-snake-current', 'cube-snake', 'Go With the Flow', 'Get carried along by a current', '🌊', 'bronze', 10),
  ('cube-snake-portal', 'cube-snake', 'Now You See Me', 'Travel through a portal', '🌀', 'bronze', 11),
  ('cube-snake-delivery', 'cube-snake', 'Special Delivery', 'Deliver a key to its gate', '🔑', 'bronze', 12),
  ('cube-snake-close_call', 'cube-snake', 'Close Call', 'Steer away at the very last moment', '😅', 'bronze', 13),
  ('cube-snake-endless_10', 'cube-snake', 'Getting Longer', 'Eat 10 gems in one Endless run', '💎', 'bronze', 14),
  ('cube-snake-lever', 'cube-snake', 'Pull the Lever', 'Turn a band of the machine with a button', '⚙️', 'bronze', 15),
  ('cube-snake-lava_done', 'cube-snake', 'Fireproof', 'Complete Lava Lands', '🌋', 'silver', 16),
  ('cube-snake-space_done', 'cube-snake', 'Spaced Out', 'Complete Deep Space', '🚀', 'silver', 17),
  ('cube-snake-stars_50', 'cube-snake', 'Star Collector', 'Earn 50 stars', '🌟', 'silver', 18),
  ('cube-snake-world_perfect', 'cube-snake', 'Perfectionist', 'Earn every star in one world', '🏅', 'silver', 19),
  ('cube-snake-endless_25', 'cube-snake', 'Long Snake', 'Eat 25 gems in one Endless run', '🐍', 'silver', 20),
  ('cube-snake-eat_500', 'cube-snake', 'Bottomless', 'Eat 500 snacks in total', '🍽️', 'silver', 21),
  ('cube-snake-portal_100', 'cube-snake', 'Frequent Flyer', 'Travel through portals 100 times', '✨', 'silver', 22),
  ('cube-snake-keys_25', 'cube-snake', 'Courier', 'Deliver 25 keys', '🗝️', 'silver', 23),
  ('cube-snake-untouchable', 'cube-snake', 'Untouchable', 'Complete 10 levels in a row without crashing', '🛡️', 'silver', 24),
  ('cube-snake-levers_50', 'cube-snake', 'Machinist', 'Press the machine’s buttons 50 times', '🔧', 'silver', 25),
  ('cube-snake-machine_done', 'cube-snake', 'The Machine Is Yours', 'Complete The Machine', '🏭', 'gold', 26),
  ('cube-snake-all_stars', 'cube-snake', 'Starry Sky', 'Earn every star in the game', '🌌', 'gold', 27),
  ('cube-snake-endless_40', 'cube-snake', 'Serpent King', 'Eat 40 gems in one Endless run', '👑', 'gold', 28),
  ('cube-snake-heart_perfect', 'cube-snake', 'Heart Surgeon', 'Earn 3 stars on Heart of the Machine', '❤️', 'gold', 29),
  ('cube-snake-iron_snake', 'cube-snake', 'Iron Snake', 'Complete 25 levels in a row without crashing', '🔩', 'gold', 30),
  ('cube-snake-cube_master', 'cube-snake', 'Cube Master', 'Unlock all 30 other trophies', '💎', 'platinum', 31)
ON CONFLICT (id) DO NOTHING;
