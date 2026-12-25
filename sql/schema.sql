-- ============================================================
-- GameVolt Database Schema (idempotent — safe to re-run)
-- Run this in Supabase SQL Editor after creating your project.
-- ============================================================

-- Users (extends Supabase auth.users)
CREATE TABLE IF NOT EXISTS profiles (
    id UUID REFERENCES auth.users PRIMARY KEY,
    username TEXT UNIQUE NOT NULL,
    avatar_url TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    last_seen TIMESTAMPTZ DEFAULT NOW(),
    current_streak INT DEFAULT 0,
    longest_streak INT DEFAULT 0,
    total_play_time_seconds INT DEFAULT 0
);

-- Games registry
CREATE TABLE IF NOT EXISTS games (
    id TEXT PRIMARY KEY,
    title TEXT NOT NULL,
    description TEXT,
    thumbnail_url TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    play_count INT DEFAULT 0
);

-- Cloud saves (one JSONB blob per user per game)
CREATE TABLE IF NOT EXISTS saves (
    user_id UUID REFERENCES profiles(id),
    game_id TEXT REFERENCES games(id),
    save_data JSONB NOT NULL,
    updated_at TIMESTAMPTZ DEFAULT NOW(),
    PRIMARY KEY (user_id, game_id)
);

-- Highscores / leaderboard entries
CREATE TABLE IF NOT EXISTS scores (
    id SERIAL PRIMARY KEY,
    client_submission_id UUID UNIQUE, -- SDK outbox idempotency (existing DBs: score-submission-id.sql)
    user_id UUID REFERENCES profiles(id),
    game_id TEXT REFERENCES games(id),
    mode TEXT DEFAULT 'default',
    score INT NOT NULL,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Achievement definitions
CREATE TABLE IF NOT EXISTS achievement_defs (
    id TEXT PRIMARY KEY,
    game_id TEXT REFERENCES games(id),
    title TEXT NOT NULL,
    description TEXT,
    icon TEXT,
    tier TEXT DEFAULT 'bronze',
    sort_order INT DEFAULT 0
);

-- User achievements (unlocked)
-- No FK to achievement_defs: achievements are defined client-side per game
CREATE TABLE IF NOT EXISTS user_achievements (
    user_id UUID REFERENCES profiles(id),
    achievement_id TEXT NOT NULL,
    unlocked_at TIMESTAMPTZ DEFAULT NOW(),
    PRIMARY KEY (user_id, achievement_id)
);

-- Daily challenges
CREATE TABLE IF NOT EXISTS daily_challenges (
    date DATE PRIMARY KEY,
    game_id TEXT REFERENCES games(id),
    challenge_type TEXT NOT NULL,
    target_value INT NOT NULL,
    description TEXT NOT NULL
);

-- Daily challenge completions
CREATE TABLE IF NOT EXISTS daily_completions (
    user_id UUID REFERENCES profiles(id),
    date DATE REFERENCES daily_challenges(date),
    completed_at TIMESTAMPTZ DEFAULT NOW(),
    PRIMARY KEY (user_id, date)
);

-- Game ratings
CREATE TABLE IF NOT EXISTS ratings (
    user_id UUID REFERENCES profiles(id),
    game_id TEXT REFERENCES games(id),
    rating INT CHECK (rating BETWEEN 1 AND 5),
    PRIMARY KEY (user_id, game_id)
);

-- Favorites
CREATE TABLE IF NOT EXISTS favorites (
    user_id UUID REFERENCES profiles(id),
    game_id TEXT REFERENCES games(id),
    created_at TIMESTAMPTZ DEFAULT NOW(),
    PRIMARY KEY (user_id, game_id)
);

-- Indexes
CREATE INDEX IF NOT EXISTS idx_scores_game_mode ON scores(game_id, mode, score DESC);
CREATE INDEX IF NOT EXISTS idx_scores_user ON scores(user_id);
CREATE INDEX IF NOT EXISTS idx_achievements_user ON user_achievements(user_id);
CREATE INDEX IF NOT EXISTS idx_achievement_defs_game ON achievement_defs(game_id, sort_order);

-- ============================================================
-- Auto-create profile on signup
-- ============================================================
DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
DROP FUNCTION IF EXISTS handle_new_user();

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
  INSERT INTO public.profiles (id, username)
  VALUES (
    NEW.id,
    COALESCE(
      NEW.raw_user_meta_data->>'username',
      'player_' || LEFT(NEW.id::text, 8)
    )
  )
  ON CONFLICT (id) DO NOTHING;
  RETURN NEW;
END;
$$;

ALTER FUNCTION public.handle_new_user() OWNER TO postgres;

CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- ============================================================
-- Achievement unlock (atomic, no 409 on duplicate)
-- ============================================================
CREATE OR REPLACE FUNCTION unlock_achievement(p_user_id UUID, p_achievement_id TEXT)
RETURNS void AS $$
BEGIN
  INSERT INTO user_achievements (user_id, achievement_id, unlocked_at)
  VALUES (p_user_id, p_achievement_id, NOW())
  ON CONFLICT (user_id, achievement_id) DO NOTHING;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ============================================================
-- Leaderboard function: best score per player + ranking
-- ============================================================
CREATE OR REPLACE FUNCTION get_leaderboard(
  p_game_id TEXT,
  p_mode TEXT DEFAULT 'default',
  p_limit INT DEFAULT 50
)
RETURNS TABLE(
  rank BIGINT,
  user_id UUID,
  username TEXT,
  avatar_url TEXT,
  score INT,
  created_at TIMESTAMPTZ
) AS $$
  SELECT
    ROW_NUMBER() OVER (ORDER BY s.score DESC) AS rank,
    s.user_id, p.username, p.avatar_url, s.score, s.created_at
  FROM (
    SELECT DISTINCT ON (user_id) user_id, score, created_at
    FROM scores
    WHERE game_id = p_game_id AND mode = p_mode
    ORDER BY user_id, score DESC
  ) s
  JOIN profiles p ON p.id = s.user_id
  ORDER BY s.score DESC
  LIMIT p_limit;
$$ LANGUAGE sql STABLE;

-- ============================================================
-- Row Level Security
-- ============================================================

ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE saves ENABLE ROW LEVEL SECURITY;
ALTER TABLE scores ENABLE ROW LEVEL SECURITY;
ALTER TABLE user_achievements ENABLE ROW LEVEL SECURITY;
ALTER TABLE games ENABLE ROW LEVEL SECURITY;
ALTER TABLE achievement_defs ENABLE ROW LEVEL SECURITY;

-- profiles: public read, own update, open insert (for trigger)
DROP POLICY IF EXISTS "profiles_select" ON profiles;
DROP POLICY IF EXISTS "profiles_update" ON profiles;
DROP POLICY IF EXISTS "profiles_insert" ON profiles;
CREATE POLICY "profiles_select" ON profiles FOR SELECT USING (true);
CREATE POLICY "profiles_update" ON profiles FOR UPDATE USING (auth.uid() = id);
CREATE POLICY "profiles_insert" ON profiles FOR INSERT WITH CHECK (true);

-- saves: own data only
DROP POLICY IF EXISTS "saves_select" ON saves;
DROP POLICY IF EXISTS "saves_insert" ON saves;
DROP POLICY IF EXISTS "saves_update" ON saves;
CREATE POLICY "saves_select" ON saves FOR SELECT USING (auth.uid() = user_id);
CREATE POLICY "saves_insert" ON saves FOR INSERT WITH CHECK (auth.uid() = user_id);
CREATE POLICY "saves_update" ON saves FOR UPDATE USING (auth.uid() = user_id);

-- scores: public read, own insert
DROP POLICY IF EXISTS "scores_select" ON scores;
DROP POLICY IF EXISTS "scores_insert" ON scores;
CREATE POLICY "scores_select" ON scores FOR SELECT USING (true);
CREATE POLICY "scores_insert" ON scores FOR INSERT WITH CHECK (auth.uid() = user_id);

-- user_achievements: public read, own insert/update (update needed for upsert)
DROP POLICY IF EXISTS "user_achievements_select" ON user_achievements;
DROP POLICY IF EXISTS "user_achievements_insert" ON user_achievements;
DROP POLICY IF EXISTS "user_achievements_update" ON user_achievements;
CREATE POLICY "user_achievements_select" ON user_achievements FOR SELECT USING (true);
CREATE POLICY "user_achievements_insert" ON user_achievements FOR INSERT WITH CHECK (auth.uid() = user_id);
CREATE POLICY "user_achievements_update" ON user_achievements FOR UPDATE USING (auth.uid() = user_id);

-- games: public read (admin inserts via SQL editor)
DROP POLICY IF EXISTS "games_select" ON games;
CREATE POLICY "games_select" ON games FOR SELECT USING (true);

-- achievement_defs: public read (admin inserts via SQL editor)
DROP POLICY IF EXISTS "achievement_defs_select" ON achievement_defs;
CREATE POLICY "achievement_defs_select" ON achievement_defs FOR SELECT USING (true);

-- ============================================================
-- Trophy leaderboard: top players by achievement count + tier breakdown
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_achievements_unlocked_at ON user_achievements(unlocked_at);

CREATE OR REPLACE FUNCTION get_trophy_leaderboard(
  p_period TEXT DEFAULT 'all',
  p_limit  INT  DEFAULT 50
)
RETURNS TABLE(
  rank         BIGINT,
  user_id      UUID,
  username     TEXT,
  avatar_url   TEXT,
  trophy_count BIGINT,
  bronze       BIGINT,
  silver       BIGINT,
  gold         BIGINT,
  platinum     BIGINT
) AS $$
  SELECT
    ROW_NUMBER() OVER (ORDER BY COUNT(*) DESC) AS rank,
    ua.user_id,
    p.username,
    p.avatar_url,
    COUNT(*)                                       AS trophy_count,
    COUNT(*) FILTER (WHERE ad.tier = 'bronze')     AS bronze,
    COUNT(*) FILTER (WHERE ad.tier = 'silver')     AS silver,
    COUNT(*) FILTER (WHERE ad.tier = 'gold')       AS gold,
    COUNT(*) FILTER (WHERE ad.tier = 'platinum')   AS platinum
  FROM user_achievements ua
  JOIN profiles p ON p.id = ua.user_id
  LEFT JOIN achievement_defs ad ON ad.id = ua.achievement_id
  WHERE
    CASE p_period
      WHEN 'day'   THEN ua.unlocked_at >= NOW() - INTERVAL '1 day'
      WHEN 'week'  THEN ua.unlocked_at >= NOW() - INTERVAL '7 days'
      WHEN 'month' THEN ua.unlocked_at >= NOW() - INTERVAL '30 days'
      ELSE TRUE
    END
  GROUP BY ua.user_id, p.username, p.avatar_url
  ORDER BY trophy_count DESC
  LIMIT p_limit;
$$ LANGUAGE sql STABLE;

-- ============================================================
-- Recent activity feed: latest scores + achievements across all games
-- ============================================================
CREATE OR REPLACE FUNCTION get_recent_activity(p_limit INT DEFAULT 20)
RETURNS TABLE(
  activity_type TEXT,
  user_id UUID,
  username TEXT,
  avatar_url TEXT,
  game_id TEXT,
  game_title TEXT,
  detail TEXT,
  created_at TIMESTAMPTZ
) AS $$
  (
    SELECT
      'score'::TEXT AS activity_type,
      s.user_id, p.username, p.avatar_url,
      s.game_id, g.title AS game_title,
      s.score::TEXT AS detail,
      s.created_at
    FROM scores s
    JOIN profiles p ON p.id = s.user_id
    JOIN games g ON g.id = s.game_id
    ORDER BY s.created_at DESC
    LIMIT p_limit
  )
  UNION ALL
  (
    SELECT
      'achievement'::TEXT AS activity_type,
      ua.user_id, p.username, p.avatar_url,
      ad.game_id, g.title AS game_title,
      ad.title AS detail,
      ua.unlocked_at AS created_at
    FROM user_achievements ua
    JOIN profiles p ON p.id = ua.user_id
    -- Inner join: an unlock with no matching definition is skipped rather than
    -- rendered as a blank "unlocked  in" ghost row in the activity feed.
    JOIN achievement_defs ad ON ad.id = ua.achievement_id
    LEFT JOIN games g ON g.id = ad.game_id
    ORDER BY ua.unlocked_at DESC
    LIMIT p_limit
  )
  ORDER BY created_at DESC
  LIMIT p_limit;
$$ LANGUAGE sql STABLE;

-- ============================================================
-- Top scores per game (for homepage mini-leaderboards)
-- ============================================================
CREATE OR REPLACE FUNCTION get_top_scores_all_games(p_limit INT DEFAULT 3)
RETURNS TABLE(
  game_id TEXT,
  user_id UUID,
  username TEXT,
  score INT,
  rank BIGINT
) AS $$
  SELECT sub.game_id, sub.user_id, sub.username, sub.score, sub.rank
  FROM (
    SELECT
      s.game_id,
      s.user_id,
      p.username,
      s.score,
      ROW_NUMBER() OVER (PARTITION BY s.game_id ORDER BY s.score DESC) AS rank
    FROM (
      SELECT DISTINCT ON (game_id, user_id) game_id, user_id, score
      FROM scores
      WHERE mode = 'default'
      ORDER BY game_id, user_id, score DESC
    ) s
    JOIN profiles p ON p.id = s.user_id
  ) sub
  WHERE sub.rank <= p_limit
  ORDER BY sub.game_id, sub.rank;
$$ LANGUAGE sql STABLE;

-- ============================================================
-- Seed: games registry
-- ============================================================
INSERT INTO games (id, title, thumbnail_url) VALUES
  ('breakout',    'Breakout',      '/assets/thumbnails/breakout.webp'),
  ('hoverdash',   'HoverDash',     '/hoverdash/og-image.png'),
  ('snake',       'Snake Neo',     '/assets/thumbnails/snake.webp'),
  ('blockstorm',  'BlockStorm',    '/assets/thumbnails/blockstorm.webp'),
  ('solitaire',   'Solitaire',     '/assets/thumbnails/solitaire.webp'),
  ('connect4',    'Connect 4',     '/assets/thumbnails/connect4-thumbnail.webp'),
  ('taprush',     'Tap Rush',      '/assets/thumbnails/taprush.webp'),
  ('axeluga',     'Axeluga',       '/assets/thumbnails/axeluga.webp'),
  ('gravitywell', 'Gravity Well',  '/assets/thumbnails/gravitywell.webp'),
  ('sudoku',      'Sudoku',        '/assets/thumbnails/sudoku.webp'),
  ('manga-match3','Manga Match',   '/assets/thumbnails/manga-match3.webp'),
  ('golden-glyphs','Golden Glyphs','/assets/thumbnails/golden-glyphs.webp'),
  ('one-stroke',  'One Stroke',    '/assets/thumbnails/one-stroke.webp'),
  ('asteroid-storm','Asteroid Storm','/assets/thumbnails/asteroid-storm.webp'),
  ('minesweeper', 'Minesweeper',   '/assets/thumbnails/minesweeper.webp')
ON CONFLICT (id) DO NOTHING;

-- Legacy alias: early builds used 'clickrush' for what is now 'taprush'.
-- The row is left out of the canonical list above; drop it only if you've
-- verified no historical rows depend on it.
-- DELETE FROM games WHERE id = 'clickrush';

-- ============================================================
-- Seed: achievement definitions (for trophy leaderboard tier breakdown)
-- ============================================================
INSERT INTO achievement_defs (id, game_id, title, description, icon, tier, sort_order) VALUES
  -- HoverDash: Bronze (15)
  ('hoverdash-first_flight',     'hoverdash', 'First Flight',      'Play your first game',                '🛫', 'bronze', 1),
  ('hoverdash-getting_warmed_up','hoverdash', 'Getting Warmed Up', 'Play 10 games',                       '🔥', 'bronze', 2),
  ('hoverdash-hundred_club',     'hoverdash', '100 Club',          'Reach 100 meters',                    '🏃', 'bronze', 3),
  ('hoverdash-coin_collector',   'hoverdash', 'Coin Collector',    'Collect 100 coins in one game',       '🪙', 'bronze', 4),
  ('hoverdash-shield_up',        'hoverdash', 'Shield Up',         'Pick up 3 Shields in one game',       '🛡️', 'bronze', 5),
  ('hoverdash-magnet_hands',     'hoverdash', 'Magnet Hands',      'Pick up 3 Magnets in one game',       '🧲', 'bronze', 6),
  ('hoverdash-nitro',            'hoverdash', 'Nitro',             'Pick up 3 Boosts in one game',        '⚡', 'bronze', 7),
  ('hoverdash-wave_rider',       'hoverdash', 'Wave Rider',        'Clear Wave 3',                        '🌊', 'bronze', 8),
  ('hoverdash-close_call',       'hoverdash', 'Close Call',        'Get 3 Near Misses in one game',       '😬', 'bronze', 9),
  ('hoverdash-pad_surfer',       'hoverdash', 'Pad Surfer',        'Hit 3 Boost Pads in one game',        '🏄', 'bronze', 10),
  ('hoverdash-shield_wall',      'hoverdash', 'Shield Wall',       'Pick up 100 Shields total',           '🧱', 'bronze', 11),
  ('hoverdash-magnet_master',    'hoverdash', 'Magnet Master',     'Pick up 100 Magnets total',           '🧲', 'bronze', 12),
  ('hoverdash-boost_junkie',     'hoverdash', 'Boost Junkie',      'Pick up 100 Boosts total',            '🔥', 'bronze', 13),
  ('hoverdash-ramp_rat',         'hoverdash', 'Ramp Rat',          'Ride 200 ramps total',                '🛹', 'bronze', 14),
  ('hoverdash-wave_5',           'hoverdash', 'Wave 5',            'Clear Wave 7',                        '🌊', 'bronze', 15),
  -- HoverDash: Silver (10)
  ('hoverdash-veteran_pilot',    'hoverdash', 'Veteran Pilot',     'Play 100 games',                      '⭐', 'silver', 16),
  ('hoverdash-addicted',         'hoverdash', 'Addicted',          'Play 500 games',                      '🎮', 'silver', 17),
  ('hoverdash-one_k_runner',     'hoverdash', '1K Runner',         'Reach 2,000 meters',                  '🚀', 'silver', 18),
  ('hoverdash-treasure_hunter',  'hoverdash', 'Treasure Hunter',   'Collect 1,000 coins in one game',     '💰', 'silver', 19),
  ('hoverdash-coin_hoarder',     'hoverdash', 'Coin Hoarder',      'Collect 25,000 coins total',          '🏦', 'silver', 20),
  ('hoverdash-near_miss_king',   'hoverdash', 'Near Miss King',    '20 near misses in one game',          '😎', 'silver', 21),
  ('hoverdash-spin_doctor',      'hoverdash', 'Spin Doctor',       '30 barrel rolls in one game',         '🌀', 'silver', 22),
  ('hoverdash-speed_demon',      'hoverdash', 'Speed Demon',       'Reach max speed',                     '🏎️', 'silver', 23),
  ('hoverdash-bulldozer',        'hoverdash', 'Bulldozer',         'Smash 15 obstacles with Boost',       '🚜', 'silver', 24),
  ('hoverdash-laser_dancer',     'hoverdash', 'Laser Dancer',      'Dodge 10 sweep lasers in one game',   '💃', 'silver', 25),
  -- HoverDash: Gold (5)
  ('hoverdash-untouchable',      'hoverdash', 'Untouchable',       'Reach 1,000m without a shield hit',   '👻', 'gold', 26),
  ('hoverdash-five_k_legend',    'hoverdash', '5K Legend',         'Reach 5,000 meters',                  '🏆', 'gold', 27),
  ('hoverdash-combo_demon',      'hoverdash', 'Combo Demon',       'Reach x10 combo',                     '🔗', 'gold', 28),
  ('hoverdash-wave_10',          'hoverdash', 'Wave 10',           'Clear Wave 12',                       '⚡', 'gold', 29),
  ('hoverdash-score_crusher',    'hoverdash', 'Score Crusher',     'Reach 25,000 total score',            '💯', 'gold', 30),
  -- HoverDash: Platinum (1)
  ('hoverdash-hover_master',     'hoverdash', 'Hover Master',      'Unlock all 30 other trophies',        '👑', 'platinum', 31),

  -- Breakout: Bronze (15)
  ('breakout-first_blood',       'breakout', 'First Blood',        'Destroy your first brick',            '🧱', 'bronze', 1),
  ('breakout-level_1',           'breakout', 'Level 1 Clear',      'Clear level 1',                       '⭐', 'bronze', 2),
  ('breakout-power_player',      'breakout', 'Power Player',       'Collect a power-up',                  '⚡', 'bronze', 3),
  ('breakout-wide_angle',        'breakout', 'Wide Angle',         'Use wide paddle',                     '🟢', 'bronze', 4),
  ('breakout-trigger_happy',     'breakout', 'Trigger Happy',      'Use laser cannons',                   '🔫', 'bronze', 5),
  ('breakout-safety_first',      'breakout', 'Safety First',       'Use floor shield',                    '🛡️', 'bronze', 6),
  ('breakout-ball_frenzy',       'breakout', 'Ball Frenzy',        'Get multiball',                       '🎱', 'bronze', 7),
  ('breakout-extra_life',        'breakout', 'Extra Life',         'Collect a 1-UP',                      '❤️', 'bronze', 8),
  ('breakout-score_5k',          'breakout', 'Score 5K',           'Reach 5,000 points',                  '💰', 'bronze', 9),
  ('breakout-score_10k',         'breakout', 'Score 10K',          'Reach 10,000 points',                 '💰', 'bronze', 10),
  ('breakout-brick_layer',       'breakout', 'Brick Layer',        'Destroy 100 bricks total',            '🧱', 'bronze', 11),
  ('breakout-level_3',           'breakout', 'Level 3',            'Reach level 3',                       '🏁', 'bronze', 12),
  ('breakout-combo_5',           'breakout', 'Combo x5',           'Get a 5-brick combo',                 '🔥', 'bronze', 13),
  ('breakout-neon_novice',       'breakout', 'Neon Novice',        'Play 5 games',                        '🎮', 'bronze', 14),
  ('breakout-quick_clear',       'breakout', 'Quick Clear',        'Clear a level in under 45s',          '⏱️', 'bronze', 15),
  -- Breakout: Silver (10)
  ('breakout-halfway',           'breakout', 'Halfway',            'Reach level 5',                       '🌟', 'silver', 16),
  ('breakout-score_25k',         'breakout', 'Score 25K',          'Reach 25,000 points',                 '💰', 'silver', 17),
  ('breakout-brick_master',      'breakout', 'Brick Master',       'Destroy 500 bricks total',            '🧱', 'silver', 18),
  ('breakout-flawless',          'breakout', 'Flawless',           'Clear a level with no deaths',        '💎', 'silver', 19),
  ('breakout-laser_show',        'breakout', 'Laser Show',         'Destroy 10 bricks with laser',        '🔴', 'silver', 20),
  ('breakout-triple_threat',     'breakout', 'Triple Threat',      'Have 3 balls active at once',         '🎯', 'silver', 21),
  ('breakout-survivor',          'breakout', 'Survivor',           'Clear 3 levels without dying',        '🛡️', 'silver', 22),
  ('breakout-combo_10',          'breakout', 'Combo x10',          'Get a 10-brick combo',                '🔥', 'silver', 23),
  ('breakout-power_hoarder',     'breakout', 'Power Hoarder',      'Collect 10 power-ups in one game',    '⚡', 'silver', 24),
  ('breakout-marathon',          'breakout', 'Marathon',            'Play 20 games',                       '🏃', 'silver', 25),
  -- Breakout: Gold (5)
  ('breakout-level_10',          'breakout', 'Level 10',            'Reach level 10',                      '🏆', 'gold', 26),
  ('breakout-score_50k',         'breakout', 'Score 50K',           'Reach 50,000 points',                 '💰', 'gold', 27),
  ('breakout-brick_legend',      'breakout', 'Brick Legend',        'Destroy 1,000 bricks total',          '🧱', 'gold', 28),
  ('breakout-untouchable',       'breakout', 'Untouchable',         'Clear 5 levels without dying',        '👻', 'gold', 29),
  ('breakout-neon_god',          'breakout', 'Neon God',            'Beat level 10 "NEON GOD"',            '🔱', 'gold', 30),
  -- Breakout: Platinum (1)
  ('breakout-neon_master',       'breakout', 'Neon Master',         'Unlock all 30 other achievements',    '👑', 'platinum', 31),

  -- Connect 4: Bronze (15)
  ('connect4-first_win',         'connect4', 'First Victory',       'Win your first game',                 '🌟', 'bronze', 1),
  ('connect4-first_game',        'connect4', 'First Move',          'Play your first game',                '🎲', 'bronze', 2),
  ('connect4-win_5',             'connect4', 'On a Roll',           'Win 5 games',                         '🔥', 'bronze', 3),
  ('connect4-play_10',           'connect4', 'Dedicated',           'Play 10 games',                       '🎮', 'bronze', 4),
  ('connect4-beat_lv1',          'connect4', 'Beginner Beaten',     'Beat level 1',                        '🟢', 'bronze', 5),
  ('connect4-beat_lv2',          'connect4', 'Casual Crushed',      'Beat level 2',                        '🔵', 'bronze', 6),
  ('connect4-beat_lv3',          'connect4', 'Challenger',          'Beat level 3',                        '🟡', 'bronze', 7),
  ('connect4-quick_win',         'connect4', 'Speed Demon',         'Win in 7 moves or less',              '⚡', 'bronze', 8),
  ('connect4-streak_3',          'connect4', 'Hot Streak',          'Win 3 games in a row',                '📈', 'bronze', 9),
  ('connect4-lv1_wins_5',        'connect4', 'Beginner Pro',        'Win 5 games on level 1',              '💚', 'bronze', 10),
  ('connect4-lv2_wins_5',        'connect4', 'Casual Pro',          'Win 5 games on level 2',              '💙', 'bronze', 11),
  ('connect4-play_25',           'connect4', 'Regular',             'Play 25 games',                       '🕹️', 'bronze', 12),
  ('connect4-center_king',       'connect4', 'Center King',         'Win 3 games',                         '🎯', 'bronze', 13),
  ('connect4-lv3_wins_3',        'connect4', 'Puzzle Solver',       'Win 3 games on level 3',              '🧩', 'bronze', 14),
  ('connect4-win_10',            'connect4', 'Veteran',             'Win 10 games',                        '⭐', 'bronze', 15),
  -- Connect 4: Silver (10)
  ('connect4-beat_lv4',          'connect4', 'Tactician',           'Beat level 4',                        '🟠', 'silver', 16),
  ('connect4-win_25',            'connect4', 'Master',              'Win 25 games',                        '👑', 'silver', 17),
  ('connect4-play_50',           'connect4', 'Enthusiast',          'Play 50 games',                       '🎯', 'silver', 18),
  ('connect4-streak_5',          'connect4', 'On Fire',             'Win 5 games in a row',                '🔥', 'silver', 19),
  ('connect4-perfect_lv1',       'connect4', 'Perfect Beginner',    'Win 10 games on level 1',             '💚', 'silver', 20),
  ('connect4-lv4_wins_3',        'connect4', 'Thinker',             'Win 3 games on level 4',              '🧠', 'silver', 21),
  ('connect4-play_100',          'connect4', 'Centurion',           'Play 100 games',                      '💯', 'silver', 22),
  ('connect4-all_levels',        'connect4', 'Completionist',       'Beat all 5 levels',                   '🌈', 'silver', 23),
  ('connect4-lv2_wins_10',       'connect4', 'Casual Master',       'Win 10 games on level 2',             '🔵', 'silver', 24),
  ('connect4-quick_win_6',       'connect4', 'Lightning Fast',      'Win in 6 moves or less',              '⏱️', 'silver', 25),
  -- Connect 4: Gold (5)
  ('connect4-beat_lv5',          'connect4', 'AI Slayer',           'Beat level 5 — Expert',               '🔴', 'gold', 26),
  ('connect4-win_50',            'connect4', 'Legend',              'Win 50 games',                        '🏆', 'gold', 27),
  ('connect4-perfect_lv5',       'connect4', 'Ultimate Master',     'Win 5 games on level 5',              '💎', 'gold', 28),
  ('connect4-streak_10',         'connect4', 'Unstoppable',         'Win 10 games in a row',               '🌋', 'gold', 29),
  ('connect4-lv5_wins_10',       'connect4', 'Machine Breaker',     'Win 10 games on level 5',             '🧬', 'gold', 30),
  -- Connect 4: Platinum (1)
  ('connect4-four_master',       'connect4', 'Four Master',         'Unlock all 30 other trophies',        '👑', 'platinum', 31),

  -- BlockStorm: Bronze (15)
  ('blockstorm-first_piece',     'blockstorm', 'First Piece',     'Place your first piece',              '🧩', 'bronze', 1),
  ('blockstorm-first_clear',     'blockstorm', 'First Clear',     'Clear your first line',               '✨', 'bronze', 2),
  ('blockstorm-play_5',          'blockstorm', 'Getting Started', 'Play 5 games',                        '🎮', 'bronze', 3),
  ('blockstorm-score_1k',        'blockstorm', 'Score 1K',        'Reach 1,000 points',                  '💰', 'bronze', 4),
  ('blockstorm-double_up',       'blockstorm', 'Double Up',       'Clear a double',                      '2️⃣', 'bronze', 5),
  ('blockstorm-triple_threat',   'blockstorm', 'Triple Threat',   'Clear a triple',                      '3️⃣', 'bronze', 6),
  ('blockstorm-level_3',         'blockstorm', 'Level 3',         'Reach level 3',                       '⭐', 'bronze', 7),
  ('blockstorm-combo_3',         'blockstorm', 'Combo x3',        'Get a 3-hit combo',                   '🔥', 'bronze', 8),
  ('blockstorm-sprint_finish',   'blockstorm', 'Sprint Finish',   'Complete a Sprint game',              '🏁', 'bronze', 9),
  ('blockstorm-hard_dropper',    'blockstorm', 'Hard Dropper',    '50 hard drops total',                 '⬇️', 'bronze', 10),
  ('blockstorm-lines_50',        'blockstorm', '50 Lines',        'Clear 50 lines total',                '📊', 'bronze', 11),
  ('blockstorm-score_5k',        'blockstorm', 'Score 5K',        'Reach 5,000 points',                  '💰', 'bronze', 12),
  ('blockstorm-pieces_100',      'blockstorm', 'Century',         'Place 100 pieces total',              '🧱', 'bronze', 13),
  ('blockstorm-t_spin_novice',   'blockstorm', 'T-Spin Novice',   'Perform your first T-spin',           '🌀', 'bronze', 14),
  ('blockstorm-play_10',         'blockstorm', 'Regular',         'Play 10 games',                       '🕹️', 'bronze', 15),
  -- BlockStorm: Silver (10)
  ('blockstorm-tetris_first',    'blockstorm', 'TETRIS!',         'Clear 4 lines at once',               '4️⃣', 'silver', 16),
  ('blockstorm-score_25k',       'blockstorm', 'Score 25K',       'Reach 25,000 points',                 '💰', 'silver', 17),
  ('blockstorm-level_5',         'blockstorm', 'Level 5',         'Reach level 5',                       '🌟', 'silver', 18),
  ('blockstorm-combo_5',         'blockstorm', 'Combo x5',        'Get a 5-hit combo',                   '🔥', 'silver', 19),
  ('blockstorm-play_25',         'blockstorm', 'Dedicated',       'Play 25 games',                       '🎮', 'silver', 20),
  ('blockstorm-lines_200',       'blockstorm', '200 Lines',       'Clear 200 lines total',               '📊', 'silver', 21),
  ('blockstorm-sprint_3min',     'blockstorm', 'Speed Runner',    'Complete Sprint under 3 min',         '⏱️', 'silver', 22),
  ('blockstorm-t_spin_double',   'blockstorm', 'T-Spin Double',   'Perform a T-spin double',             '🌀', 'silver', 23),
  ('blockstorm-pieces_500',      'blockstorm', 'Piece Master',    'Place 500 pieces total',              '🧱', 'silver', 24),
  ('blockstorm-marathon_10',     'blockstorm', 'Marathon 10',     'Reach level 10 in Marathon',          '🏆', 'silver', 25),
  -- BlockStorm: Gold (5)
  ('blockstorm-score_50k',       'blockstorm', 'Score 50K',       'Reach 50,000 points',                 '💎', 'gold', 26),
  ('blockstorm-tetris_3',        'blockstorm', 'Tetris Machine',  'Get 3 Tetrises in one game',          '🔱', 'gold', 27),
  ('blockstorm-combo_8',         'blockstorm', 'Combo King',      'Get an 8-hit combo',                  '🔥', 'gold', 28),
  ('blockstorm-sprint_2min',     'blockstorm', 'Sprint Legend',   'Complete Sprint under 2 min',         '⚡', 'gold', 29),
  ('blockstorm-t_spin_triple',   'blockstorm', 'T-Spin Master',   'Perform a T-spin triple',             '🌀', 'gold', 30),
  -- BlockStorm: Platinum (1)
  ('blockstorm-block_master',    'blockstorm', 'Block Master',    'Unlock all 30 other trophies',        '👑', 'platinum', 31),
  -- Gravity Well: Bronze (15)
  ('gravitywell-first_void',     'gravitywell', 'First Void',      'Play your first game',                '🕳️', 'bronze', 1),
  ('gravitywell-hungry',         'gravitywell', 'Hungry',          'Absorb 10 particles in one game',     '😋', 'bronze', 2),
  ('gravitywell-mass_up',        'gravitywell', 'Mass Up',         'Reach 1,000 mass',                    '⚫', 'bronze', 3),
  ('gravitywell-score_500',      'gravitywell', 'Star Dust',       'Score 500 points',                    '✨', 'bronze', 4),
  ('gravitywell-dark_energy',    'gravitywell', 'Dark Energy',     'Reach Wave 2',                        '🌀', 'bronze', 5),
  ('gravitywell-golden_touch',   'gravitywell', 'Golden Touch',    'Absorb a golden orb',                 '⭐', 'bronze', 6),
  ('gravitywell-nova_catch',     'gravitywell', 'Nova Catch',      'Absorb a supernova',                  '💫', 'bronze', 7),
  ('gravitywell-tough_void',     'gravitywell', 'Tough Void',      'Survive a hit',                       '💪', 'bronze', 8),
  ('gravitywell-regular',        'gravitywell', 'Regular',         'Play 10 games',                       '🔄', 'bronze', 9),
  ('gravitywell-glutton',        'gravitywell', 'Glutton',         'Absorb 50 particles in one game',     '🌑', 'bronze', 10),
  ('gravitywell-score_2k',       'gravitywell', 'Cosmic Dust',     'Score 2,000 points',                  '🌌', 'bronze', 11),
  ('gravitywell-neutron',        'gravitywell', 'Neutron Burst',   'Reach Wave 3',                        '⚡', 'bronze', 12),
  ('gravitywell-gold_rush',      'gravitywell', 'Gold Rush',       'Absorb 5 golden orbs in one game',    '🏆', 'bronze', 13),
  ('gravitywell-heavy',          'gravitywell', 'Heavy',           'Reach 2,000 mass',                    '🪨', 'bronze', 14),
  ('gravitywell-dedicated',      'gravitywell', 'Dedicated',       'Play 25 games',                       '🎯', 'bronze', 15),
  -- Gravity Well: Silver (10)
  ('gravitywell-maelstrom',      'gravitywell', 'Maelstrom',       'Reach Wave 4',                        '🌪️', 'silver', 16),
  ('gravitywell-score_5k',       'gravitywell', 'Star Collector',  'Score 5,000 points',                  '🌟', 'silver', 17),
  ('gravitywell-absorb_100',     'gravitywell', 'Mass Eater',      'Absorb 100 particles in one game',    '🕳️', 'silver', 18),
  ('gravitywell-veteran',        'gravitywell', 'Veteran',         'Play 50 games',                       '🎖️', 'silver', 19),
  ('gravitywell-score_10k',      'gravitywell', 'Nebula',          'Score 10,000 points',                 '🌈', 'silver', 20),
  ('gravitywell-nova_3',         'gravitywell', 'Nova Hunter',     'Absorb 3 supernovas in one game',     '💥', 'silver', 21),
  ('gravitywell-max_mass',       'gravitywell', 'Critical Mass',   'Reach maximum mass (4,500)',           '🔮', 'silver', 22),
  ('gravitywell-horizon',        'gravitywell', 'Event Horizon',   'Reach Wave 5',                        '🌊', 'silver', 23),
  ('gravitywell-addict',         'gravitywell', 'Addicted',        'Play 100 games',                      '🎮', 'silver', 24),
  ('gravitywell-score_15k',      'gravitywell', 'Galaxy',          'Score 15,000 points',                 '🌠', 'silver', 25),
  -- Gravity Well: Gold (5)
  ('gravitywell-score_25k',      'gravitywell', 'Quasar',          'Score 25,000 points',                 '☀️', 'gold', 26),
  ('gravitywell-absorb_200',     'gravitywell', 'Devourer',        'Absorb 200 particles in one game',    '👾', 'gold', 27),
  ('gravitywell-score_50k',      'gravitywell', 'Supermassive',    'Score 40,000 points',                 '🏅', 'gold', 28),
  ('gravitywell-obsessed',       'gravitywell', 'Obsessed',        'Play 150 games',                      '💎', 'gold', 29),
  ('gravitywell-perfect_waves',  'gravitywell', 'Untouched',       'Reach Wave 3 without taking damage',  '👻', 'gold', 30),
  -- Gravity Well: Platinum (1)
  ('gravitywell-gravity_master', 'gravitywell', 'Gravity Master',  'Unlock all 30 other trophies',        '👑', 'platinum', 31),

  -- Sudoku: Bronze (15)
  ('sudoku-first_win',        'sudoku', 'First Win',        'Complete your first puzzle',              '🌟', 'bronze', 1),
  ('sudoku-easy_5',           'sudoku', 'Easy Does It',     'Complete 5 Easy puzzles',                '🔢', 'bronze', 2),
  ('sudoku-medium_first',     'sudoku', 'Stepping Up',      'Complete a Medium puzzle',               '📈', 'bronze', 3),
  ('sudoku-hard_first',       'sudoku', 'Brave Soul',       'Complete a Hard puzzle',                 '💪', 'bronze', 4),
  ('sudoku-no_notes',         'sudoku', 'Pure Logic',       'Win without using pencil notes',         '🧠', 'bronze', 5),
  ('sudoku-speed_10',         'sudoku', 'Under 10',         'Complete Easy in under 10 minutes',      '⏱️', 'bronze', 6),
  ('sudoku-play_10',          'sudoku', 'Regular',          'Complete 10 puzzles',                    '🎮', 'bronze', 7),
  ('sudoku-flawless_easy',    'sudoku', 'Flawless Easy',    'Complete Easy with zero mistakes',       '💎', 'bronze', 8),
  ('sudoku-streak_3',         'sudoku', 'Hat Trick',        'Win 3 games in a row',                   '🎩', 'bronze', 9),
  ('sudoku-one_mistake',      'sudoku', 'Close Call',       'Win with exactly 1 mistake',             '😅', 'bronze', 10),
  ('sudoku-all_difficulties', 'sudoku', 'All Rounder',      'Complete each difficulty at least once',  '🎯', 'bronze', 11),
  ('sudoku-easy_15',          'sudoku', 'Easy Street',      'Complete 15 Easy puzzles',               '🛤️', 'bronze', 12),
  ('sudoku-note_taker',       'sudoku', 'Note Taker',       'Use pencil notes in 10 games',           '✏️', 'bronze', 13),
  ('sudoku-speed_5_easy',     'sudoku', 'Speed Demon',      'Complete Easy in under 5 minutes',       '⚡', 'bronze', 14),
  ('sudoku-total_25',         'sudoku', 'Puzzle Fan',       'Complete 25 puzzles',                    '🧩', 'bronze', 15),
  ('sudoku-daily_first',      'sudoku', 'Daily Debut',      'Complete your first Daily',              '📅', 'bronze', 32),
  ('sudoku-daily_3',          'sudoku', 'Three-Peat',       '3-day Daily streak',                     '📆', 'bronze', 33),
  -- Sudoku: Silver (11)
  ('sudoku-medium_10',        'sudoku', 'Medium Master',    'Complete 10 Medium puzzles',             '🏅', 'silver', 16),
  ('sudoku-hard_5',           'sudoku', 'Hard Hitter',      'Complete 5 Hard puzzles',                '🔥', 'silver', 17),
  ('sudoku-flawless_medium',  'sudoku', 'Flawless Medium',  'Complete Medium with zero mistakes',     '💎', 'silver', 18),
  ('sudoku-total_50',         'sudoku', 'Dedicated',        'Complete 50 puzzles',                    '⭐', 'silver', 19),
  ('sudoku-speed_15_med',     'sudoku', 'Quick Thinker',    'Complete Medium under 15 minutes',       '🚀', 'silver', 20),
  ('sudoku-speed_30_hard',    'sudoku', 'Hard & Fast',      'Complete Hard under 30 minutes',         '💨', 'silver', 21),
  ('sudoku-streak_5',         'sudoku', 'On Fire',          'Win 5 games in a row',                   '🔥', 'silver', 22),
  ('sudoku-total_100',        'sudoku', 'Century',          'Complete 100 puzzles',                   '💯', 'silver', 23),
  ('sudoku-hard_10',          'sudoku', 'Hardened',         'Complete 10 Hard puzzles',               '🗿', 'silver', 24),
  ('sudoku-no_notes_medium',  'sudoku', 'Pure Medium',      'Win Medium without pencil notes',        '🧠', 'silver', 25),
  ('sudoku-daily_7',          'sudoku', 'Weekly Ritual',    '7-day Daily streak',                     '🗓️', 'silver', 34),
  -- Sudoku: Gold (6)
  ('sudoku-flawless_hard',    'sudoku', 'Flawless Hard',    'Complete Hard with zero mistakes',       '👑', 'gold', 26),
  ('sudoku-speed_10_hard',    'sudoku', 'Hard Sprint',      'Complete Hard under 10 minutes',         '⚡', 'gold', 27),
  ('sudoku-total_200',        'sudoku', 'Puzzle Addict',    'Complete 200 puzzles',                   '🏆', 'gold', 28),
  ('sudoku-streak_10',        'sudoku', 'Unstoppable',      'Win 10 games in a row',                  '🌟', 'gold', 29),
  ('sudoku-speed_3_easy',     'sudoku', 'Lightning',        'Complete Easy under 3 minutes',          '⚡', 'gold', 30),
  ('sudoku-daily_30',         'sudoku', 'Monthly Devotion', '30-day Daily streak',                    '📆', 'gold', 35),
  -- Sudoku: Platinum (1)
  ('sudoku-sudoku_master',    'sudoku', 'Sudoku Master',    'Unlock all 34 other trophies',           '👑', 'platinum', 31),

  -- Axeluga: Bronze (15)
  ('axeluga-first-blood',        'axeluga', 'First Blood',         'Defeat your first enemy',                 '💥', 'bronze', 1),
  ('axeluga-deep-space-clear',   'axeluga', 'Deep Space Explorer', 'Clear World 1',                           '🌌', 'bronze', 2),
  ('axeluga-station-clear',      'axeluga', 'Station Breacher',    'Clear World 2',                           '🛸', 'bronze', 3),
  ('axeluga-core-clear',         'axeluga', 'Core Runner',         'Clear World 3',                           '⚡', 'bronze', 4),
  ('axeluga-atmosphere-clear',   'axeluga', 'Sky Piercer',         'Clear World 4',                           '☁️', 'bronze', 5),
  ('axeluga-city-clear',         'axeluga', 'City Liberator',      'Clear World 5',                           '🏙️', 'bronze', 6),
  ('axeluga-score-50k',          'axeluga', 'Getting Started',     'Reach 50,000 points',                     '⭐', 'bronze', 7),
  ('axeluga-score-100k',         'axeluga', 'Six Figures',         'Reach 100,000 points',                    '🔥', 'bronze', 8),
  ('axeluga-combo-5',            'axeluga', 'Combo Starter',       'Achieve a 5x combo',                      '🔗', 'bronze', 9),
  ('axeluga-first-bomb',         'axeluga', 'Bomb Away!',          'Use your first bomb',                     '💣', 'bronze', 10),
  ('axeluga-first-boss',         'axeluga', 'Boss Encounter',      'Defeat your first boss',                  '👾', 'bronze', 11),
  ('axeluga-power-up-collect',   'axeluga', 'Armed Up',            'Collect 10 power-ups in one run',         '🎁', 'bronze', 12),
  ('axeluga-weapon-max',         'axeluga', 'Fully Loaded',        'Reach weapon level 5',                    '🔫', 'bronze', 13),
  ('axeluga-shield-save',        'axeluga', 'Shield Hero',         'Absorb a hit with shield',                '🛡️', 'bronze', 14),
  ('axeluga-asteroid-hunter',    'axeluga', 'Space Debris',        'Destroy 20 asteroids in one run',         '☄️', 'bronze', 15),
  -- Axeluga: Silver (10)
  ('axeluga-galaxy-savior',      'axeluga', 'Galaxy Savior',       'Clear all 5 worlds',                      '🌟', 'silver', 16),
  ('axeluga-score-250k',         'axeluga', 'Quarter Million',     'Reach 250,000 points',                    '💎', 'silver', 17),
  ('axeluga-combo-master',       'axeluga', 'Combo Master',        'Achieve a 10x combo',                     '⚡', 'silver', 18),
  ('axeluga-medium-clear',       'axeluga', 'Trained Pilot',       'Clear all worlds on Medium',              '🎖️', 'silver', 19),
  ('axeluga-mine-sweeper',       'axeluga', 'Mine Sweeper',        'Destroy 15 mines in one run',             '💀', 'silver', 20),
  ('axeluga-bomb-efficiency',    'axeluga', 'Carpet Bomber',       'Kill 5+ enemies with one bomb',           '🎯', 'silver', 21),
  ('axeluga-no-death-world',     'axeluga', 'Untouchable I',       'Clear a world without taking damage',     '✨', 'silver', 22),
  ('axeluga-boss-no-hit',        'axeluga', 'Dodge Master',        'Defeat a boss without taking damage',     '🎪', 'silver', 23),
  ('axeluga-score-500k',         'axeluga', 'Half Million Club',   'Reach 500,000 points',                    '💰', 'silver', 24),
  ('axeluga-speed-max',          'axeluga', 'Lightspeed',          'Reach max speed level',                   '🚀', 'silver', 25),
  -- Axeluga: Gold (5)
  ('axeluga-hard-clear',         'axeluga', 'Ace Pilot',           'Clear all worlds on Hard',                '🏆', 'gold', 26),
  ('axeluga-score-1m',           'axeluga', 'Millionaire',         'Reach 1,000,000 points',                  '👑', 'gold', 27),
  ('axeluga-no-death-run',       'axeluga', 'Untouchable II',      'Clear all worlds without losing HP',      '💫', 'gold', 28),
  ('axeluga-hard-no-death-world','axeluga', 'Iron Will',           'Clear a world on Hard without damage',    '🔱', 'gold', 29),
  ('axeluga-boss-rage-survivor', 'axeluga', 'Rage Tamer',          'Beat all 5 bosses in rage without damage','🐉', 'gold', 30),
  -- Axeluga: Platinum (1)
  ('axeluga-platinum',           'axeluga', 'Axeluga Platinum',    'Unlock all 30 other trophies',            '⚜️', 'platinum', 31),

  -- Manga Match: Bronze (15)
  ('manga-match3-first_match',    'manga-match3', 'First Bloom',       'Complete your first match',               '🌸', 'bronze', 1),
  ('manga-match3-stage_1',        'manga-match3', 'Academy Student',   'Clear Stage 1',                           '🏫', 'bronze', 2),
  ('manga-match3-stage_5',        'manga-match3', 'Rising Star',       'Clear Stage 5',                           '⭐', 'bronze', 3),
  ('manga-match3-stage_10',       'manga-match3', 'Portal Opener',     'Clear World 1 (Stage 10)',                '🌙', 'bronze', 4),
  ('manga-match3-first_special',  'manga-match3', 'Special Discovery', 'Create your first special tile',          '💎', 'bronze', 5),
  ('manga-match3-first_line',     'manga-match3', 'Line Blast',        'Create a line attack tile',               '⚡', 'bronze', 6),
  ('manga-match3-first_bomb',     'manga-match3', 'Bomber',            'Create a bomb tile',                      '💥', 'bronze', 7),
  ('manga-match3-first_color',    'manga-match3', 'Color Burst',       'Create a color bomb',                     '🌈', 'bronze', 8),
  ('manga-match3-chain_2',        'manga-match3', 'Chain Starter',     'Achieve a 2-chain combo',                 '🔗', 'bronze', 9),
  ('manga-match3-fever_first',    'manga-match3', 'First Fever',       'Activate Fever Mode for the first time',  '🔥', 'bronze', 10),
  ('manga-match3-score_5k',       'manga-match3', 'Point Collector',   'Score 5,000 points in a single stage',    '📊', 'bronze', 11),
  ('manga-match3-clear_50',       'manga-match3', 'Tile Sweeper',      'Clear 50 tiles in a single stage',        '🧹', 'bronze', 12),
  ('manga-match3-stars_10',       'manga-match3', 'Star Gazer',        'Earn 10 stars total',                     '✨', 'bronze', 13),
  ('manga-match3-daily_first',    'manga-match3', 'Daily Player',      'Complete your first daily challenge',      '📅', 'bronze', 14),
  ('manga-match3-coins_500',      'manga-match3', 'Coin Collector',    'Accumulate 500 coins',                    '🪙', 'bronze', 15),
  -- Manga Match: Silver (10)
  ('manga-match3-stage_20',       'manga-match3', 'Portal Guardian',   'Clear World 2 (Stage 20)',                '🏯', 'silver', 16),
  ('manga-match3-chain_4',        'manga-match3', 'Chain Master',      'Achieve a 4-chain combo',                 '⛓️', 'silver', 17),
  ('manga-match3-score_10k',      'manga-match3', 'High Scorer',       'Score 10,000 points in a single stage',   '🏆', 'silver', 18),
  ('manga-match3-three_stars',    'manga-match3', 'Perfectionist',     'Get 3 stars on any stage',                '🌟', 'silver', 19),
  ('manga-match3-stars_30',       'manga-match3', 'Star Hunter',       'Earn 30 stars total',                     '💫', 'silver', 20),
  ('manga-match3-ink_clear_20',   'manga-match3', 'Ink Eraser',        'Clear 20 ink obstacles total',            '🖋️', 'silver', 21),
  ('manga-match3-locks_break_15', 'manga-match3', 'Locksmith',         'Break 15 locks total',                    '🔓', 'silver', 22),
  ('manga-match3-fever_5',        'manga-match3', 'Fever Addict',      'Activate Fever Mode 5 times',             '🔥', 'silver', 23),
  ('manga-match3-daily_streak_3', 'manga-match3', 'Dedicated',         'Reach a 3-day daily challenge streak',    '📆', 'silver', 24),
  ('manga-match3-powerup_use_5',  'manga-match3', 'Power User',        'Use 5 power-ups total',                   '⚗️', 'silver', 25),
  -- Manga Match: Gold (5)
  ('manga-match3-stage_30',       'manga-match3', 'Final Panel',       'Clear all 30 stages',                     '👑', 'gold', 26),
  ('manga-match3-chain_6',        'manga-match3', 'Chain Demon',       'Achieve a 6-chain combo',                 '💀', 'gold', 27),
  ('manga-match3-score_20k',      'manga-match3', 'Score Legend',      'Score 20,000 points in a single stage',   '🎌', 'gold', 28),
  ('manga-match3-stars_90',       'manga-match3', 'Star Master',       'Earn 90 stars (all stages 3-star)',       '🌠', 'gold', 29),
  ('manga-match3-daily_streak_7', 'manga-match3', 'Weekly Warrior',    'Reach a 7-day daily challenge streak',    '🗓️', 'gold', 30),
  -- Manga Match: Platinum (1)
  ('manga-match3-manga_master',   'manga-match3', 'Manga Master',      'Unlock all other trophies',               '🏅', 'platinum', 31),

  -- ============================================================
  -- Golden Glyphs: Bronze (15)
  -- ============================================================
  ('golden-glyphs-ach_first_win',      'golden-glyphs', 'First Steps',      'Complete your first level',               '🏛️', 'bronze', 1),
  ('golden-glyphs-ach_win_5',          'golden-glyphs', 'Getting Started',  'Complete 5 levels',                       '📜', 'bronze', 2),
  ('golden-glyphs-ach_win_10',         'golden-glyphs', 'Apprentice',       'Complete 10 levels',                      '🎓', 'bronze', 3),
  ('golden-glyphs-ach_stars_10',       'golden-glyphs', 'Star Collector',   'Earn 10 stars',                           '⭐', 'bronze', 4),
  ('golden-glyphs-ach_stars_30',       'golden-glyphs', 'Shiny!',           'Earn 30 stars',                           '✨', 'bronze', 5),
  ('golden-glyphs-ach_visit_shop',     'golden-glyphs', 'Window Shopper',   'Visit the shop',                          '🛒', 'bronze', 6),
  ('golden-glyphs-ach_first_cosmetic', 'golden-glyphs', 'New Look',         'Buy your first cosmetic',                 '🎨', 'bronze', 7),
  ('golden-glyphs-ach_gold_500',       'golden-glyphs', 'Pocket Change',    'Earn 500 gold total',                     '🪙', 'bronze', 8),
  ('golden-glyphs-ach_gold_2000',      'golden-glyphs', 'Piggy Bank',       'Earn 2,000 gold total',                   '🐷', 'bronze', 9),
  ('golden-glyphs-ach_daily_1',        'golden-glyphs', 'Daily Player',     'Complete a daily challenge',               '📅', 'bronze', 10),
  ('golden-glyphs-ach_3star_1',        'golden-glyphs', 'Quick Thinker',    'Get 3 stars on a level',                  '💡', 'bronze', 11),
  ('golden-glyphs-ach_3star_10',       'golden-glyphs', 'Speed Demon',      'Get 3 stars on 10 levels',                '⚡', 'bronze', 12),
  ('golden-glyphs-ach_time_attack',    'golden-glyphs', 'Time Rookie',      'Play Time Attack',                        '⏱️', 'bronze', 13),
  ('golden-glyphs-ach_use_hint',       'golden-glyphs', 'Hint Hunter',      'Use a hint',                              '🔍', 'bronze', 14),
  ('golden-glyphs-ach_change_trail',   'golden-glyphs', 'Fashionista',      'Equip a trail',                           '💃', 'bronze', 15),
  -- Golden Glyphs: Silver (10)
  ('golden-glyphs-ach_win_50',         'golden-glyphs', 'Veteran',          'Complete 50 levels',                      '🗡️', 'silver', 16),
  ('golden-glyphs-ach_stars_100',      'golden-glyphs', 'Star Hoarder',     'Earn 100 stars',                          '🌟', 'silver', 17),
  ('golden-glyphs-ach_gold_5000',      'golden-glyphs', 'Gold Rush',        'Earn 5,000 gold total',                   '💰', 'silver', 18),
  ('golden-glyphs-ach_streak_7',       'golden-glyphs', 'Dedicated',        'Complete 7 daily challenges in a row',    '🔥', 'silver', 19),
  ('golden-glyphs-ach_easy_perfect',   'golden-glyphs', 'Easy Peasy',       'Get 3 stars on all Easy levels',          '🥉', 'silver', 20),
  ('golden-glyphs-ach_medium_perfect', 'golden-glyphs', 'Medium Rare',      'Get 3 stars on all Medium levels',        '🥈', 'silver', 21),
  ('golden-glyphs-ach_ta_2000',        'golden-glyphs', 'Time Crusher',     'Score 2,000 in Time Attack',              '💥', 'silver', 22),
  ('golden-glyphs-ach_own_10',         'golden-glyphs', 'Collector',        'Own 10 cosmetics',                        '👑', 'silver', 23),
  ('golden-glyphs-ach_change_theme',   'golden-glyphs', 'Trendsetter',      'Equip a theme',                           '🎭', 'silver', 24),
  ('golden-glyphs-ach_spend_5000',     'golden-glyphs', 'Big Spender',      'Spend 5,000 gold total',                  '💸', 'silver', 25),
  -- Golden Glyphs: Gold (5)
  ('golden-glyphs-ach_hard_perfect',   'golden-glyphs', 'Hard as Nails',    'Get 3 stars on all Hard levels',          '💎', 'gold', 26),
  ('golden-glyphs-ach_arcane_perfect', 'golden-glyphs', 'Arcane Master',    'Get 3 stars on all Arcane levels',        '🔮', 'gold', 27),
  ('golden-glyphs-ach_win_100',        'golden-glyphs', 'Completionist',    'Complete all 100 campaign levels',        '🏆', 'gold', 28),
  ('golden-glyphs-ach_ta_10000',       'golden-glyphs', 'Time Lord',        'Score 10,000 in Time Attack',             '⌛', 'gold', 29),
  ('golden-glyphs-ach_daily_30',       'golden-glyphs', 'Loyal Player',     'Complete 30 daily challenges',            '📆', 'gold', 30),
  -- Golden Glyphs: Platinum (1)
  ('golden-glyphs-ach_platinum',       'golden-glyphs', 'Golden Legend',    'Unlock all other achievements',           '👼', 'platinum', 31),
  -- Asteroid Storm: Bronze (15)
  ('asteroid-storm-first_kill',       'asteroid-storm', 'First Blood',       'Destroy your first asteroid',              '☄️', 'bronze', 1),
  ('asteroid-storm-score_1000',       'asteroid-storm', 'Getting Started',   'Reach 1,000 points',                       '🎯', 'bronze', 2),
  ('asteroid-storm-score_5000',       'asteroid-storm', 'Marksman',          'Reach 5,000 points',                       '🎯', 'bronze', 3),
  ('asteroid-storm-combo_5',          'asteroid-storm', 'Combo Rookie',      'Reach a 5x combo',                         '🔥', 'bronze', 4),
  ('asteroid-storm-first_teleport',   'asteroid-storm', 'Blink',             'Use teleport for the first time',          '⚡', 'bronze', 5),
  ('asteroid-storm-first_powerup',    'asteroid-storm', 'Power Up',          'Pick up your first power-up',              '⬆️', 'bronze', 6),
  ('asteroid-storm-survive_60',       'asteroid-storm', 'Survivor',          'Survive 60 seconds in campaign',           '🛡️', 'bronze', 7),
  ('asteroid-storm-ufo_kill',         'asteroid-storm', 'UFO Down',          'Destroy your first hostile UFO',           '🛸', 'bronze', 8),
  ('asteroid-storm-shield_save',      'asteroid-storm', 'Close Call',        'Shield absorbs a hit',                     '💠', 'bronze', 9),
  ('asteroid-storm-bomb_5',           'asteroid-storm', 'Blast Zone',        'Destroy 5+ asteroids with one bomb',       '💣', 'bronze', 10),
  ('asteroid-storm-mission_1',        'asteroid-storm', 'Enlisted',          'Complete your first challenge mission',    '📋', 'bronze', 11),
  ('asteroid-storm-mission_5',        'asteroid-storm', 'Recruit',           'Complete 5 challenge missions',            '📋', 'bronze', 12),
  ('asteroid-storm-spread_kills_10',  'asteroid-storm', 'Fan Favorite',      'Destroy 10 asteroids with spread shot',   '🔫', 'bronze', 13),
  ('asteroid-storm-homing_kills_10',  'asteroid-storm', 'Lock On',           'Destroy 10 asteroids with homing',        '🔫', 'bronze', 14),
  ('asteroid-storm-railgun_kills_10', 'asteroid-storm', 'Railgunner',        'Destroy 10 asteroids with railgun',       '🔫', 'bronze', 15),
  -- Asteroid Storm: Silver (10)
  ('asteroid-storm-score_25000',      'asteroid-storm', 'Sharpshooter',      'Reach 25,000 points',                      '⭐', 'silver', 16),
  ('asteroid-storm-combo_15',         'asteroid-storm', 'Combo Master',      'Reach a 20x combo',                        '🔥', 'silver', 17),
  ('asteroid-storm-survive_180',      'asteroid-storm', 'Iron Will',         'Survive 5 minutes in campaign',            '🛡️', 'silver', 18),
  ('asteroid-storm-ufo_kills_10',     'asteroid-storm', 'Saucer Slayer',     'Destroy 10 hostile UFOs (career)',         '🛸', 'silver', 19),
  ('asteroid-storm-boss_kill',        'asteroid-storm', 'Titan Slayer',      'Defeat a boss asteroid',                   '👑', 'silver', 20),
  ('asteroid-storm-mission_15',       'asteroid-storm', 'Veteran',           'Complete 15 challenge missions',           '🎖️', 'silver', 21),
  ('asteroid-storm-no_damage_60',     'asteroid-storm', 'Untouchable',       'Survive 90s without taking damage',        '✨', 'silver', 22),
  ('asteroid-storm-asteroids_500',    'asteroid-storm', 'Rock Crusher',      'Destroy 1,000 asteroids (career)',         '💎', 'silver', 23),
  ('asteroid-storm-all_ships',        'asteroid-storm', 'Fleet Commander',   'Play campaign with all 6 ships',           '🚀', 'silver', 24),
  ('asteroid-storm-speed_run',        'asteroid-storm', 'Speed Demon',       'Reach 10,000 points in under 60 seconds', '⏱️', 'silver', 25),
  -- Asteroid Storm: Gold (5)
  ('asteroid-storm-score_100000',     'asteroid-storm', 'Legend',            'Reach 200,000 points',                     '🏆', 'gold', 26),
  ('asteroid-storm-combo_25',         'asteroid-storm', 'Combo God',         'Reach a 35x combo',                        '🔥', 'gold', 27),
  ('asteroid-storm-mission_30',       'asteroid-storm', 'Mission Complete',  'Complete all 30 challenge missions',       '🏅', 'gold', 28),
  ('asteroid-storm-survive_300',      'asteroid-storm', 'Endurance',         'Survive 8 minutes in campaign',            '🛡️', 'gold', 29),
  ('asteroid-storm-asteroids_2000',   'asteroid-storm', 'Asteroid Annihilator','Destroy 5,000 asteroids (career)',       '💎', 'gold', 30),
  -- Asteroid Storm: Platinum (1)
  ('asteroid-storm-platinum',         'asteroid-storm', 'Storm Chaser',      'Unlock all 30 trophies',                   '🌟', 'platinum', 31),

  -- Minesweeper: Bronze (15)
  ('minesweeper-first_win',       'minesweeper', 'First Clear',         'Win your first game',                 '🏆', 'bronze', 1),
  ('minesweeper-easy_clear',      'minesweeper', 'Easy Peasy',          'Win on Easy',                         '🟢', 'bronze', 2),
  ('minesweeper-medium_clear',    'minesweeper', 'Stepping Up',         'Win on Medium',                       '🟡', 'bronze', 3),
  ('minesweeper-hard_clear',      'minesweeper', 'Brave Heart',         'Win on Hard',                         '🔴', 'bronze', 4),
  ('minesweeper-first_flag',      'minesweeper', 'Red Flag',            'Place your first flag',               '🚩', 'bronze', 5),
  ('minesweeper-daily_first',     'minesweeper', 'Daily Debut',         'Complete your first Daily',           '📅', 'bronze', 6),
  ('minesweeper-games_10',        'minesweeper', 'Getting Started',     'Play 10 games',                       '🎮', 'bronze', 7),
  ('minesweeper-games_25',        'minesweeper', 'Regular',             'Play 25 games',                       '🕹️', 'bronze', 8),
  ('minesweeper-wins_5',          'minesweeper', 'Handful',             'Win 5 games',                         '🖐️', 'bronze', 9),
  ('minesweeper-wins_10',         'minesweeper', 'Double Digits',       'Win 10 games',                        '🔟', 'bronze', 10),
  ('minesweeper-streak_3',        'minesweeper', 'Hat Trick',           'Win 3 games in a row',                '🎩', 'bronze', 11),
  ('minesweeper-cascade_20',      'minesweeper', 'Chain Reaction',      'Reveal 20+ cells in one click',       '💥', 'bronze', 12),
  ('minesweeper-speed_easy_60',   'minesweeper', 'Quick Clear',         'Win Easy under 60 seconds',           '💨', 'bronze', 13),
  ('minesweeper-daily_3',         'minesweeper', 'Three-Peat',          '3-day Daily streak',                  '📆', 'bronze', 14),
  ('minesweeper-endurance',       'minesweeper', 'Patience',            'Win a game over 5 minutes',           '🐢', 'bronze', 15),
  -- Minesweeper: Silver (10)
  ('minesweeper-speed_easy_30',   'minesweeper', 'Speed Demon',         'Win Easy under 30 seconds',           '⚡', 'silver', 16),
  ('minesweeper-speed_med_120',   'minesweeper', 'Efficient Sweep',     'Win Medium under 2 minutes',          '🧹', 'silver', 17),
  ('minesweeper-no_flags',        'minesweeper', 'Flagless Victory',    'Win without placing any flags',       '🎯', 'silver', 18),
  ('minesweeper-games_50',        'minesweeper', 'Dedicated',           'Play 50 games',                       '🎖️', 'silver', 19),
  ('minesweeper-games_100',       'minesweeper', 'Centurion',           'Play 100 games',                      '💯', 'silver', 20),
  ('minesweeper-wins_25',         'minesweeper', 'Sharpshooter',        'Win 25 games',                        '🎯', 'silver', 21),
  ('minesweeper-streak_5',        'minesweeper', 'On Fire',             'Win 5 games in a row',                '🔥', 'silver', 22),
  ('minesweeper-all_modes',       'minesweeper', 'Well Rounded',        'Win on all three difficulties',       '🌐', 'silver', 23),
  ('minesweeper-daily_7',         'minesweeper', 'Weekly Ritual',       '7-day Daily streak',                  '🗓️', 'silver', 24),
  ('minesweeper-cascade_40',      'minesweeper', 'Avalanche',           'Reveal 40+ cells in one click',       '🌊', 'silver', 25),
  -- Minesweeper: Gold (5)
  ('minesweeper-speed_easy_15',   'minesweeper', 'Lightning',           'Win Easy under 15 seconds',           '⚡', 'gold', 26),
  ('minesweeper-speed_hard_300',  'minesweeper', 'Hard & Fast',         'Win Hard under 5 minutes',            '🏎️', 'gold', 27),
  ('minesweeper-wins_100',        'minesweeper', 'Mine Master',         'Win 100 games',                       '👑', 'gold', 28),
  ('minesweeper-streak_10',       'minesweeper', 'Unstoppable',         'Win 10 games in a row',               '⭐', 'gold', 29),
  ('minesweeper-daily_30',        'minesweeper', 'Monthly Devotion',    '30-day Daily streak',                 '📆', 'gold', 30),
  -- Minesweeper: Platinum (1)
  ('minesweeper-completionist',   'minesweeper', 'Completionist',       'Unlock all 30 other trophies',        '💎', 'platinum', 31)
ON CONFLICT (id) DO NOTHING;

-- ============================================================
-- Livewire — game + 31 trophy definitions (15 bronze, 10 silver, 5 gold, 1 platinum)
-- (games row first so the achievement_defs FK on game_id resolves on a fresh run)
-- ============================================================
INSERT INTO games (id, title, thumbnail_url) VALUES
  ('livewire', 'Livewire', '/assets/thumbnails/livewire.webp')
ON CONFLICT (id) DO NOTHING;

INSERT INTO achievement_defs (id, game_id, title, description, icon, tier, sort_order) VALUES
  ('livewire-first_wire',     'livewire', 'First Connection',  'Connect your first pair',          '⚡',  'bronze',   1),
  ('livewire-first_clear',    'livewire', 'Lights On',         'Complete your first level',        '💡',  'bronze',   2),
  ('livewire-clear_5',        'livewire', 'Warming Up',        'Complete 5 levels',                '✨',  'bronze',   3),
  ('livewire-clear_15',       'livewire', 'Getting Wired',     'Complete 15 levels',               '🔗',  'bronze',   4),
  ('livewire-first_3star',    'livewire', 'Flawless',          'Earn 3 stars on a level',          '⭐',  'bronze',   5),
  ('livewire-use_hint',       'livewire', 'Helping Hand',      'Use a hint',                       '🤝',  'bronze',   6),
  ('livewire-use_undo',       'livewire', 'Rewind',            'Undo a move',                      '↩️',  'bronze',   7),
  ('livewire-easy_done',      'livewire', 'Easy Rider',        'Finish every Easy level',          '🟢',  'bronze',   8),
  ('livewire-daily_first',    'livewire', 'Daily Dose',        'Complete a Daily puzzle',          '📅',  'bronze',   9),
  ('livewire-endless_5',      'livewire', 'Endless Start',     'Reach 5 pairs in Endless',         '♾️',  'bronze',  10),
  ('livewire-pairs_50',       'livewire', 'Fifty Links',       'Connect 50 pairs in total',        '🧮',  'bronze',  11),
  ('livewire-speed_30',       'livewire', 'Quick Hands',       'Solve a level in under 30s',       '⏱️',  'bronze',  12),
  ('livewire-normal_reach',   'livewire', 'Step Up',           'Complete a Normal level',          '🔼',  'bronze',  13),
  ('livewire-hard_reach',     'livewire', 'Into the Deep',     'Complete a Hard level',            '🌀',  'bronze',  14),
  ('livewire-untangle',       'livewire', 'Untangler',         'Clear a tangle back to clean',     '🪢',  'bronze',  15),
  ('livewire-normal_done',    'livewire', 'Network Engineer',  'Finish every Normal level',        '🔌',  'silver',  16),
  ('livewire-three_star_10',  'livewire', 'Perfectionist',     'Earn 3 stars on 10 levels',        '🌟',  'silver',  17),
  ('livewire-speed_15',       'livewire', 'Lightning Fingers', 'Solve a level in under 15s',       '⚡',  'silver',  18),
  ('livewire-no_hint_10',     'livewire', 'Self-Reliant',      'Clear 10 levels without a hint',   '🧠',  'silver',  19),
  ('livewire-daily_streak_3', 'livewire', 'Regular',           'Reach a 3-day Daily streak',       '📆',  'silver',  20),
  ('livewire-endless_10',     'livewire', 'Endless Adept',     'Reach 10 pairs in Endless',        '♾️',  'silver',  21),
  ('livewire-pairs_500',      'livewire', 'Master Linker',     'Connect 500 pairs in total',       '🧵',  'silver',  22),
  ('livewire-hard_done',      'livewire', 'Untangled',         'Finish every Hard level',          '🎚️', 'silver',  23),
  ('livewire-all_3star_easy', 'livewire', 'Spotless: Easy',    '3 stars on every Easy level',      '✨',  'silver',  24),
  ('livewire-flawless_hard',  'livewire', 'Cool Hand',         'Earn 3 stars on a Hard level',     '❄️',  'silver',  25),
  ('livewire-expert_done',    'livewire', 'Grid Master',       'Finish every Expert level',        '👑',  'gold',    26),
  ('livewire-all_3star_all',  'livewire', 'Immaculate',        '3 stars on every campaign level',  '💯',  'gold',    27),
  ('livewire-daily_streak_7', 'livewire', 'Devoted',           'Reach a 7-day Daily streak',       '🗓️', 'gold',    28),
  ('livewire-endless_20',     'livewire', 'Endless Legend',    'Reach 20 pairs in Endless',        '🏆',  'gold',    29),
  ('livewire-campaign_done',  'livewire', 'Circuit Complete',  'Finish the whole campaign',        '🎖️', 'gold',    30),
  ('livewire-platinum',       'livewire', 'Live Wire',         'Unlock all 30 trophies',           '🌟',  'platinum',31)
ON CONFLICT (id) DO NOTHING;

-- ============================================================
-- Play counter (see sql/play-count.sql) — increments games.play_count
-- once per game load from /play/. SECURITY DEFINER so anon may increment.
-- ============================================================
CREATE OR REPLACE FUNCTION increment_play_count(p_game_id TEXT)
RETURNS INT AS $$
DECLARE v_count INT;
BEGIN
  UPDATE games SET play_count = COALESCE(play_count, 0) + 1
  WHERE id = p_game_id
  RETURNING play_count INTO v_count;
  RETURN COALESCE(v_count, 0);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

GRANT EXECUTE ON FUNCTION increment_play_count(TEXT) TO anon, authenticated;


-- ============================================================
-- Consolidated achievement_defs for chain-reaction, one-stroke,
-- taprush, type-or-die (previously only in separate sql/*.sql files).
-- Idempotent: games rows use ON CONFLICT DO NOTHING and the FK
-- achievement_defs.game_id -> games(id) is satisfied because the
-- games rows are inserted first here.
-- ============================================================
INSERT INTO games (id, title, thumbnail_url) VALUES
  ('chain-reaction', 'Chain Reaction', '/assets/thumbnails/chain-reaction.webp'),
  ('one-stroke', 'One Stroke', '/assets/thumbnails/one-stroke.webp'),
  ('taprush', 'Tap Rush', '/assets/thumbnails/taprush.webp'),
  ('type-or-die', 'Type or Die', '/assets/thumbnails/type-or-die.webp')
ON CONFLICT (id) DO NOTHING;

-- chain-reaction (31 trophies)
INSERT INTO achievement_defs (id, game_id, title, description, icon, tier, sort_order) VALUES
  -- Bronze (15) — natural early play
  ('chain-reaction-power_on',    'chain-reaction', 'Power On',        'Make your first move',          '🔌', 'bronze',  1),
  ('chain-reaction-t32',         'chain-reaction', 'Ignition',        'Create a 32 tile',              '🟡', 'bronze',  2),
  ('chain-reaction-t64',         'chain-reaction', 'Kindling',        'Create a 64 tile',              '🟠', 'bronze',  3),
  ('chain-reaction-t128',        'chain-reaction', 'Warm Up',         'Create a 128 tile',             '🔆', 'bronze',  4),
  ('chain-reaction-t256',        'chain-reaction', 'Heating Up',      'Create a 256 tile',             '🔥', 'bronze',  5),
  ('chain-reaction-first_chain', 'chain-reaction', 'Reaction',        'Trigger your first chain',      '⚡', 'bronze',  6),
  ('chain-reaction-score500',    'chain-reaction', 'First Sparks',    'Score 500 in a run',            '✨', 'bronze',  7),
  ('chain-reaction-score1k',     'chain-reaction', 'Charged',         'Score 1,000 in a run',          '🔋', 'bronze',  8),
  ('chain-reaction-score2k',     'chain-reaction', 'Spark',           'Score 2,000 in a run',          '💡', 'bronze',  9),
  ('chain-reaction-score3k',     'chain-reaction', 'Reactor Online',  'Score 3,000 in a run',          '📈', 'bronze', 10),
  ('chain-reaction-moves25',     'chain-reaction', 'Tinkerer',        'Make 25 moves in a game',       '🛠️', 'bronze', 11),
  ('chain-reaction-moves50',     'chain-reaction', 'Operator',        'Make 50 moves in a game',       '⚙️', 'bronze', 12),
  ('chain-reaction-chains3',     'chain-reaction', 'Cascader',        'Trigger 3 chains in a game',    '🌊', 'bronze', 13),
  ('chain-reaction-games1',      'chain-reaction', 'First Game',      'Finish your first game',        '🎮', 'bronze', 14),
  ('chain-reaction-games5',      'chain-reaction', 'Getting Started', 'Play 5 games',                  '🕹️', 'bronze', 15),
  -- Silver (10) — committed play
  ('chain-reaction-chain3',      'chain-reaction', 'Chain Master',    'Pull off a 3-chain',            '⛓️', 'silver', 16),
  ('chain-reaction-t512',        'chain-reaction', 'Critical Mass',   'Create a 512 tile',             '☢️', 'silver', 17),
  ('chain-reaction-t1024',       'chain-reaction', 'Meltdown',        'Create a 1024 tile',            '🌋', 'silver', 18),
  ('chain-reaction-score5k',     'chain-reaction', 'High Voltage',    'Score 5,000 in a run',          '⚡', 'silver', 19),
  ('chain-reaction-score10k',    'chain-reaction', 'Overload',        'Score 10,000 in a run',         '💥', 'silver', 20),
  ('chain-reaction-chains10',    'chain-reaction', 'Chain Reactor',   'Trigger 10 chains in a game',   '🔗', 'silver', 21),
  ('chain-reaction-moves150',    'chain-reaction', 'Marathon',        'Make 150 moves in a game',      '🏃', 'silver', 22),
  ('chain-reaction-games15',     'chain-reaction', 'Regular',         'Play 15 games',                 '🎯', 'silver', 23),
  ('chain-reaction-games25',     'chain-reaction', 'Persistent',      'Play 25 games',                 '📅', 'silver', 24),
  ('chain-reaction-moves1k',     'chain-reaction', 'Workhorse',       'Make 1,000 moves all-time',     '🧰', 'silver', 25),
  -- Gold (5) — mastery
  ('chain-reaction-t2048',       'chain-reaction', 'Breakthrough',    'Reach the 2048 tile',           '🏆', 'gold',   26),
  ('chain-reaction-t4096',       'chain-reaction', 'Singularity',     'Reach the 4096 tile',           '🌀', 'gold',   27),
  ('chain-reaction-score25k',    'chain-reaction', 'Overdrive',       'Score 25,000 in a run',         '🔋', 'gold',   28),
  ('chain-reaction-score50k',    'chain-reaction', 'Legend',          'Score 50,000 in a run',         '👑', 'gold',   29),
  ('chain-reaction-chains25',    'chain-reaction', 'Chain Storm',     'Trigger 25 chains in a game',   '🌪️', 'gold',   30),
  -- Platinum (1) — the cap
  ('chain-reaction-platinum',    'chain-reaction', 'Reactor Core',    'Unlock every other trophy',     '💎', 'platinum', 31);

-- one-stroke (31 trophies)
INSERT INTO achievement_defs (id, game_id, title, description, icon, tier, sort_order) VALUES
  -- Bronze (15)
  ('one-stroke-b01', 'one-stroke', 'First Step',      'Solve 1 campaign level',                          '👣', 'bronze', 1),
  ('one-stroke-b02', 'one-stroke', 'High Five',       'Solve 5 campaign levels',                         '✋', 'bronze', 2),
  ('one-stroke-b03', 'one-stroke', 'Ten Down',        'Solve 10 campaign levels',                        '🔟', 'bronze', 3),
  ('one-stroke-b04', 'one-stroke', 'Twenty Down',     'Solve 20 campaign levels',                        '📊', 'bronze', 4),
  ('one-stroke-b05', 'one-stroke', 'Thirty Down',     'Solve 30 campaign levels',                        '📈', 'bronze', 5),
  ('one-stroke-b06', 'one-stroke', 'Getting Started', 'Play 10 campaign level attempts',                 '🎮', 'bronze', 6),
  ('one-stroke-b07', 'one-stroke', 'Warming Up',      'Play 25 campaign level attempts',                 '🕹️', 'bronze', 7),
  ('one-stroke-b08', 'one-stroke', 'Challenger',      'Complete your first challenge run',                '⚡', 'bronze', 8),
  ('one-stroke-b09', 'one-stroke', 'Full Run',        'Complete an entire challenge',                    '🏁', 'bronze', 9),
  ('one-stroke-b10', 'one-stroke', 'Score 3K',        'Reach 3,000 points in a challenge run',           '💎', 'bronze', 10),
  ('one-stroke-b11', 'one-stroke', 'Score 5K',        'Reach 5,000 points in a challenge run',           '💠', 'bronze', 11),
  ('one-stroke-b12', 'one-stroke', 'No Hints',        'Complete a challenge run without using hints',     '🧠', 'bronze', 12),
  ('one-stroke-b13', 'one-stroke', 'No Resets',       'Complete a challenge run without resetting',       '🔒', 'bronze', 13),
  ('one-stroke-b14', 'one-stroke', 'Steady Hand',     'Complete a challenge run with 20 undos or less',   '🎯', 'bronze', 14),
  ('one-stroke-b15', 'one-stroke', 'Dedicated',       'Play 50 campaign level attempts',                 '🏋️', 'bronze', 15),

  -- Silver (10)
  ('one-stroke-s01', 'one-stroke', 'Halfway There',   'Solve 50 campaign levels',                        '⭐', 'silver', 16),
  ('one-stroke-s02', 'one-stroke', '75 Club',         'Solve 75 campaign levels',                        '🌟', 'silver', 17),
  ('one-stroke-s03', 'one-stroke', 'Century',         'Solve 100 campaign levels',                       '💫', 'silver', 18),
  ('one-stroke-s04', 'one-stroke', '150 Strong',      'Solve 150 campaign levels',                       '✨', 'silver', 19),
  ('one-stroke-s05', 'one-stroke', 'Hat Trick',       'Complete 3 full challenge runs',                   '🏅', 'silver', 20),
  ('one-stroke-s06', 'one-stroke', 'Veteran',         'Complete 5 full challenge runs',                   '🎖️', 'silver', 21),
  ('one-stroke-s07', 'one-stroke', 'Score 8K',        'Reach 8,000 points in a challenge run',           '🔥', 'silver', 22),
  ('one-stroke-s08', 'one-stroke', 'Score 10K',       'Reach 10,000 points in a challenge run',          '💰', 'silver', 23),
  ('one-stroke-s09', 'one-stroke', 'Speed Runner',    'Complete a challenge run in under 6:00',           '⏱️', 'silver', 24),
  ('one-stroke-s10', 'one-stroke', 'No Safety Net',   'Complete a challenge run with no hints and no resets', '🪂', 'silver', 25),

  -- Gold (5)
  ('one-stroke-g01', 'one-stroke', 'Campaign Master',  'Solve all 200 campaign levels',                  '👑', 'gold', 26),
  ('one-stroke-g02', 'one-stroke', 'Challenge Legend',  'Complete 10 full challenge runs',                '🏆', 'gold', 27),
  ('one-stroke-g03', 'one-stroke', 'Score 12K',        'Reach 12,000 points in a challenge run',         '💎', 'gold', 28),
  ('one-stroke-g04', 'one-stroke', 'Elite Pace',       'Complete a challenge run in under 4:30',          '⚡', 'gold', 29),
  ('one-stroke-g05', 'one-stroke', 'Perfect Run',      'Complete a challenge run with 0 hints, 0 resets, 0 undos', '🌈', 'gold', 30),

  -- Platinum (1)
  ('one-stroke-p01', 'one-stroke', 'Platinum Path',    'Unlock all 30 other trophies',                   '👑', 'platinum', 31);

-- taprush (31 trophies)
INSERT INTO achievement_defs (id, game_id, title, description, icon, tier, sort_order) VALUES
  -- Bronze (15) — natural play
  ('taprush-first-play',    'taprush', 'First Run',        'Play your first Tap Rush game',       '🎯', 'bronze',  1),
  ('taprush-first-tap',     'taprush', 'First Tap',        'Hit your first target',               '👆', 'bronze',  2),
  ('taprush-score-25',      'taprush', 'Warming Up',       'Score 25 points in one game',         '🔥', 'bronze',  3),
  ('taprush-score-50',      'taprush', 'Finding Rhythm',   'Score 50 points in one game',         '🎵', 'bronze',  4),
  ('taprush-score-100',     'taprush', 'Century',          'Score 100 points in one game',        '💯', 'bronze',  5),
  ('taprush-level-2',       'taprush', 'Level Up',         'Reach level 2',                       '🆙', 'bronze',  6),
  ('taprush-level-3',       'taprush', 'Climbing',         'Reach level 3',                       '🧗', 'bronze',  7),
  ('taprush-first-power',   'taprush', 'Power Hungry',     'Grab a power-up (+3)',                '⚡', 'bronze',  8),
  ('taprush-first-life',    'taprush', 'Extra Life',       'Grab a life heart',                   '❤️', 'bronze',  9),
  ('taprush-first-dual',    'taprush', 'Dual Hit',         'Land your first DUAL HIT bonus',      '✌️', 'bronze', 10),
  ('taprush-first-combo',   'taprush', 'In the Zone',      'Land a COMBO x2',                     '🎶', 'bronze', 11),
  ('taprush-combo-5',       'taprush', 'Hot Streak',       'Land a COMBO x5',                     '🔥', 'bronze', 12),
  ('taprush-games-5',       'taprush', 'Regular',          'Play 5 games',                        '🎮', 'bronze', 13),
  ('taprush-games-10',      'taprush', 'Dedicated',        'Play 10 games',                       '🏅', 'bronze', 14),
  ('taprush-no-bomb-level', 'taprush', 'Clean Run',        'Complete a level without hitting a bomb', '💣', 'bronze', 15),

  -- Silver (10) — skill & dedication
  ('taprush-score-150',     'taprush', 'Hustler',          'Score 150 in one game',               '🥈', 'silver', 16),
  ('taprush-score-200',     'taprush', 'Marksman',         'Score 200 in one game',               '🎯', 'silver', 17),
  ('taprush-score-250',     'taprush', 'Sharpshooter',     'Score 250 in one game',               '🔫', 'silver', 18),
  ('taprush-level-5',       'taprush', 'Halfway There',    'Reach level 5',                       '🗻', 'silver', 19),
  ('taprush-level-7',       'taprush', 'Advanced',         'Reach level 7',                       '🏔️', 'silver', 20),
  ('taprush-combo-10',      'taprush', 'Unstoppable',      'Land a COMBO x10',                    '🚀', 'silver', 21),
  ('taprush-games-25',      'taprush', 'Tap Rush Fan',     'Play 25 games',                       '🎖️', 'silver', 22),
  ('taprush-react-500',     'taprush', 'Quick Fingers',    'Best reaction under 500 ms',          '✋', 'silver', 23),
  ('taprush-react-400',     'taprush', 'Reflexes',         'Best reaction under 400 ms',          '⚡', 'silver', 24),
  ('taprush-total-1000',    'taprush', 'Points Collector', '1,000 total points across all games', '💰', 'silver', 25),

  -- Gold (5) — hardcore
  ('taprush-score-300',     'taprush', 'Elite',            'Score 300 in one game',               '🥇', 'gold',   26),
  ('taprush-score-400',     'taprush', 'Legend',           'Score 400 in one game',               '👑', 'gold',   27),
  ('taprush-level-10',      'taprush', 'Level 10 Club',    'Reach level 10',                      '🏆', 'gold',   28),
  ('taprush-react-300',     'taprush', 'Lightning',        'Best reaction under 300 ms',          '⚡', 'gold',   29),
  ('taprush-combo-15',      'taprush', 'Combo King',       'Land a COMBO x15',                    '🎆', 'gold',   30),

  -- Platinum (1)
  ('taprush-taprush-master','taprush', 'Tap Rush Master',  'Unlock all other Tap Rush trophies',  '💎', 'platinum', 31)
ON CONFLICT (id) DO NOTHING;

-- type-or-die (31 trophies)
INSERT INTO achievement_defs (id, game_id, title, description, icon, tier, sort_order) VALUES
  -- Bronze (15) — natural play
  ('type-or-die-first-blood',    'type-or-die', 'First Blood',       'Kill your first zombie.',             '☠️',  'bronze',  1),
  ('type-or-die-combo-10',       'type-or-die', 'On a Roll',         'Reach a 10-combo.',                   '🔥',  'bronze',  2),
  ('type-or-die-wpm-40',         'type-or-die', 'Warmed Up',         'Hit 40 WPM in a Speed Test.',         '⌨️',  'bronze',  3),
  ('type-or-die-wave-3',         'type-or-die', 'Holding the Line',  'Reach wave 3.',                       '🧟',  'bronze',  4),
  ('type-or-die-boss-slayer',    'type-or-die', 'Boss Slayer',       'Kill a boss zombie.',                 '👹',  'bronze',  5),
  ('type-or-die-nuke',           'type-or-die', 'Scorched Earth',    'Trigger a Nuke.',                     '💥',  'bronze',  6),
  ('type-or-die-slowmo',         'type-or-die', 'Bullet Time',       'Trigger Slow-mo.',                    '🐌',  'bronze',  7),
  ('type-or-die-accuracy-95',    'type-or-die', 'Steady Hands',      'Finish a run at 95%+ accuracy.',      '🎯',  'bronze',  8),
  ('type-or-die-kills-50',       'type-or-die', 'Exterminator',      'Kill 50 zombies in total.',           '🪓',  'bronze',  9),
  ('type-or-die-daily-1',        'type-or-die', 'Daily Grind',       'Play a Daily Challenge.',             '📅',  'bronze', 10),
  ('type-or-die-speedtest-done', 'type-or-die', 'Clocked In',        'Finish a Speed Test.',                '⏱️',  'bronze', 11),
  ('type-or-die-zombie-done',    'type-or-die', 'Outbreak',          'Finish a Zombie run.',                '🧟',  'bronze', 12),
  ('type-or-die-versus-played',  'type-or-die', 'Pass the Keyboard', 'Play a 2-player match.',              '👥',  'bronze', 13),
  ('type-or-die-runs-10',        'type-or-die', 'Regular',           'Play 10 runs.',                       '🎮',  'bronze', 14),
  ('type-or-die-words-500',      'type-or-die', 'Wordsmith',         'Type 500 words in total.',            '📝',  'bronze', 15),

  -- Silver (10) — needs skill
  ('type-or-die-combo-25',       'type-or-die', 'Combo Master',      'Reach a 25-combo.',                   '🔥',  'silver', 16),
  ('type-or-die-wpm-80',         'type-or-die', 'Fast Fingers',      'Hit 80 WPM in a Speed Test.',         '⌨️',  'silver', 17),
  ('type-or-die-wave-6',         'type-or-die', 'Frontline',         'Reach wave 6.',                       '🧟',  'silver', 18),
  ('type-or-die-accuracy-100',   'type-or-die', 'Flawless',          'Finish a run at 100% accuracy.',      '💯',  'silver', 19),
  ('type-or-die-boss-hunter',    'type-or-die', 'Boss Hunter',       'Kill 10 bosses in total.',            '👹',  'silver', 20),
  ('type-or-die-kills-500',      'type-or-die', 'Cleanser',          'Kill 500 zombies in total.',          '🪓',  'silver', 21),
  ('type-or-die-streak-3',       'type-or-die', 'Committed',         'Reach a 3-day Daily streak.',         '📅',  'silver', 22),
  ('type-or-die-score-5000',     'type-or-die', 'High Roller',       'Score 5,000 in a Zombie run.',        '🏆',  'silver', 23),
  ('type-or-die-nuke-master',    'type-or-die', 'Fallout',           'Trigger 10 Nukes in total.',          '💥',  'silver', 24),
  ('type-or-die-runs-50',        'type-or-die', 'Devoted',           'Play 50 runs.',                       '🎮',  'silver', 25),

  -- Gold (5) — hard
  ('type-or-die-combo-50',       'type-or-die', 'Unstoppable',       'Reach a 50-combo.',                   '🔥',  'gold',   26),
  ('type-or-die-wpm-120',        'type-or-die', 'Speed Demon',       'Hit 120 WPM in a Speed Test.',        '⌨️',  'gold',   27),
  ('type-or-die-wave-12',        'type-or-die', 'Last Survivor',     'Reach wave 12.',                      '🧟',  'gold',   28),
  ('type-or-die-streak-7',       'type-or-die', 'Obsessed',          'Reach a 7-day Daily streak.',         '📅',  'gold',   29),
  ('type-or-die-score-15000',    'type-or-die', 'Apex Predator',     'Score 15,000 in a Zombie run.',       '🏆',  'gold',   30),

  -- Platinum (1)
  ('type-or-die-platinum',       'type-or-die', 'Type or Die',       'Unlock all 30 other trophies.',       '🌟',  'platinum', 31);


-- snake (31 trophies)
-- ============================================================
-- Snake — achievement_defs seed (31 trophies: 15 bronze / 10 silver / 5 gold / 1 platinum)
-- Nokia 3310 mode earns only 'snake-played-3310'; the rest come from Neo + Fruit Chain.
-- Safe to re-run (ON CONFLICT DO NOTHING). The 'snake' games row already exists in schema.sql.
-- ============================================================
INSERT INTO achievement_defs (id, game_id, title, description, icon, tier, sort_order) VALUES
  ('snake-first-game', 'snake', 'First Slither', 'Play your first game', '🐍', 'bronze', 1),
  ('snake-food-10', 'snake', 'Snack Time', 'Eat 10 food in a single game', '🍎', 'bronze', 2),
  ('snake-combo-2x', 'snake', 'Picking Up Speed', 'Reach a 2× combo (Neo)', '⚡', 'bronze', 3),
  ('snake-level-2', 'snake', 'Getting Going', 'Clear level 2 (Neo campaign)', '🚪', 'bronze', 4),
  ('snake-chain-5', 'snake', 'Nice!', 'Reach a 5-chain (Fruit Chain)', '🔗', 'bronze', 5),
  ('snake-lockin-first', 'snake', 'Locked In', 'Land your first lock-in (Fruit Chain)', '🔒', 'bronze', 6),
  ('snake-played-3310', 'snake', 'Blast from the Past', 'Play a round in Nokia 3310 mode', '📟', 'bronze', 7),
  ('snake-survive-60', 'snake', 'One Minute', 'Survive 60 seconds in a game', '⏱️', 'bronze', 8),
  ('snake-score-1000', 'snake', 'Four Figures', 'Score 1,000 in a single game', '💯', 'bronze', 9),
  ('snake-accuracy-80', 'snake', 'Sharp Eye', 'Finish a Fruit Chain run at 80%+ accuracy', '🎯', 'bronze', 10),
  ('snake-level-5', 'snake', 'Halfway There', 'Clear level 5 (Neo campaign)', '🧗', 'bronze', 11),
  ('snake-chain-10', 'snake', 'Great!', 'Reach a 10-chain (Fruit Chain)', '🔥', 'bronze', 12),
  ('snake-games-5', 'snake', 'Regular', 'Play 5 games', '🎮', 'bronze', 13),
  ('snake-both-modes', 'snake', 'Skin Collector', 'Play both Neo and Fruit Chain', '🔀', 'bronze', 14),
  ('snake-food-total-250', 'snake', 'Big Appetite', 'Eat 250 food total', '🐛', 'bronze', 15),
  ('snake-combo-3x', 'snake', 'Combo Master', 'Reach the max 3× combo (Neo)', '⚡', 'silver', 16),
  ('snake-food-50', 'snake', 'Glutton', 'Eat 50 food in a single game', '🍽️', 'silver', 17),
  ('snake-chain-15', 'snake', 'Amazing!', 'Reach a 15-chain (Fruit Chain)', '💎', 'silver', 18),
  ('snake-level-10', 'snake', 'Campaign Clear', 'Clear all 10 Neo levels', '🏁', 'silver', 19),
  ('snake-score-5000', 'snake', 'High Roller', 'Score 5,000 in a single game', '🚀', 'silver', 20),
  ('snake-survive-180', 'snake', 'Marathon', 'Survive 3 minutes in a game', '🕰️', 'silver', 21),
  ('snake-accuracy-95', 'snake', 'Eagle Eye', 'Finish a Fruit Chain run at 95%+ accuracy', '🦅', 'silver', 22),
  ('snake-lockin-10', 'snake', 'Lockmaster', 'Land 10 lock-ins in a single game (Fruit Chain)', '🗝️', 'silver', 23),
  ('snake-games-25', 'snake', 'Dedicated', 'Play 25 games', '🏅', 'silver', 24),
  ('snake-chain-20', 'snake', 'Incredible!', 'Reach a 20-chain (Fruit Chain)', '🌟', 'silver', 25),
  ('snake-score-15000', 'snake', 'Legend', 'Score 15,000 in a single game', '👑', 'gold', 26),
  ('snake-chain-25', 'snake', 'Fever Pitch', 'Reach a 25-chain — FEVER (Fruit Chain)', '🔥', 'gold', 27),
  ('snake-food-100', 'snake', 'Anaconda', 'Eat 100 food in a single game', '🐍', 'gold', 28),
  ('snake-accuracy-100', 'snake', 'Flawless', 'Finish a Fruit Chain run (20+ fruits) at 100% accuracy', '✨', 'gold', 29),
  ('snake-games-100', 'snake', 'Snake Charmer', 'Play 100 games', '🎖️', 'gold', 30),
  ('snake-master', 'snake', 'Snake Master', 'Unlock all 30 other trophies', '🏆', 'platinum', 31)
ON CONFLICT (id) DO NOTHING;


-- solitaire (31 trophies)
-- ============================================================
-- Solitaire — achievement_defs seed (31 trophies, shared across all 6 variants)
-- Unified under game id 'solitaire'. Safe to re-run (ON CONFLICT DO NOTHING).
-- The 'solitaire' games row already exists in schema.sql.
-- ============================================================
INSERT INTO achievement_defs (id, game_id, title, description, icon, tier, sort_order) VALUES
  ('solitaire-first-win', 'solitaire', 'First Victory', 'Win your first game', '🎉', 'bronze', 1),
  ('solitaire-win-klondike', 'solitaire', 'Klondike Clear', 'Win a Klondike game', '♠️', 'bronze', 2),
  ('solitaire-win-freecell', 'solitaire', 'FreeCell Clear', 'Win a FreeCell game', '♦️', 'bronze', 3),
  ('solitaire-win-spider', 'solitaire', 'Spider Clear', 'Win a Spider game', '🕷️', 'bronze', 4),
  ('solitaire-win-pyramid', 'solitaire', 'Pyramid Clear', 'Clear a Pyramid game', '🔺', 'bronze', 5),
  ('solitaire-win-golf', 'solitaire', 'Hole in One', 'Win a Golf game', '⛳', 'bronze', 6),
  ('solitaire-win-tripeaks', 'solitaire', 'Peak Performance', 'Win a TriPeaks game', '⛰️', 'bronze', 7),
  ('solitaire-games-10', 'solitaire', 'Getting Started', 'Play 10 games', '🃏', 'bronze', 8),
  ('solitaire-wins-5', 'solitaire', 'Winner', 'Win 5 games total', '✅', 'bronze', 9),
  ('solitaire-wins-10', 'solitaire', 'Regular Winner', 'Win 10 games total', '🏅', 'bronze', 10),
  ('solitaire-fast-5min', 'solitaire', 'Quick Hands', 'Win any game in under 5 minutes', '⏱️', 'bronze', 11),
  ('solitaire-two-variants', 'solitaire', 'Sampler', 'Win in 2 different variants', '🔀', 'bronze', 12),
  ('solitaire-tripeaks-streak-5', 'solitaire', 'Chain Start', 'Reach a 5-streak in TriPeaks', '🔗', 'bronze', 13),
  ('solitaire-score-1000', 'solitaire', 'Four Figures', 'Score 1,000+ in a single game', '💯', 'bronze', 14),
  ('solitaire-streak-3', 'solitaire', 'On a Roll', 'Win 3 games in a row', '🔥', 'bronze', 15),
  ('solitaire-all-variants', 'solitaire', 'Grand Slam', 'Win a game in all 6 variants', '🏆', 'silver', 16),
  ('solitaire-wins-25', 'solitaire', 'Seasoned', 'Win 25 games total', '🎖️', 'silver', 17),
  ('solitaire-fast-3min', 'solitaire', 'Speed Runner', 'Win any game in under 3 minutes', '🚀', 'silver', 18),
  ('solitaire-spider-2suit', 'solitaire', 'Spider Adept', 'Win a 2-suit Spider game', '🕸️', 'silver', 19),
  ('solitaire-streak-5', 'solitaire', 'Hot Streak', 'Win 5 games in a row', '🔥', 'silver', 20),
  ('solitaire-tripeaks-streak-10', 'solitaire', 'Peak Chainer', 'Reach a 10-streak in TriPeaks', '⛓️', 'silver', 21),
  ('solitaire-score-2500', 'solitaire', 'High Scorer', 'Score 2,500+ in a single game', '💎', 'silver', 22),
  ('solitaire-games-50', 'solitaire', 'Committed', 'Play 50 games', '📅', 'silver', 23),
  ('solitaire-golf-fast', 'solitaire', 'Under Par', 'Win a Golf game in under 90 seconds', '🏌️', 'silver', 24),
  ('solitaire-classic-sweep', 'solitaire', 'Classic Sweep', 'Win Klondike, FreeCell and Spider', '🎩', 'silver', 25),
  ('solitaire-spider-4suit', 'solitaire', 'Spider Master', 'Win a 4-suit Spider game', '👑', 'gold', 26),
  ('solitaire-wins-100', 'solitaire', 'Centurion', 'Win 100 games total', '💯', 'gold', 27),
  ('solitaire-fast-90s', 'solitaire', 'Lightning', 'Win any game in under 90 seconds', '⚡', 'gold', 28),
  ('solitaire-streak-10', 'solitaire', 'Unstoppable', 'Win 10 games in a row', '🔥', 'gold', 29),
  ('solitaire-score-5000', 'solitaire', 'Card Shark', 'Score 5,000+ in a single game', '🦈', 'gold', 30),
  ('solitaire-master', 'solitaire', 'Solitaire Master', 'Unlock all 30 other trophies', '🏆', 'platinum', 31)
ON CONFLICT (id) DO NOTHING;

-- ============================================================
-- Manny the Mole (added 2026-08-14): game row + 31 achievement defs.
-- Same content as sql/manny-the-mole-achievements.sql.
-- ============================================================
-- Game row (required — scores/achievements FK to games.id)
INSERT INTO games (id, title, thumbnail_url) VALUES
  ('manny-the-mole', 'Manny the Mole', '/manny-the-mole/og-image.png')
ON CONFLICT (id) DO NOTHING;

-- Achievement definitions
DELETE FROM achievement_defs WHERE game_id = 'manny-the-mole';

INSERT INTO achievement_defs (id, game_id, title, description, icon, tier, sort_order) VALUES
  -- The descent
  ('manny-the-mole-first-bite',   'manny-the-mole', 'First Bite',            'Dig your first shaft',                        '⛏️', 'bronze',   1),
  ('manny-the-mole-three-down',   'manny-the-mole', 'Three Down',            'Clear three levels',                          '🕳️', 'bronze',   2),
  ('manny-the-mole-halfway',      'manny-the-mole', 'Halfway',               'Clear six levels — the easy half',            '🪜', 'silver',   3),
  ('manny-the-mole-nine-deep',    'manny-the-mole', 'Nine Deep',             'Clear nine levels, three to go',              '⬇️', 'silver',   4),
  ('manny-the-mole-all-twelve',   'manny-the-mole', 'All Twelve',            'Open every safe on the way down',             '🏦', 'gold',     5),
  ('manny-the-mole-the-key',      'manny-the-mole', 'The Next Safe Down',    'See what was in the last one',                '🗝️', 'gold',     6),
  -- Metal
  ('manny-the-mole-first-medal',  'manny-the-mole', 'Something To Show',     'Earn your first medal',                       '🎖️', 'bronze',   7),
  ('manny-the-mole-first-gold',   'manny-the-mole', 'Gold',                  'Clear a level under gold time',               '🥇', 'silver',   8),
  ('manny-the-mole-six-golds',    'manny-the-mole', 'Six Golds',             'Gold on half the campaign',                   '🏅', 'gold',     9),
  ('manny-the-mole-all-golds',    'manny-the-mole', 'Twelve Golds',          'Gold on every level — nothing left to shave', '👑', 'platinum', 10),
  ('manny-the-mole-own-record',   'manny-the-mole', 'Faster Than Yesterday', 'Beat your own best time',                     '⏱️', 'bronze',   11),
  -- Air
  ('manny-the-mole-deep-breath',  'manny-the-mole', 'Deep Breath',           'Finish a level with 80% air to spare',        '💨', 'bronze',   12),
  ('manny-the-mole-on-fumes',     'manny-the-mole', 'On Fumes',              'Finish on the last few percent of air',       '😮‍💨', 'bronze', 13),
  ('manny-the-mole-held-breath',  'manny-the-mole', 'Held Breath',           'Clear a whole level without a top-up',        '🫁', 'silver',   14),
  ('manny-the-mole-out-of-air',   'manny-the-mole', 'Out Of Air',            'Run out. It happens. It happened to you',     '💀', 'bronze',   15),
  -- The drill
  ('manny-the-mole-first-cut',    'manny-the-mole', 'First Cut',             'Dig your first block',                        '🔨', 'bronze',   16),
  ('manny-the-mole-handful',      'manny-the-mole', 'A Handful',             'Break five blocks in one bite',               '🧱', 'bronze',   17),
  ('manny-the-mole-armful',       'manny-the-mole', 'An Armful',             'Break eight blocks in one bite',              '💪', 'silver',   18),
  ('manny-the-mole-whole-wall',   'manny-the-mole', 'The Whole Wall',        'Break twelve blocks in one bite',             '🧨', 'gold',     19),
  ('manny-the-mole-thousand',     'manny-the-mole', 'A Thousand Blocks',     'Dig a thousand blocks across every run',      '🔢', 'silver',   20),
  -- Gravity
  ('manny-the-mole-flattened',    'manny-the-mole', 'Flattened',             'Something heavy found you',                   '🪨', 'bronze',   21),
  ('manny-the-mole-ten-times',    'manny-the-mole', 'Ten Times Flattened',   'Get crushed ten times. Not learning quickly', '😵', 'silver',   22),
  ('manny-the-mole-long-drop',    'manny-the-mole', 'The Long Drop',         'Fall a very long way and live',               '🪂', 'bronze',   23),
  -- The locks
  ('manny-the-mole-grade-1',      'manny-the-mole', 'Grade One',             'Restore your first circuit',                  '🔌', 'bronze',   24),
  ('manny-the-mole-grade-2',      'manny-the-mole', 'Grade Two',             'Crack a grade-two lock',                      '⚡', 'bronze',   25),
  ('manny-the-mole-grade-3',      'manny-the-mole', 'Grade Three',           'Crack a grade-three lock',                    '🔋', 'silver',   26),
  ('manny-the-mole-grade-4',      'manny-the-mole', 'Grade Four',            'Crack a lock with welded anchors',            '🧲', 'silver',   27),
  ('manny-the-mole-grade-5',      'manny-the-mole', 'Grade Five',            'Crack a grade-five lock',                     '💡', 'silver',   28),
  ('manny-the-mole-grade-6',      'manny-the-mole', 'Grade Six',             'Solve the branching one',                     '🔀', 'gold',     29),
  -- Odds and ends
  ('manny-the-mole-curator',      'manny-the-mole', 'Curator',               'Go and look at the trophy shelf',             '🖼️', 'bronze',   30),
  ('manny-the-mole-quiet',        'manny-the-mole', 'Quiet Mole',            'Turn the sound off',                          '🔇', 'bronze',   31)
ON CONFLICT (id) DO NOTHING;

-- ============================================================
-- LCD Classics: game row + 31 achievement definitions (English)
-- 15 bronze, 10 silver, 5 gold, 1 platinum (unlock-all-others).
-- Run in Supabase SQL Editor at GameVolt release time.
-- IDs match GameVolt.achievements.unlock(trophyId) -> 'lcd-classics-<id>'.
-- Idempotent: safe to re-run.
--
-- Leaderboard modes (rows land in scores via the SDK), higher is better:
--   'dockdrop-a', 'dockdrop-b', 'crushyard-a', 'crushyard-b', 'girderjack-a', 'girderjack-b'
--   one per handheld (Dock Drop, Crush Yard, Girder Jack) and pace (Game A / Game B)
-- ============================================================

-- Game row (required — scores/achievements FK to games.id)
INSERT INTO games (id, title, thumbnail_url) VALUES
  ('lcd-classics', 'LCD Classics', '/assets/thumbnails/lcd-classics.webp')
ON CONFLICT (id) DO NOTHING;

-- Achievement definitions
INSERT INTO achievement_defs (id, game_id, title, description, icon, tier, sort_order) VALUES
  ('lcd-classics-batteries', 'lcd-classics', 'Batteries In', 'Start a game on any handheld.', '🔋', 'bronze', 1),
  ('lcd-classics-dd-25', 'lcd-classics', 'Dockhand', 'Score 25 points in Dock Drop.', '📦', 'bronze', 2),
  ('lcd-classics-dd-magnet', 'lcd-classics', 'Magnetic', 'Fire the magnet in Dock Drop.', '🧲', 'bronze', 3),
  ('lcd-classics-dd-gold', 'lcd-classics', 'Gold Rush', 'Catch a gold parcel.', '⭐', 'bronze', 4),
  ('lcd-classics-dd-x2', 'lcd-classics', 'Double Up', 'Reach the x2 multiplier in Dock Drop.', '✖️', 'bronze', 5),
  ('lcd-classics-cy-50', 'lcd-classics', 'Out of the Squeeze', 'Score 50 points in Crush Yard.', '🗜️', 'bronze', 6),
  ('lcd-classics-cy-gear', 'lcd-classics', 'Gear Head', 'Pick up a gear in Crush Yard.', '⚙️', 'bronze', 7),
  ('lcd-classics-cy-push', 'lcd-classics', 'Shoved Along', 'Get pushed by the scrap and live to tell.', '↔️', 'bronze', 8),
  ('lcd-classics-cy-blast', 'lcd-classics', 'Big Bang', 'Set off a BLAST in Crush Yard.', '💥', 'bronze', 9),
  ('lcd-classics-cy-turns', 'lcd-classics', 'Weathervane', 'Survive 5 direction changes in one game.', '🧭', 'bronze', 10),
  ('lcd-classics-gj-hop', 'lcd-classics', 'Hop', 'Jump over an oil drum.', '🛢️', 'bronze', 11),
  ('lcd-classics-gj-top', 'lcd-classics', 'Top Floor', 'Climb to the top girder.', '🏗️', 'bronze', 12),
  ('lcd-classics-gj-bolt', 'lcd-classics', 'First Bolt', 'Grab the hook and pull a bolt.', '🔩', 'bronze', 13),
  ('lcd-classics-gj-combo', 'lcd-classics', 'Double Hop', 'Clear two drums in one jump.', '🦘', 'bronze', 14),
  ('lcd-classics-gj-shield', 'lcd-classics', 'Shield Up', 'Charge five cells into a shield.', '🛡️', 'bronze', 15),
  ('lcd-classics-dd-200', 'lcd-classics', 'Harbour Master', 'Score 200 points in Dock Drop.', '⚓', 'silver', 16),
  ('lcd-classics-dd-x4', 'lcd-classics', 'Full Charge', 'Reach the x4 multiplier in Dock Drop.', '⚡', 'silver', 17),
  ('lcd-classics-dd-clean', 'lcd-classics', 'Clean Sheet', 'Score 100 in Dock Drop without a single miss.', '🧤', 'silver', 18),
  ('lcd-classics-cy-300', 'lcd-classics', 'Scrap Survivor', 'Score 300 points in Crush Yard.', '🚧', 'silver', 19),
  ('lcd-classics-cy-hoarder', 'lcd-classics', 'Hoarder', 'Collect 5 gears in one game of Crush Yard.', '🧰', 'silver', 20),
  ('lcd-classics-cy-demolition', 'lcd-classics', 'Demolition', 'Clear 5 or more blocks with a single BLAST.', '🧨', 'silver', 21),
  ('lcd-classics-gj-foreman', 'lcd-classics', 'Foreman Down', 'Pull all four bolts and drop the Foreman.', '🤖', 'silver', 22),
  ('lcd-classics-gj-l3', 'lcd-classics', 'Third Shift', 'Reach level 3 in Girder Jack.', '3️⃣', 'silver', 23),
  ('lcd-classics-gj-hops50', 'lcd-classics', 'Drum Dancer', 'Jump 50 drums in one game of Girder Jack.', '🕺', 'silver', 24),
  ('lcd-classics-tour', 'lcd-classics', 'Tour of Duty', 'Score 100 or more on all three handhelds.', '🎒', 'silver', 25),
  ('lcd-classics-dd-500b', 'lcd-classics', 'Night Shift', 'Score 500 in Dock Drop on Game B.', '🌙', 'gold', 26),
  ('lcd-classics-cy-400b', 'lcd-classics', 'Unsquishable', 'Score 400 in Crush Yard on Game B.', '🦾', 'gold', 27),
  ('lcd-classics-gj-l5', 'lcd-classics', 'Iron Worker', 'Reach level 5 in Girder Jack.', '👷', 'gold', 28),
  ('lcd-classics-gj-untouchable', 'lcd-classics', 'Untouchable', 'Drop the Foreman without losing a life on that level.', '✨', 'gold', 29),
  ('lcd-classics-triple', 'lcd-classics', 'Triple Crown', 'Score 300 on Game B on all three handhelds.', '👑', 'gold', 30),
  ('lcd-classics-master', 'lcd-classics', 'LCD Classics Master', 'Unlock the other 30 trophies.', '💎', 'platinum', 31)
ON CONFLICT (id) DO NOTHING;


-- ============================================================
-- Växelkung: game row + 31 achievement definitions
-- (same rows as sql/vaxelkung-achievements.sql).
-- Leaderboard mode 'default': best 400 m time trial, higher is better:
--   100000 - time in milliseconds. Decoded in js/gv-leaderboard-config.js.
-- ============================================================

INSERT INTO games (id, title, thumbnail_url) VALUES
  ('vaxelkung', 'Växelkung', '/assets/thumbnails/vaxelkung.webp')
ON CONFLICT (id) DO NOTHING;

INSERT INTO achievement_defs (id, game_id, title, description, icon, tier, sort_order) VALUES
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
  ('vaxelkung-snails-revenge', 'vaxelkung', 'Snail''s Revenge', 'Win 15 races with the Snail 1.2', '🐌', 'gold', 26),
  ('vaxelkung-the-collector', 'vaxelkung', 'The Collector', 'Own all 18 cars', '🗝️', 'gold', 27),
  ('vaxelkung-shift-master', 'vaxelkung', 'Shift Master', 'Hit 400 perfect shifts', '🕹️', 'gold', 28),
  ('vaxelkung-under-seven', 'vaxelkung', 'Under Seven', 'Finish a 400 m time trial in under 7 seconds', '⏰', 'gold', 29),
  ('vaxelkung-crowned', 'vaxelkung', 'Crowned', 'Beat the Shift King in the final race', '👑', 'gold', 30),
  ('vaxelkung-platinum', 'vaxelkung', 'Växelkung Master', 'Unlock every other trophy', '🏆', 'platinum', 31)
ON CONFLICT (id) DO NOTHING;
