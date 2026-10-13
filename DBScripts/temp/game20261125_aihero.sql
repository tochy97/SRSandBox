-- game20261125_aihero.sql: the AI heroes of 2026-11-25, for a world's database
-- (game_0, and every world made from GenerateServer.sql) whose map was laid
-- before them. GenerateServer.sql now lays every holding's heroes at ten times
-- its level; this brings the heroes already on the map up to the same.
--
-- Safe to run again: everything is worked out from the holding's own level,
-- never from the hero's, so a second run writes what the first did.
--
-- Only a holding's own heroes (Hero."ZoneId" set, no "UserId"): a settlement's,
-- a node's and a camp's. A player's hero holding a settlement is on it by
-- "GarrisonId", and is left alone. The holding itself, its men, its camp and
-- its heroes' ranks stay at its own level, as GenerateServer.sql leaves them.

-- The heroes: at ten times the holding's level, with the strength, defence and
-- health that level gives (Hero.AttackAt, Hero.HpAt), tilted by each one's kind
-- as Hero.StrengthFor and DurabilityFor tilt them (a quarter more of what he is
-- for, an eighth less of the others, and flat for a hero of no kind). His
-- speed is not off his level, and is left. What he has left of his health is
-- kept in proportion: a hero half hurt is half hurt at the new level.
UPDATE public."Hero" h
SET
    "Level" = GREATEST(1, z."Level") * 10,
    "Strength" = ROUND(
        (10 + (GREATEST(1, z."Level") * 10 - 1) * 2)
        * (CASE WHEN h."Type" = 'attack' THEN 1.25
                WHEN h."Type" IN ('speed', 'defense') THEN 0.875
                ELSE 1.0 END)::numeric, 2),
    "Durability" = ROUND(
        (10 + (GREATEST(1, z."Level") * 10 - 1) * 2)
        * (CASE WHEN h."Type" = 'defense' THEN 1.25
                WHEN h."Type" IN ('speed', 'attack') THEN 0.875
                ELSE 1.0 END)::numeric, 2),
    "Hp" = CASE
        WHEN h."MaxHp" > 0 THEN ROUND(
            (1500 + (GREATEST(1, z."Level") * 10 - 1) * 300)
            * LEAST(1.0, GREATEST(0.0, h."Hp"::numeric / h."MaxHp")))::integer
        ELSE 1500 + (GREATEST(1, z."Level") * 10 - 1) * 300
    END,
    "MaxHp" = 1500 + (GREATEST(1, z."Level") * 10 - 1) * 300
FROM public."Zone" z
WHERE h."ZoneId" = z."Id"
  AND h."UserId" IS NULL;

-- And each holding's Power, which a war on it reads (25 times it is the siege's
-- health) and the stronger heroes now raise. Worked out the way
-- GenerateServer.sql writes it, on PowerScale's one scale: what the holding
-- lands in a round, times everything that has to be taken off it, over 200,
-- with each hero one and a twentieth a pin counted twice (lift), and its men as
-- they stand now.
UPDATE public."Zone" z
SET "Power" = ROUND(
    (
        (10 + (GREATEST(1, z."Level") * 10 - 1) * 2) * p.lift
        + COALESCE(t."Strength", 0) * COALESCE(t."Count", 0)
    )
    * (
        (1500 + (GREATEST(1, z."Level") * 10 - 1) * 300) * p.lift
        + COALESCE(t."Hp", 0)::numeric * COALESCE(t."Count", 0)
        + z."TentHp"
    )
    / 200
)::bigint
FROM (
    SELECT "ZoneId", SUM(1 + 2 * 0.05 * "Rank") AS lift
    FROM public."Hero"
    WHERE "ZoneId" IS NOT NULL AND "UserId" IS NULL
    GROUP BY "ZoneId"
) p
LEFT JOIN public."Troop" t ON t."ZoneId" = p."ZoneId"
WHERE z."Id" = p."ZoneId";
