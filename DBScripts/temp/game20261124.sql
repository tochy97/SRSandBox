-- game20261124.sql: the changes of 2026-11-24 to a world's database (game_0,
-- and every world made from GenerateServer.sql), for one made before them.
-- GenerateServer.sql itself already lays a new world out this way, so a new
-- world needs none of this. It only adds, and is safe to run again.
--
-- Ten times the resource nodes: 5000 where GenerateServer.sql used to lay 500.
-- This tops the world up to 5000 of the eight resource node types (rm, rw, re,
-- rg, rm2, rf, re2, rg2), so on a world with 500 it adds 4500, and run a second
-- time it adds none. Diamond Friday's mines ('rd') are not counted.
--
-- Each new node is made exactly as GenerateServer.sql's PASS 2 makes one: its
-- type drawn from the eight, its level from the type's band, its stock
-- level * 2000 +/-15%, a Region, one body of Troops and five Heroes, and its
-- row on the BaseLock register.
--
-- One thing GenerateServer.sql does not do: this world already has players on
-- it, so each node's spot is drawn again until it lands clear of everything on
-- the register, the way BaseLockMutations.Blocked judges it (centre to centre,
-- a player's plot counted as 12 across whatever its row says, a lapsed hold
-- nobody's). A node that finds no clear spot in 50 draws is left out and
-- counted in the notice at the end; running the script again tries for it.
--
-- A world with no map yet is left alone: GenerateServer.sql lays it out, with
-- the 5000 already in it.

-- The rank one of a zone's heroes is raised at, per Zone.HeroRankFor; the same
-- function GenerateServer.sql defines. In pg_temp, so it is gone after.
CREATE OR REPLACE FUNCTION pg_temp.ai_hero_rank(kind TEXT, lvl INT) RETURNS INT
LANGUAGE sql VOLATILE AS $f$
    SELECT CASE WHEN kind = 'br' OR lvl >= 70 THEN 7
                ELSE 4 + floor(random() * 4)::INT END
$f$;

DO $$
DECLARE
    -- How many resource nodes a world should have (GenerateServer.sql's PASS 2).
    res_target      INT := 5000;
    res_have        INT;
    res_need        INT;

    -- A node's footprint (BaseLockMutations.Footprint: 5 for a resource node)
    -- and a player's plot (BaseLockMutations.PlayerFootprint).
    node_foot       DOUBLE PRECISION := 5;
    player_foot     DOUBLE PRECISION := 12;
    -- How many spots to draw for a node before giving it up.
    tries_max       INT := 50;
    tries           INT;
    clear           BOOLEAN;
    skipped         INT := 0;

    lvl             INT;
    factor          NUMERIC;
    tile_x          NUMERIC(6,2);
    tile_y          NUMERIC(6,2);

    zone_id         TEXT;
    zone_name       TEXT;
    zone_suffix     TEXT;

    -- Zone name arrays (mirrors ZoneNameGenerator in Common.cs)
    z_descriptors   TEXT[] := ARRAY[
                        'Shadow','Iron','Storm','Ash','Frost','Blood','Dark','Stone',
                        'Ember','Silver','Crimson','Black','Grim','Wild','Lost','Bleak',
                        'Ancient','Hollow','Doomed','Venom','Bone','Cursed','Fallen','Savage'
                    ];
    z_nouns         TEXT[] := ARRAY[
                        'Keep','Hold','Vale','Reach','Peak','Veil','Mire','Watch',
                        'Forge','Gate','Mark','Fell','Mere','Ridge','Bastion','Haven',
                        'Spire','Citadel','Outpost','Enclave','Expanse','Crossing','Wastes','Hollow'
                    ];
    z_suffixes      TEXT[] := ARRAY[
                        '','','','',
                        ' Pass',' Deep',' Ruins',' Depths',' End',' Reach'
                    ];

    -- Resource zone types, paired index for index with what each yields, as
    -- in GenerateServer.sql.
    res_types       TEXT[] := ARRAY['rm','rw','re','rg','rm2','rf','re2','rg2'];
    res_resources   TEXT[] := ARRAY['m','w','e','g','m','f','e','g'];
    res_i           INT;

    -- Level bands, as in GenerateServer.sql: a plain node 1-25, its deep twin
    -- 25-50, and wood and food, which have one node type each, 1-70.
    res_max         INT := 50;
    res_half        INT := 25;
    res_full        INT := 70;
    res_siblings    INT;
    res_stock       INT;
    res_gold        INT;
    res_metal       INT;
    res_food        INT;
    res_wood        INT;
    res_energy      INT;

    -- Hero name arrays (mirrors NameGenerator in Common.cs)
    prefixes        TEXT[] := ARRAY[
                        'Ka','Za','Ra','Lo','Mi','Va','Tor','Zen',
                        'Ar','Bel','Dan','Toe','Lu','Car','Il','Iv','Ton'
                    ];
    middles         TEXT[] := ARRAY[
                        'dor','mir','lan','vash','rin','thal','zor',
                        'vek','nus','us','in','an','it','was','uke'
                    ];
    h_suffixes      TEXT[] := ARRAY[
                        'ion','ar','eth','us','a','or','en','is',
                        'on','in','an','it','was','uke'
                    ];
    hero_name       TEXT;

    hero_id         TEXT;
    hero_num        INT;
    h_strength      NUMERIC(8,2);
    h_durability    NUMERIC(8,2);
    h_hp            INT;
    -- The level a node's heroes stand at: ten times the node's own.
    h_lvl           INT;
    ai_hero_factor  CONSTANT INT := 10;

    types           TEXT[] := ARRAY['attack','speed','defense'];
    fav             NUMERIC := 1.25;
    les             NUMERIC := 0.875;
    h_type          TEXT;
    h_str           NUMERIC(8,2);
    h_dur           NUMERIC(8,2);
    h_spd           NUMERIC(8,2);
    elements        TEXT[] := ARRAY['fire','water','earth','wind','lightning'];

    h_ranks         INT[];
    lift_sum        NUMERIC;

    t_count         INT;
    t_strength      NUMERIC(8,2);
    t_durability    NUMERIC(8,2);
    t_hp            INT;

    region_id       INT;
    rand_i          INT;
    zone_count      INT := 0;
    hero_count      INT := 0;

BEGIN

    IF NOT EXISTS (SELECT 1 FROM public."Zone" WHERE "Type" = 'bh') THEN
        RAISE NOTICE 'This world has no map yet; GenerateServer.sql lays it out, with % resource nodes. Nothing added.',
                     res_target;
        RETURN;
    END IF;

    SELECT count(*) INTO res_have FROM public."Zone" WHERE "Type" = ANY (res_types);
    res_need := res_target - res_have;
    IF res_need <= 0 THEN
        RAISE NOTICE 'This world already has % resource nodes (% wanted). Nothing added.', res_have, res_target;
        RETURN;
    END IF;

    SELECT COALESCE(MAX("Id"), 0) + 1 INTO region_id FROM public."Region";

    FOR rand_i IN 1..res_need LOOP

        -- A clear spot first: drawn again while it would reach into anything
        -- on the register. Every X and Y on it is a corner a tile short of the
        -- middle, so corners compare as the middles do.
        tries := 0;
        clear := FALSE;
        WHILE NOT clear AND tries < tries_max LOOP
            tries  := tries + 1;
            tile_x := ROUND((floor(random() * 3992) + 4)::NUMERIC, 2);
            tile_y := ROUND((floor(random() * 3992) + 4)::NUMERIC, 2);
            clear  := NOT EXISTS (
                SELECT 1
                FROM public."BaseLock" b
                WHERE NOT (b."Pending" AND b."ExpiresAt" IS NOT NULL
                           AND b."ExpiresAt" <= (now() AT TIME ZONE 'utc'))
                  AND abs(b."X" - tile_x) < (node_foot + CASE WHEN b."Kind" = 'u' THEN player_foot ELSE b."Width" END) / 2
                  AND abs(b."Y" - tile_y) < (node_foot + CASE WHEN b."Kind" = 'u' THEN player_foot ELSE b."Height" END) / 2
            );
        END LOOP;
        IF NOT clear THEN
            skipped := skipped + 1;
            CONTINUE;
        END IF;

        -- Type and Resource are drawn together so they always agree.
        res_i := (floor(random() * array_length(res_types, 1)) + 1)::INT;

        SELECT count(*) INTO res_siblings
        FROM unnest(res_resources) AS r
        WHERE r = res_resources[res_i];

        IF res_siblings = 1 THEN
            lvl := (floor(random() * res_full) + 1)::INT;
        ELSIF right(res_types[res_i], 1) = '2' THEN
            lvl := (floor(random() * (res_max - res_half + 1)) + res_half)::INT;
        ELSE
            lvl := (floor(random() * res_half) + 1)::INT;
        END IF;
        factor := lvl::NUMERIC / 10.0;

        zone_id := gen_random_uuid()::TEXT;

        zone_suffix := z_suffixes[(floor(random() * array_length(z_suffixes, 1)) + 1)::INT];
        zone_name   := z_descriptors[(floor(random() * array_length(z_descriptors, 1)) + 1)::INT]
                       || ' '
                       || z_nouns[(floor(random() * array_length(z_nouns, 1)) + 1)::INT]
                       || zone_suffix;

        res_stock := ROUND(lvl * 2000 * (0.85 + random() * 0.30))::INT;

        res_gold   := CASE WHEN res_resources[res_i] = 'g' THEN res_stock ELSE 0 END;
        res_metal  := CASE WHEN res_resources[res_i] = 'm' THEN res_stock ELSE 0 END;
        res_food   := CASE WHEN res_resources[res_i] = 'f' THEN res_stock ELSE 0 END;
        res_wood   := CASE WHEN res_resources[res_i] = 'w' THEN res_stock ELSE 0 END;
        res_energy := CASE WHEN res_resources[res_i] = 'e' THEN res_stock ELSE 0 END;

        -- The heroes at ten times the node's level, as GenerateServer.sql now
        -- lays them (ai_hero_factor); the node, its men and its camp at its own.
        h_lvl        := lvl * ai_hero_factor;
        h_strength   := 10 + (h_lvl - 1) * 2;
        h_durability := 10 + (h_lvl - 1) * 2;
        h_hp         := 1500 + (h_lvl - 1) * 300;
        t_count      := 155  + (lvl - 1) * 5;
        t_strength   := (10 + (lvl - 1) * 2) * 0.07;
        t_durability := (10 + (lvl - 1) * 2) * 0.07;
        t_hp         := ROUND((1500 + (lvl - 1) * 300) * 0.6);

        h_ranks  := ARRAY[]::INT[];
        lift_sum := 0;
        FOR hero_num IN 1..5 LOOP
            h_ranks  := h_ranks || pg_temp.ai_hero_rank(res_types[res_i], lvl);
            lift_sum := lift_sum + 1 + 2 * 0.05 * h_ranks[hero_num];
        END LOOP;

        INSERT INTO public."Zone" (
            "Id","Name","Type","Resource",
            "TentHp","CarrierStrength","Power","Hp",
            "X","Y","Level","Gold","Metal","Food","Wood","Energy","FullStock"
        ) VALUES (
            zone_id, zone_name,
            res_types[res_i],
            res_resources[res_i],
            ROUND((5 * (100 + (lvl - 1) * 200))::NUMERIC, 2),
            ROUND(500  * factor, 2),
            -- Power, on PowerScale.Of's scale, exactly as GenerateServer.sql
            -- writes it.
            ROUND(
                ((h_strength * lift_sum) + t_strength * t_count)
                * ((h_hp * lift_sum)
                    + t_hp::NUMERIC * t_count
                    + (5 * (100 + (lvl - 1) * 200)))
                / 200
            )::BIGINT,
            (1000  * factor)::INT,
            tile_x, tile_y, lvl,
            res_gold, res_metal, res_food, res_wood, res_energy,
            res_stock
        );
        zone_count := zone_count + 1;

        INSERT INTO public."BaseLock" ("Id","OwnerId","Kind","Pending","X","Y","Width","Height")
        VALUES (zone_id, zone_id, 'z', FALSE, tile_x, tile_y, node_foot, node_foot);

        INSERT INTO public."Region" (
            "Id","ZoneId","Name","IsCapital","AllianceId"
        ) VALUES (
            region_id, zone_id, 'Region ' || zone_name, FALSE, NULL
        );
        region_id := region_id + 1;

        INSERT INTO public."Troop" (
            "Id","ZoneId","Count","MaxCount","Hp","Level",
            "Strength","Durability","Speed","Experience","UpgradePoints"
        ) VALUES (
            gen_random_uuid()::TEXT, zone_id, t_count, t_count, t_hp, lvl,
            t_strength, t_durability, 2.0, 0, 0
        );

        FOR hero_num IN 1..5 LOOP
            hero_name := prefixes[(floor(random() * array_length(prefixes, 1)) + 1)::INT];
            IF random() > 0.5 THEN
                hero_name := hero_name
                             || middles[(floor(random() * array_length(middles, 1)) + 1)::INT];
            END IF;
            hero_name := hero_name
                         || h_suffixes[(floor(random() * array_length(h_suffixes, 1)) + 1)::INT];
            hero_id := gen_random_uuid()::TEXT;

            h_type := types[(floor(random() * array_length(types, 1)) + 1)::INT];
            h_str  := ROUND(h_strength * (CASE WHEN h_type = 'attack'  THEN fav ELSE les END), 2);
            h_dur  := ROUND(h_strength * (CASE WHEN h_type = 'defense' THEN fav ELSE les END), 2);
            h_spd  := ROUND(2.0        * (CASE WHEN h_type = 'speed'   THEN fav ELSE les END), 2);

            INSERT INTO public."Hero" (
                "Id","ZoneId","Name","Type","Element","Status",
                "Hp","HealTime","MaxHp","IsAI","IsRuler","Level","Experience",
                "Strength","Durability","Speed","SDLUpgradePoints","Position","Rank"
            ) VALUES (
                hero_id, zone_id, hero_name,
                h_type,
                elements[hero_num], 'active',
                h_hp, 0, h_hp, TRUE,
                CASE WHEN hero_num = 1 THEN TRUE ELSE FALSE END,
                h_lvl, 0,
                h_str, h_dur, h_spd, 0,
                hero_num, h_ranks[hero_num]
            );

            hero_count := hero_count + 1;
        END LOOP;

    END LOOP;

    RAISE NOTICE 'Had % resource nodes; added % (each with its Region, Troops and BaseLock row) and % heroes; % found no clear spot.',
                 res_have, zone_count, hero_count, skipped;

END $$;
