-- game20261125.sql: the changes of 2026-11-25 to a world's database (game_0,
-- and every world made from game.sql), for one made before them. game.sql
-- itself already has every one of them, so a new world needs none of this.
-- Each only adds, and is safe to run again.

-- The men's rank, as a hero's: how far they have been decorated, 0 through 7,
-- raised with Phalerae a handful at a time (Troop.RankCost, the rank cubed),
-- with what has gone in so far banked in "RankProgress" until it covers the
-- next one. Every body starts undecorated, a settlement's and a camp's
-- included. Without these, every read of a body of men fails ("column
-- "Rank" does not exist"), the army's and the camp's among them.
ALTER TABLE public."Troop" ADD COLUMN IF NOT EXISTS "Rank" integer NOT NULL DEFAULT 0;
ALTER TABLE public."Troop" ADD COLUMN IF NOT EXISTS "RankProgress" integer NOT NULL DEFAULT 0;

-- Each hero's line of a battle keeps the hero and his men as they took the
-- field, as JSON: his attack, defence, speed, hits a second and health with
-- what was lent on top of each, his rank, his kit and his specials, and his
-- men's stats and how many went in (BattleSnapshot). What the battle report's
-- Heroes and Troops tabs read. Null on every battle filed before it, which
-- the report says it has nothing kept for. Without it, every battle filed
-- and every read of a battle's lines fails ("column "Snapshot" does not
-- exist").
ALTER TABLE public."SingleCombatStats" ADD COLUMN IF NOT EXISTS "Snapshot" text;
