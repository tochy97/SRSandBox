-- game20261129.sql: the changes of 2026-11-29 to a world's database (game_0,
-- and every world made from game.sql), for one made before them. game.sql
-- itself already has every one of them, so a new world needs none of this.
-- Each is safe to run again.

-- A held settlement's gift pays itself now, at the end of every day, to every
-- member of the alliance holding it: ten equip shards and five special shards
-- a level of the place (Gifts.PayDay, from EventDays.Open). Nobody collects
-- it, so a gift's record names nobody, and it carries the special shards
-- beside the equip shards it keeps as its item. Without these, closing a day
-- fails on its first held settlement (a null "UserId", or no column
-- "SpecialShards"), which leaves that day's events unsettled and its gifts
-- unpaid until they are run; and the alliance's notices fail to read.
ALTER TABLE public."GiftRecord" ALTER COLUMN "UserId" DROP NOT NULL;
ALTER TABLE public."GiftRecord" ADD COLUMN IF NOT EXISTS "SpecialShards" integer NOT NULL DEFAULT 0;

-- The AllianceGift table, each place's collection clock, is read by nothing
-- now. It is left where it is: dropping it is for whoever runs this to decide
-- (DROP TABLE IF EXISTS public."AllianceGift";), and nothing is lost by
-- keeping it.
