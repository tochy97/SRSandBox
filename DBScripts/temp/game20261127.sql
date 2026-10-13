-- game20261127.sql: the changes of 2026-11-27 to a world's database (game_0,
-- and every world made from game.sql), for one made before them. game.sql
-- itself already has every one of them, so a new world needs none of this.
-- Each only adds, and is safe to run again.

-- The Game Tower's Bridge Run keeps a win streak: bridges crossed in a row
-- without a fall, a bridge left unfinished counting as one. A crossing's
-- diamonds are multiplied by it, x1 for the first four in a row, x2 from the
-- fifth and one more every five after, up to x5 (BridgeMutations.StreakTimes).
-- Every player starts with none. Without it, every read of a player fails
-- ("column "StealRunStreak" does not exist"), which is every screen.
ALTER TABLE public."User" ADD COLUMN IF NOT EXISTS "StealRunStreak" integer NOT NULL DEFAULT 0;

-- A haul keeps where the node stood when it was dug: a node dug out is laid
-- down again elsewhere under the same id, and the gathering notice points the
-- map at where the hero worked rather than where the node has gone (Haul.X).
-- Null on every haul before it, which the notice points at the node as it
-- stands now. Without these, every read of the hauls fails ("column "X" does
-- not exist"), and so does every haul filed, which is every gathering run
-- brought in.
ALTER TABLE public."Haul" ADD COLUMN IF NOT EXISTS "X" double precision;
ALTER TABLE public."Haul" ADD COLUMN IF NOT EXISTS "Y" double precision;
