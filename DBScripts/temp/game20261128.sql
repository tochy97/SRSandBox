-- game20261128.sql: the changes of 2026-11-28 to a world's database (game_0,
-- and every world made from game.sql), for one made before them. game.sql
-- itself already has every one of them, so a new world needs none of this.
-- Each only adds, and is safe to run again.

-- The story has a bridge after every fifth level's fifth fight, 5.5, 10.5 and
-- on, 13 in all: optional, crossed in order, each paying once when crossed.
-- "StoryBridges" is how many a player has crossed
-- (BridgeMutations.CrossStoryBridge). Every player starts with none, a player
-- already well into the story included, so every bridge behind them is still
-- theirs to cross and be paid for. Without it, every read of a player fails
-- ("column "StoryBridges" does not exist"), which is every screen.
ALTER TABLE public."User" ADD COLUMN IF NOT EXISTS "StoryBridges" integer NOT NULL DEFAULT 0;
