-- ============================================================
-- Växelkung: game row + 31 achievement definitions (English)
-- 15 bronze, 10 silver, 5 gold, 1 platinum (unlock-all-others).
-- Run in Supabase SQL Editor at GameVolt release time.
-- IDs match GameVolt.achievements.unlock(id) -> 'vaxelkung-<id>'.
-- Idempotent: safe to re-run.
--
-- Leaderboard mode 'default': best 400 m time trial, higher is better:
--   100000 - time in milliseconds
-- ============================================================

-- Game row (required: scores/achievements FK to games.id)
INSERT INTO games (id, title, thumbnail_url) VALUES
  ('vaxelkung', 'Växelkung', '/assets/thumbnails/vaxelkung.webp')
ON CONFLICT (id) DO NOTHING;

-- Achievement definitions
DELETE FROM achievement_defs WHERE game_id = 'vaxelkung';

INSERT INTO achievement_defs (id, game_id, title, description, icon, tier, sort_order) VALUES
  -- bronze (15)
  ('vaxelkung-first-race', 'vaxelkung', 'On the Line', 'Finish your first race', '🚦', 'bronze', 1),
  ('vaxelkung-first-win', 'vaxelkung', 'First Win', 'Win a race', '🏁', 'bronze', 2),
  ('vaxelkung-rocket-start', 'vaxelkung', 'Rocket Start', 'Make a perfect launch', '🚀', 'bronze', 3),
  ('vaxelkung-sweet-spot', 'vaxelkung', 'Sweet Spot', 'Hit a super perfect shift', '🎯', 'bronze', 4),
  ('vaxelkung-full-send', 'vaxelkung', 'Full Send', 'Use nitro in a race', '💨', 'bronze', 5),
  ('vaxelkung-against-the-clock', 'vaxelkung', 'Against the Clock', 'Finish a time trial', '⏱️', 'bronze', 6),
  ('vaxelkung-test-driver', 'vaxelkung', 'Test Driver', 'Take a car for a test drive', '🧪', 'bronze', 7),
  ('vaxelkung-mechanic', 'vaxelkung', 'Mechanic', 'Buy your first upgrade', '🔧', 'bronze', 8),
  ('vaxelkung-two-car-family', 'vaxelkung', 'Two-Car Family', 'Own two cars', '🚗', 'bronze', 9),
  ('vaxelkung-fresh-paint', 'vaxelkung', 'Fresh Paint', 'Change the paint or stripe on a car', '🎨', 'bronze', 10),
  ('vaxelkung-job-done', 'vaxelkung', 'Job Done', 'Collect the reward for a mission', '📋', 'bronze', 11),
  ('vaxelkung-first-boss', 'vaxelkung', 'Boss Beaten', 'Beat the Diesel King in Harbour City', '😎', 'bronze', 12),
  ('vaxelkung-double-ton', 'vaxelkung', 'Double Ton', 'Reach 200 km/h in a race', '⚡', 'bronze', 13),
  ('vaxelkung-ten-wins', 'vaxelkung', 'Ten Down', 'Win 10 different races', '🔟', 'bronze', 14),
  ('vaxelkung-piggy-bank', 'vaxelkung', 'Piggy Bank', 'Have $10,000 at once', '💰', 'bronze', 15),
  -- silver (10)
  ('vaxelkung-full-garage', 'vaxelkung', 'Full Garage', 'Own 8 cars', '🏠', 'silver', 16),
  ('vaxelkung-maxed-out', 'vaxelkung', 'Maxed Out', 'Fully upgrade a car', '⚙️', 'silver', 17),
  ('vaxelkung-in-the-groove', 'vaxelkung', 'In the Groove', 'Hit 5 perfects in one race', '🥁', 'silver', 18),
  ('vaxelkung-unstoppable', 'vaxelkung', 'Unstoppable', 'Win 10 races in a row', '🔥', 'silver', 19),
  ('vaxelkung-all-motor', 'vaxelkung', 'All Motor', 'Win 12 races without nitro', '🫁', 'silver', 20),
  ('vaxelkung-boss-hunter', 'vaxelkung', 'Boss Hunter', 'Beat 5 different bosses', '🥊', 'silver', 21),
  ('vaxelkung-triple-ton', 'vaxelkung', 'Triple Ton', 'Reach 300 km/h in a race', '🌪️', 'silver', 22),
  ('vaxelkung-long-hauler', 'vaxelkung', 'Long Hauler', 'Drive 40 km in races', '🛣️', 'silver', 23),
  ('vaxelkung-landslide', 'vaxelkung', 'Landslide', 'Win 5 races by more than a second', '🌋', 'silver', 24),
  ('vaxelkung-seasoned', 'vaxelkung', 'Seasoned', 'Reach level 10', '🎖️', 'silver', 25),
  -- gold (5)
  ('vaxelkung-snails-revenge', 'vaxelkung', 'Snail''s Revenge', 'Win 15 races with the Snail 1.2', '🐌', 'gold', 26),
  ('vaxelkung-the-collector', 'vaxelkung', 'The Collector', 'Own all 18 cars', '🗝️', 'gold', 27),
  ('vaxelkung-shift-master', 'vaxelkung', 'Shift Master', 'Hit 400 perfect shifts', '🕹️', 'gold', 28),
  ('vaxelkung-under-seven', 'vaxelkung', 'Under Seven', 'Finish a 400 m time trial in under 7 seconds', '⏰', 'gold', 29),
  ('vaxelkung-crowned', 'vaxelkung', 'Crowned', 'Beat the Shift King in the final race', '👑', 'gold', 30),
  -- platinum (1)
  ('vaxelkung-platinum', 'vaxelkung', 'Växelkung Master', 'Unlock every other trophy', '🏆', 'platinum', 31);
