-- A world: one game database game_0 with everything in it: the
-- players as "User" rows, their heroes, buildings, troops, the map's zones
-- and the rest. Who may sign in is not here but in the main database
-- (main.sql), which names this world for each account and the "User" id it
-- holds here. Each world has a chat database of its own beside it chat_0,
-- from SRMessage's chat.sql. The API builds a world from this file where it
-- is empty see Setup. Run this against an empty database only; it drops
-- and rebuilds every table.

-- ********************** Functions **********************

-- FUNCTION: public.update_updated_column()

DROP FUNCTION IF EXISTS public.update_updated_column() CASCADE;

CREATE OR REPLACE FUNCTION public.update_updated_column()
    RETURNS trigger
    LANGUAGE 'plpgsql'
    COST 100
    VOLATILE NOT LEAKPROOF
AS $BODY$
BEGIN
    NEW.updated = CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$BODY$;

ALTER FUNCTION public.update_updated_column()
    OWNER TO postgres;

-- ********************** Tables **********************

---- Table: public.Alliance

DROP TABLE IF EXISTS public."Alliance" CASCADE;

CREATE TABLE IF NOT EXISTS public."Alliance"
(
    "Id" character(36) COLLATE pg_catalog."default" NOT NULL,
    "Name" text COLLATE pg_catalog."default",
    -- The badge in front of a member's name, and the colours the hall flies.
    -- Both are picked by whoever founds the alliance.
    "ShortName" text COLLATE pg_catalog."default",
    "Color" text COLLATE pg_catalog."default",
    -- What the name is written in over those colours. A banner can be any
    -- colour in the spectrum, and no rule picks readable lettering for all of
    -- them only the alliance can say. Null on one founded before there was
    -- one to pick, which every screen reads as white.
    "TextColor" text COLLATE pg_catalog."default",
    "X" numeric(6,2) NOT NULL,
    "Y" numeric(6,2) NOT NULL,
    "Level" integer NOT NULL,
    "Power" numeric(12,0) NOT NULL,
    -- The oil members have given in, and what skills are bought with. Bigint
    -- because a skill costs a million and a full tree is eight of them.
    "Donated" bigint NOT NULL DEFAULT 0,
    "Rank" text COLLATE pg_catalog."default",
    created timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT alliance_name_key UNIQUE ("Name"),
    CONSTRAINT alliance_pkey PRIMARY KEY ("Id")
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."Alliance"
    OWNER to postgres;

-- Trigger: alliance_updated_at

DROP TRIGGER IF EXISTS alliance_updated_at ON public."Alliance" CASCADE;

CREATE OR REPLACE TRIGGER alliance_updated_at
    BEFORE UPDATE
    ON public."Alliance"
    FOR EACH ROW
    EXECUTE FUNCTION public.update_updated_column();

-- The skills an alliance has taken. One row is the whole of it: a skill is
-- either taken or it is not, so the pair is both the identity and what stops
-- the same one being taken twice.
--
-- "Type" is a code out of Objects.json's AllianceSkillTypes and carries no
-- foreign key: the definitions are a file the server reads, not a table, so
-- there is nothing for the database to point at. The alliance is the only thing
-- a row references, and disbanding takes its skills with it.
--
-- An alliance's "Level" is the number of rows it has here.

---- Table: public.AllianceSkill

DROP TABLE IF EXISTS public."AllianceSkill" CASCADE;

CREATE TABLE IF NOT EXISTS public."AllianceSkill"
(
    "AllianceId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "Type" text COLLATE pg_catalog."default" NOT NULL,
    "Unlocked" timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT allianceskill_pkey PRIMARY KEY ("AllianceId", "Type"),
    CONSTRAINT allianceskill_alliance_fkey FOREIGN KEY ("AllianceId")
        REFERENCES public."Alliance" ("Id") ON DELETE CASCADE
)
TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."AllianceSkill"
    OWNER to postgres;

-- Where an alliance's members are to gather on the world map: one spot to an
-- alliance, set by its leadership, no row until it is set. A table of its own
-- rather than columns on "Alliance", which anybody can read: only the
-- alliance's own members are shown this. See AllianceRally.cs.

---- Table: public.AllianceRally

DROP TABLE IF EXISTS public."AllianceRally" CASCADE;

CREATE TABLE IF NOT EXISTS public."AllianceRally"
(
    "AllianceId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "X" integer NOT NULL,
    "Y" integer NOT NULL,
    "SetBy" character(36) COLLATE pg_catalog."default",
    "SetAt" timestamp with time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT alliancerally_pkey PRIMARY KEY ("AllianceId"),
    CONSTRAINT alliancerally_alliance_fkey FOREIGN KEY ("AllianceId")
        REFERENCES public."Alliance" ("Id") ON DELETE CASCADE
)
TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."AllianceRally"
    OWNER to postgres;

---- Table: public.User

DROP TABLE IF EXISTS public."User" CASCADE;

CREATE TABLE IF NOT EXISTS public."User"
(
    "Id" character(36) COLLATE pg_catalog."default" NOT NULL,
    "Name" text COLLATE pg_catalog."default",
    "X" numeric(6,2) NOT NULL,
    "Y" numeric(6,2) NOT NULL,
    "Level" integer NOT NULL,
    "TentHp" numeric(10,2) NOT NULL,
    "CarrierStrength" numeric(10,2) NOT NULL,
    "Power" numeric(12,0) NOT NULL,
    "WallLevel" integer NOT NULL DEFAULT 1,
    -- The palisade's own clock: the same three a "Building" row carries, kept
    -- here because the wall is not a building and has no row to keep them on.
    -- It waits on the capital's scale now, where it used to go up at once.
    "WallUpgrading" boolean NOT NULL DEFAULT false,
    -- When the player last opened their alliance's notices: the gifts its
    -- settlements sent everybody since are the unseen ones on the badge. Set
    -- again on joining an alliance.
    "GiftsSeen" timestamp with time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "WallStartTime" timestamp with time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "WallSeconds" integer NOT NULL DEFAULT 0,
    -- The player's picture: the file's name in the picture store on the
    -- server's disk, served under /pictures. Empty for the default.
    "Picture" text COLLATE pg_catalog."default" NOT NULL DEFAULT '',
    -- The frame the picture is drawn in: 'roses', 'hearts', 'gold', 'silver'
    -- or 'skulls', or empty for the plain edge. Drawn by the client and seen by
    -- everybody the picture is -- see PreferenceMutations.SavePortraitBorder.
    "PortraitBorder" text COLLATE pg_catalog."default" NOT NULL DEFAULT '',
    -- What the capital looks like on the world map: 'chinese', 'pyramid' or
    -- 'aztec', or empty for the game's own. Drawn by the client
    -- and seen by everybody -- see PreferenceMutations.SaveBaseLook.
    "BaseLook" text COLLATE pg_catalog."default" NOT NULL DEFAULT '',
    -- Whether this player's palisade is left off the world map, as everybody
    -- sees it -- see PreferenceMutations.SaveHideWalls.
    "HideWalls" boolean NOT NULL DEFAULT false,
    -- What has been knocked off the holding since it last stood whole. Its
    -- health is ten times its power less this, worked out rather than stored
    -- see User.Health and every raid on it that succeeds adds the
    -- attacker's base power here; attacking costs nothing. At the ceiling the
    -- base is moved and this goes back to nothing.
    "HealthLost" bigint NOT NULL DEFAULT 0,
    -- How far the player has got on the steal run: the highest bridge crossed,
    -- which is also the run's ranking see BridgeMutations.RunBoard.
    "StealRun" integer NOT NULL DEFAULT 0,
    -- The furthest bridge ever crossed on the run, kept when the week resets "StealRun".
    "StealRunBest" integer NOT NULL DEFAULT 0,
    -- And its lives: five falls a day, the falls today and the day they are
    -- for, and whether a bridge has been started and not yet finished, which
    -- counts as a fall when the next is started see BridgeMutations.RunLivesADay.
    "StealRunFalls" integer NOT NULL DEFAULT 0,
    "StealRunFallsDay" timestamp with time zone,
    "StealRunOpen" boolean NOT NULL DEFAULT false,
    -- The run's win streak: bridges crossed in a row without a fall, a bridge
    -- left unfinished counting as one. A crossing's diamonds are multiplied by
    -- it, x1 up to x5 see BridgeMutations.StreakTimes.
    "StealRunStreak" integer NOT NULL DEFAULT 0,
    -- The story's bridges crossed: one stands after every fifth level's
    -- fifth fight, 5.5, 10.5 and on, optional, crossed in order and paying
    -- once. The highest crossed, which is how many see
    -- BridgeMutations.CrossStoryBridge.
    "StoryBridges" integer NOT NULL DEFAULT 0,
    -- The ads watched today for a speed-up, and the day the count is for: a
    -- few a day, each a set time off a clock see AdMutations.SpeedUpsADay.
    "AdSpeedUps" integer NOT NULL DEFAULT 0,
    "AdSpeedUpsDay" timestamp with time zone,
    -- The duelling ring: the hero who stands for this player, and how that
    -- champion has fared. A drawn pass is neither a win nor a loss, so the
    -- two counts are the whole of the ranking see DuelMutations.
    "ChampionId" character(36) COLLATE pg_catalog."default",
    "DuelWins" integer NOT NULL DEFAULT 0,
    "DuelLosses" integer NOT NULL DEFAULT 0,
    -- The ring's all-time record, kept when the week resets the two above.
    "DuelWinsAll" integer NOT NULL DEFAULT 0,
    "DuelLossesAll" integer NOT NULL DEFAULT 0,
    -- The match standing in front of them: the player they were drawn against,
    -- or 'ai' for the tower's own champion, and nothing while they are not in
    -- a pass. Text rather than a player's id, since 'ai' is not one.
    "DuelOpponentId" text COLLATE pg_catalog."default",
    -- The rounds of that match, won and lost: best of three, the first to two
    -- takes it, and both back to nothing when it is decided or left.
    "DuelRoundsWon" integer NOT NULL DEFAULT 0,
    "DuelRoundsLost" integer NOT NULL DEFAULT 0,
    -- The day's allowance: five passes against the tower and five against other
    -- players, and the day the two counts belong to. A stamp from an older day
    -- is a fresh allowance see DuelMutations.MostADay.
    "DuelTowerPasses" integer NOT NULL DEFAULT 0,
    "DuelPlayerPasses" integer NOT NULL DEFAULT 0,
    "DuelPassesDay" timestamp with time zone,
    -- The camp standing at the gate: the zone whose company has come looking
    -- for this player, and nothing while none has. One at a time, and nothing
    -- may be sent out on the map while it stands -- see ChallengeMutations.
    "ChallengeZoneId" character(36) COLLATE pg_catalog."default",
    -- When a camp last came, which is two things: while the id above stands it
    -- is that camp's arrival, and once the challenge is answered it is left as
    -- the stamp the next draw is held off (ChallengeMutations.RestMinutes).
    "ChallengeAt" timestamp with time zone,
    -- When the camp at the gate must be answered by: two minutes after it came,
    -- or longer once the player has gone out to fight it by hand. Past it the
    -- server answers for them (ChallengeMutations.AnswerForThem). Null while
    -- no camp stands, and on one drawn before this was kept, which is held to
    -- its arrival plus the two minutes.
    "ChallengeAnswerBy" timestamp with time zone,
    -- Until when a white flag flies over the base, or null where none does:
    -- while it flies nobody may attack the base, player or camp -- see Shield.
    "ShieldUntil" timestamp with time zone,
    -- When this player last attacked another player: a white flag cannot be
    -- raised for half an hour after it (Shield.CooldownMinutes). Null where
    -- they never have.
    "PlayerAttackAt" timestamp with time zone,
    -- When "HealthLost" was last worked out: the holding mends from then, a
    -- hundredth of its most a minute (User.LostBy). Null on a row from before.
    "HealthLostAt" timestamp with time zone,
    -- The colours the player dresses their troops in, each 0xRRGGBB: armour,
    -- clothing, shield and plume. Null is "never chosen", and the client draws
    -- its own defaults. Only ever seen by this player -- see PreferenceMutations.
    "ArmyArmour" integer,
    "ArmyCloth" integer,
    "ArmyShield" integer,
    "ArmyPlume" integer,
    -- And the troops' accents (the gilt trim on helmet, armour and shield) and
    -- accessories (the skirt and the boots). Null is "never chosen" here too.
    "ArmyAccent" integer,
    "ArmyAccessory" integer,
    -- And their heroes, apart from the troops: the same four, with the plume
    -- and the cloak. Null is "never chosen", and the client then dresses heroes
    -- in the troops' colours above.
    "HeroArmour" integer,
    "HeroCloth" integer,
    "HeroShield" integer,
    "HeroPlume" integer,
    "HeroAccent" integer,
    "HeroAccessory" integer,
    -- What the troops are dressed as, and the heroes apart from them: the
    -- legion, the gladiator, the samurai and the rest, by the client's names.
    -- Null is "never chosen", the legionary -- see PreferenceMutations.ArmyLooks.
    "ArmyLook" text,
    "HeroLook" text,
    -- Where the player is in the tutorial guide: the steps done, by the guide's
    -- own ids, and whether they asked it to stop. Kept here so a new device
    -- takes up where the old one left off.
    "GuideDone" text[] NOT NULL DEFAULT '{}',
    "GuideOptedOut" boolean NOT NULL DEFAULT false,
    "Hp" integer NOT NULL,
    "Rank" text COLLATE pg_catalog."default",
    -- The six stores, bigint (User.Gold and the rest): they stopped at
    -- 2,147,483,647, which a capital's last levels cost more than and a gold
    -- Evolution Cup's ten billion diamonds could never have been saved for.
    "Gold" bigint NOT NULL,
    "Energy" bigint NOT NULL,
    "Metal" bigint NOT NULL,
    "Food" bigint NOT NULL,
    -- Timber. A store like the four above and nothing more yet: nothing is
    -- priced in it and no collector produces it, so it defaults to none and
    -- every existing player starts from there.
    "Wood" bigint NOT NULL DEFAULT 0,
    "Diamond" bigint NOT NULL,
    "ExpUpgradePoints" bigint NOT NULL,
    "EquipShards" integer,
    -- What special weapons are made from: won in events and nowhere else.
    "SpecialShards" integer NOT NULL DEFAULT 0,
    "AllianceId" character(36) COLLATE pg_catalog."default",
    "AlliancePosition" text COLLATE pg_catalog."default",
    created timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT user_name_key UNIQUE ("Name"),
    CONSTRAINT user_pkey PRIMARY KEY ("Id")
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."User"
    OWNER to postgres;

-- Trigger: user_updated_at

DROP TRIGGER IF EXISTS user_updated_at ON public."User" CASCADE;

CREATE OR REPLACE TRIGGER user_updated_at
    BEFORE UPDATE
    ON public."User"
    FOR EACH ROW
    EXECUTE FUNCTION public.update_updated_column();

---- Table: public.Zone

DROP TABLE IF EXISTS public."Zone" CASCADE;

CREATE TABLE IF NOT EXISTS public."Zone"
(
    "Id" character(36) COLLATE pg_catalog."default" NOT NULL,
    "Name" text COLLATE pg_catalog."default" NOT NULL,
    "Type" text COLLATE pg_catalog."default",
    "Resource" text COLLATE pg_catalog."default",
    "TentHp" numeric(10,2) NOT NULL,
    "CarrierStrength" numeric(10,2) NOT NULL,
    "Power" bigint NOT NULL,
    -- Its siege health once war is declared on it: twenty-five times its
    -- power see WarMutations.SiegeHpPerPower in long, since the
    -- strongest places' power is most of what an integer holds on its own.
    "Hp" bigint NOT NULL,
    "X" numeric(6,2) NOT NULL,
    "Y" numeric(6,2) NOT NULL,
    "Level" integer NOT NULL,
    "Gold" integer NOT NULL,
    "Metal" integer NOT NULL,
    "Food" integer NOT NULL,
    "Energy" integer NOT NULL,
    -- Timber. Nothing yields it yet there is no wood zone type so it is
    -- carried at none until there is.
    "Wood" integer NOT NULL DEFAULT 0,
    -- What a resource node held when it was laid down, so a screen can show
    -- how much of it is left against how much has been taken. Set with the
    -- stock at generation and again each time a worked-out node is laid
    -- down fresh (Zone.Restock); nothing for a settlement or a camp.
    "FullStock" integer NOT NULL DEFAULT 0,
    -- What a diamond mine holds, which stand on Fridays only -- see GameEvents.
    "Diamond" integer NOT NULL DEFAULT 0,
    created timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT zone_pkey PRIMARY KEY ("Id")
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."Zone"
    OWNER to postgres;

-- Trigger: zone_updated_at

DROP TRIGGER IF EXISTS zone_updated_at ON public."Zone" CASCADE;

CREATE OR REPLACE TRIGGER zone_updated_at
    BEFORE UPDATE
    ON public."Zone"
    FOR EACH ROW
    EXECUTE FUNCTION public.update_updated_column();

---- Table: public.Region

DROP TABLE IF EXISTS public."Region" CASCADE;

CREATE TABLE IF NOT EXISTS public."Region"
(
    "Id" integer NOT NULL,
    "ZoneId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "Name" text COLLATE pg_catalog."default" NOT NULL,
    "IsCapital" boolean NOT NULL,
    "AllianceId" character(36) COLLATE pg_catalog."default",
    -- When the alliance holding it took it, null while nobody does. Its
    -- revolts are counted in weeks from it -- see Revolt.
    "CapturedAt" timestamp without time zone,
    -- Mapped by Region.Type and never declared here, so a database built from
    -- this file came up without it and every read of a region -- the alliance
    -- roster, its halls, the war that takes one -- failed on the missing
    -- column. Nothing sets it or reads it yet; it is here because the model
    -- maps it, and a model that maps a column the schema does not have is a
    -- table nobody can select from.
    "Type" text COLLATE pg_catalog."default" NOT NULL DEFAULT '',
    created timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT region_pkey PRIMARY KEY ("Id")
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."Region"
    OWNER to postgres;

-- Trigger: region_updated_at

DROP TRIGGER IF EXISTS region_updated_at ON public."Region" CASCADE;

CREATE OR REPLACE TRIGGER region_updated_at
    BEFORE UPDATE
    ON public."Region"
    FOR EACH ROW
    EXECUTE FUNCTION public.update_updated_column();

---- Table: public.Hero

DROP TABLE IF EXISTS public."Hero" CASCADE;

CREATE TABLE IF NOT EXISTS public."Hero"
(
    "Id" character(36) COLLATE pg_catalog."default" NOT NULL,
    "UserId" character(36) COLLATE pg_catalog."default" NULL,
    "ZoneId" character(36) COLLATE pg_catalog."default" NULL,
    -- The settlement a player's hero is holding for their alliance, or null
    -- while he is at home -- see GarrisonMutations. Not "ZoneId", which is a
    -- settlement's own man.
    "GarrisonId" character(36) COLLATE pg_catalog."default" NULL,
    "Name" text COLLATE pg_catalog."default" NOT NULL,
    "Type" text COLLATE pg_catalog."default" NOT NULL,
    "Element" text COLLATE pg_catalog."default" NOT NULL,
    "Status" text COLLATE pg_catalog."default" NOT NULL,
    "Hp" integer NOT NULL,
    "HealTime" integer NOT NULL,
    "HealStart" timestamp with time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "MaxHp" integer NOT NULL,
    "IsAI" boolean NOT NULL,
    "IsRuler" boolean NOT NULL,
    "Level" integer NOT NULL,
    "Experience" integer,
    "Strength" numeric(8,2) NOT NULL,
    "Durability" numeric(8,2) NOT NULL,
    "Speed" numeric(8,2) NOT NULL,
    -- Blows a second, two to begin with -- see Hero.HitSpeed. What a swift
    -- weapon and Quick Hands lend is worked out on the read, never written here.
    "HitSpeed" numeric(8,2) NOT NULL DEFAULT 2,
    "SDLUpgradePoints" integer NOT NULL,
    "Position" integer NOT NULL DEFAULT 0,
    "ImageIndex" integer NOT NULL DEFAULT 0,
    -- How far the hero has been decorated, 0 through 7. Raised with
    -- Phalerae -- see Hero.RankCost, which is the rank cubed -- and paid
    -- for a handful at a time, with what has gone in so far banked in
    -- "RankProgress" until it covers the next one.
    "Rank" integer NOT NULL DEFAULT 0,
    "RankProgress" integer NOT NULL DEFAULT 0,
    -- How rare he is: 'bronze', 'silver' or 'gold' -- see Hero.Rarity. It
    -- colours his card and multiplies the share of his kind's stat he lends
    -- his party, once, twice or three times (ArmyBuffs.Kinship). A player's
    -- heroes are bronze; a holding's are drawn by its level as the world is
    -- laid (GenerateServer.sql).
    "Rarity" text COLLATE pg_catalog."default" NOT NULL DEFAULT 'bronze',
    created timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT hero_pkey PRIMARY KEY ("Id"),
    CONSTRAINT hero_user_fkey FOREIGN KEY ("UserId")
        REFERENCES public."User" ("Id"),
    CONSTRAINT hero_zone_fkey FOREIGN KEY ("ZoneId")
        REFERENCES public."Zone" ("Id"),
    -- A settlement taken off the map sends whoever was holding it home.
    CONSTRAINT hero_garrison_fkey FOREIGN KEY ("GarrisonId")
        REFERENCES public."Zone" ("Id") ON DELETE SET NULL
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."Hero"
    OWNER to postgres;

-- Trigger: hero_updated_at

DROP TRIGGER IF EXISTS hero_updated_at ON public."Hero" CASCADE;

CREATE OR REPLACE TRIGGER hero_updated_at
    BEFORE UPDATE
    ON public."Hero"
    FOR EACH ROW
    EXECUTE FUNCTION public.update_updated_column();

---- Table: public.Skill

DROP TABLE IF EXISTS public."Skill" CASCADE;

CREATE TABLE IF NOT EXISTS public."Skill"
(
    "Id" integer NOT NULL,
    "Level" integer NOT NULL,
    -- Which skill it is: the code of the usable spent to give it "msk",
    -- "cat", "arc". See Models/Shared/SkillUsable.cs.
    "Type" text COLLATE pg_catalog."default" NOT NULL DEFAULT '',
    "HeroId" text COLLATE pg_catalog."default" NULL,
    "UserId" text COLLATE pg_catalog."default" NOT NULL,
    created timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT skill_pkey PRIMARY KEY ("UserId","Id"),
    CONSTRAINT skill_user_fkey FOREIGN KEY ("UserId")
        REFERENCES public."User" ("Id"),
    CONSTRAINT skill_hero_fkey FOREIGN KEY ("HeroId")
        REFERENCES public."Hero" ("Id")
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."Skill"
    OWNER to postgres;

-- Trigger: skill_updated_at

DROP TRIGGER IF EXISTS skill_updated_at ON public."Skill" CASCADE;

CREATE OR REPLACE TRIGGER skill_updated_at
    BEFORE UPDATE
    ON public."Skill"
    FOR EACH ROW
    EXECUTE FUNCTION public.update_updated_column();

---- Table: public.Troop

DROP TABLE IF EXISTS public."Troop" CASCADE;

-- The men a side fields, one body per holding rather than one per hero.
-- Exactly one of "UserId" and "ZoneId" is set, and each holding has at most one
-- row, which the unique indexes at the end of the file are what actually enforce.
CREATE TABLE IF NOT EXISTS public."Troop"
(
    "Id" character(36) COLLATE pg_catalog."default" NOT NULL,
    "UserId" character(36) COLLATE pg_catalog."default",
    "ZoneId" character(36) COLLATE pg_catalog."default",
    "Count" integer NOT NULL,
    "MaxCount" integer NOT NULL,
    -- The batch in training: how many were bought, how long they were quoted,
    -- and when the clock started. RecruitCount is 0 when nobody is training.
    "RecruitCount" integer NOT NULL DEFAULT 0,
    "RecruitSeconds" integer NOT NULL DEFAULT 0,
    -- With the zone, matching Building."StartTime". EF maps a DateTime to
    -- timestamptz by default, and a column declared without one hands values
    -- back with an unspecified Kind that it then refuses to write again.
    "RecruitStart" timestamp with time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "Hp" integer NOT NULL,
    "Level" integer NOT NULL,
    "Strength" numeric(8,2) NOT NULL,
    "Durability" numeric(8,2) NOT NULL,
    "Speed" numeric(8,2) NOT NULL,
    -- Blows a second, two to begin with -- see Troop.HitSpeed. What Rapid Drill
    -- lends is worked out on the read, never written here.
    "HitSpeed" numeric(8,2) NOT NULL DEFAULT 2,
    "Experience" integer NOT NULL,
    "UpgradePoints" integer NOT NULL,
    -- How far the men have been decorated, 0 through 7, as a hero is: raised
    -- with Phalerae -- see Troop.RankCost, the rank cubed -- a handful at a
    -- time, with what has gone in so far banked in "RankProgress" until it
    -- covers the next one. Each rank lends their strength, defence and health a
    -- twentieth in a fight, never written into those columns.
    "Rank" integer NOT NULL DEFAULT 0,
    "RankProgress" integer NOT NULL DEFAULT 0,
    created timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT troop_pkey PRIMARY KEY ("Id"),
    CONSTRAINT troop_owner_chk CHECK (("UserId" IS NULL) <> ("ZoneId" IS NULL)),
    CONSTRAINT troop_user_fkey FOREIGN KEY ("UserId")
        REFERENCES public."User" ("Id") ON DELETE CASCADE,
    CONSTRAINT troop_zone_fkey FOREIGN KEY ("ZoneId")
        REFERENCES public."Zone" ("Id") ON DELETE CASCADE
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."Troop"
    OWNER to postgres;

-- Trigger: troop_updated_at

DROP TRIGGER IF EXISTS troop_updated_at ON public."Troop" CASCADE;

CREATE OR REPLACE TRIGGER troop_updated_at
    BEFORE UPDATE
    ON public."Troop"
    FOR EACH ROW
    EXECUTE FUNCTION public.update_updated_column();

---- Table: public.Equip

DROP TABLE IF EXISTS public."Equip" CASCADE;

CREATE TABLE IF NOT EXISTS public."Equip"
(
    "Id" integer NOT NULL,
    "UserId" character(36) NULL,
    "HeroId" character(36) NULL,
    "Level" integer NOT NULL,
    "Name" text NOT NULL,
    "Type" text COLLATE pg_catalog."default" NOT NULL,
    "Tier" text COLLATE pg_catalog."default" NOT NULL,
    "WeaponType" character varying(5) COLLATE pg_catalog."default",
    "ShardsRequired" integer,
    "ShardsConsumed" integer,
    -- The pins on the piece, out of seven, and what has been put towards the
    -- next one. The same Phalerae a hero wears see Gear.
    "Rank" integer NOT NULL DEFAULT 0,
    "RankProgress" integer NOT NULL DEFAULT 0,
    "BuffAmount" integer NOT NULL,
    "BuffType" character varying(5) COLLATE pg_catalog."default" NOT NULL,
    -- The skill a rare weapon fights with: 'throw', 'block' or 'bleed'. Null on
    -- everything else. See Gear.RareWeapons.
    "Special" text COLLATE pg_catalog."default",
    created timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT equip_pkey PRIMARY KEY ("Id"),
    CONSTRAINT equip_hero_fkey FOREIGN KEY ("HeroId")
        REFERENCES public."Hero" ("Id"),
    CONSTRAINT equip_user_fkey FOREIGN KEY ("UserId")
        REFERENCES public."User" ("Id")
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."Equip"
    OWNER to postgres;

-- Trigger: equip_updated_at

DROP TRIGGER IF EXISTS equip_updated_at ON public."Equip" CASCADE;

CREATE OR REPLACE TRIGGER equip_updated_at
    BEFORE UPDATE
    ON public."Equip"
    FOR EACH ROW
    EXECUTE FUNCTION public.update_updated_column();

---- Table: public.Building

DROP TABLE IF EXISTS public."Building" CASCADE;

CREATE TABLE IF NOT EXISTS public."Building"
(
    "UserId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "Id" integer NOT NULL,
    "Type" text COLLATE pg_catalog."default" NOT NULL,
    "Upgrading" boolean,
    "Level" integer NOT NULL,
    "StartTime" timestamp with time zone,
    "PreviousMinRequired" integer,
    "MinRequired" integer NOT NULL,
    "BuffAmount" integer,
    "BuffType" text COLLATE pg_catalog."default",
    "X" numeric(6,2),
    "Y" numeric(6,2),
    created timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT building_pkey PRIMARY KEY ("UserId", "Id"),
    CONSTRAINT building_user_fkey FOREIGN KEY ("UserId")
        REFERENCES public."User" ("Id")
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."Building"
    OWNER to postgres;

-- Trigger: building_updated_at

DROP TRIGGER IF EXISTS building_updated_at ON public."Building" CASCADE;

CREATE OR REPLACE TRIGGER building_updated_at
    BEFORE UPDATE
    ON public."Building"
    FOR EACH ROW
    EXECUTE FUNCTION public.update_updated_column();

---- Table: public.Buff

DROP TABLE IF EXISTS public."Buff" CASCADE;

CREATE TABLE IF NOT EXISTS public."Buff"
(
    "Id" integer NOT NULL,
    "UserId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "Amount" integer,
    "Type" text COLLATE pg_catalog."default",
    "EndTime" timestamp with time zone,
    "ApplyType" text COLLATE pg_catalog."default",
    created timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT buff_pkey PRIMARY KEY ("UserId", "Id"),
    CONSTRAINT buff_user_fkey FOREIGN KEY ("UserId")
        REFERENCES public."User" ("Id")
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."Buff"
    OWNER to postgres;

-- Trigger: buff_updated_at

DROP TRIGGER IF EXISTS buff_updated_at ON public."Buff" CASCADE;

CREATE OR REPLACE TRIGGER buff_updated_at
    BEFORE UPDATE
    ON public."Buff"
    FOR EACH ROW
    EXECUTE FUNCTION public.update_updated_column();

---- Table: public.Collector

DROP TABLE IF EXISTS public."Collector" CASCADE;

CREATE TABLE IF NOT EXISTS public."Collector"
(
    "UserId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "Id" integer NOT NULL,
    "Type" text COLLATE pg_catalog."default" NOT NULL,
    "LastCollect" timestamp with time zone,
    "Max" integer NOT NULL,
    "Base" numeric(6,2),
    "Level" integer,
    created timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT collector_pkey PRIMARY KEY ("UserId", "Id"),
    CONSTRAINT collector_user_fkey FOREIGN KEY ("UserId")
        REFERENCES public."User" ("Id")
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."Collector"
    OWNER to postgres;

-- Trigger: collector_updated_at

DROP TRIGGER IF EXISTS collector_updated_at ON public."Collector" CASCADE;

CREATE OR REPLACE TRIGGER collector_updated_at
    BEFORE UPDATE
    ON public."Collector"
    FOR EACH ROW
    EXECUTE FUNCTION public.update_updated_column();

---- Table: public.Research

DROP TABLE IF EXISTS public."Research" CASCADE;

CREATE TABLE IF NOT EXISTS public."Research"
(
    "UserId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "Id" integer NOT NULL,
    "Type" text COLLATE pg_catalog."default" NOT NULL,
    "Upgrading" boolean NOT NULL,
    "Level" integer NOT NULL,
    "StartTime" timestamp with time zone,
    "PreviousMinRequired" integer NOT NULL,
    "MinRequired" integer NOT NULL,
    "BuffAmount" integer NOT NULL,
    "BuffType" text COLLATE pg_catalog."default" NOT NULL,
    "Increment" integer NOT NULL,
    created timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT research_pkey PRIMARY KEY ("UserId", "Id"),
    CONSTRAINT research_user_fkey FOREIGN KEY ("UserId")
        REFERENCES public."User" ("Id")
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."Research"
    OWNER to postgres;

-- Trigger: research_updated_at

DROP TRIGGER IF EXISTS research_updated_at ON public."Research" CASCADE;

CREATE OR REPLACE TRIGGER research_updated_at
    BEFORE UPDATE
    ON public."Research"
    FOR EACH ROW
    EXECUTE FUNCTION public.update_updated_column();

---- Table: public.Usable

DROP TABLE IF EXISTS public."Usable" CASCADE;

CREATE TABLE IF NOT EXISTS public."Usable"
(
    "Id" integer NOT NULL,
    "UserId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "Type" text COLLATE pg_catalog."default" NOT NULL,
    "Category" text COLLATE pg_catalog."default" NOT NULL,
    "Amount" integer NOT NULL,
    "IsActive" boolean NOT NULL,
    "BuffAmount" integer NOT NULL,
    "BuffType" text COLLATE pg_catalog."default" NOT NULL,
    "ApplyType" text COLLATE pg_catalog."default",
    created timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT usable_pkey PRIMARY KEY ("UserId", "Id"),
    CONSTRAINT usable_user_fkey FOREIGN KEY ("UserId")
        REFERENCES public."User" ("Id")
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."Usable"
    OWNER to postgres;

-- Trigger: usable_updated_at

DROP TRIGGER IF EXISTS usable_updated_at ON public."Usable" CASCADE;

CREATE OR REPLACE TRIGGER usable_updated_at
    BEFORE UPDATE
    ON public."Usable"
    FOR EACH ROW
    EXECUTE FUNCTION public.update_updated_column();

---- Table: public.ArmyCombatStats

DROP TABLE IF EXISTS public."ArmyCombatStats" CASCADE;

CREATE TABLE IF NOT EXISTS public."ArmyCombatStats"
(
    "Id" serial PRIMARY KEY,
    "UserId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "Winner" boolean NOT NULL,
    "WinnerId" text NOT NULL,
    "WinnerName" text NOT NULL,
    "WinnerNewHp" integer NOT NULL,
    "LooserId" text NOT NULL,
    "LooserName" text NOT NULL,
    "LooserNewHp" integer NOT NULL,
    "FirstUserId" text NOT NULL,
    "SecondUserId" text NOT NULL,
    "Count" integer NOT NULL,
    "UserWallHp" integer NOT NULL DEFAULT -1,
    "EnemyWallHp" integer NOT NULL DEFAULT -1,
    "EnemyName" text NOT NULL DEFAULT '',
    "EnemyType" text NOT NULL DEFAULT '',
    -- Whether the player has looked at this record. False only on the copy
    -- filed for a player who was raided, until they open their history.
    "Seen" boolean NOT NULL DEFAULT true,
    -- Whether this fight took the last of the loser's health and moved their
    -- base. On both sides' copies.
    "Overrun" boolean NOT NULL DEFAULT false,
    -- Whether the attacker walked out of the fight rather than fighting it out:
    -- filed as a loss, with the battle as it stood. On both copies of a raid.
    "Forfeit" boolean NOT NULL DEFAULT false,
    -- Where whoever came at the player stood, on a defence's record: a camp's
    -- tents or the raider's base. Null on a fight the player went out to.
    "FromX" double precision,
    "FromY" double precision,
    -- The alliance war this fight was fought in, and the alliance the attacker
    -- fought for: on the attacker's own record of a fight against the other
    -- side's settlement or member while the two were at war. Null otherwise,
    -- and on a raided player's copy. What the war's battle history lists.
    "AllianceWarId" character(36) COLLATE pg_catalog."default",
    "AllianceWarSide" character(36) COLLATE pg_catalog."default",
    -- Whether this win's rewards are still owed: set as the player's own record
    -- of a win is filed, cleared as they are paid, so one win pays once. Never
    -- on a raided player's copy. See UserMutations.ClaimRewards.
    "RewardDue" boolean NOT NULL DEFAULT false,
    created timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT armyCombatStats_user_fkey FOREIGN KEY ("UserId")
        REFERENCES public."User" ("Id")
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."ArmyCombatStats"
    OWNER to postgres;

CREATE INDEX IF NOT EXISTS armycombatstats_alliancewar_idx
    ON public."ArmyCombatStats" ("AllianceWarId") WHERE "AllianceWarId" IS NOT NULL;
CREATE INDEX IF NOT EXISTS armycombatstats_reward_due_idx
    ON public."ArmyCombatStats" USING btree ("UserId") WHERE "RewardDue";
-- The Troops Killed event reads a stretch of them by when they were fought.
CREATE INDEX IF NOT EXISTS armycombatstats_created_idx
    ON public."ArmyCombatStats" USING btree (created);

-- Trigger: armyCombatStats_updated_at

DROP TRIGGER IF EXISTS armyCombatStats_updated_at ON public."ArmyCombatStats" CASCADE;

CREATE OR REPLACE TRIGGER armyCombatStats_updated_at
    BEFORE UPDATE
    ON public."ArmyCombatStats"
    FOR EACH ROW
    EXECUTE FUNCTION public.update_updated_column();

---- Table: public.SingleCombatStats

DROP TABLE IF EXISTS public."SingleCombatStats" CASCADE;

CREATE TABLE IF NOT EXISTS public."SingleCombatStats"
(
    "Id" serial PRIMARY KEY,
    "ArmyCombatStatsId" integer NOT NULL,
    "Index" integer NOT NULL,
    "UserId" text NOT NULL DEFAULT ''::text,
    "HeroId" character(36) NOT NULL,
    "HeroName" text NOT NULL,
    "HeroMaxHp" integer NOT NULL,
    "HeroLevel" integer NOT NULL,
    "HeroElement" text NOT NULL,
    "NewHeroHp" integer NOT NULL,
    "HeroDamageTaken" integer NOT NULL,
    "HeroHitCount" double PRECISION NOT NULL,
    "HeroDamageCaused" integer NOT NULL,
    "NewTroopCount" integer NOT NULL,
    "HurtTroopCount" integer NOT NULL,
    "DeadTroopCount" integer NOT NULL,
    "TroopLevel" integer NOT NULL,
    "TroopDamageCaused" integer NOT NULL,
    "TroopsWallDamage" integer NOT NULL,
    "Winner" boolean NOT NULL,
    "Count" integer NOT NULL,
    -- The hero and his men as they took the field, as JSON: his stats and
    -- what was lent on top of them, his kit, his specials, and his men's
    -- stats and how many went in (BattleSnapshot). What the battle report's
    -- Heroes and Troops tabs read. Null on a battle filed before it was kept.
    "Snapshot" text,
    created timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT singleCombatStat_armycombatstats_fkey FOREIGN KEY ("ArmyCombatStatsId")
        REFERENCES "ArmyCombatStats"("Id")
        ON DELETE CASCADE
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."SingleCombatStats"
    OWNER to postgres;

-- Trigger: singleCombatStats_updated_at

DROP TRIGGER IF EXISTS singleCombatStats_updated_at ON public."SingleCombatStats" CASCADE;

CREATE OR REPLACE TRIGGER singleCombatStats_updated_at
    BEFORE UPDATE
    ON public."SingleCombatStats"
    FOR EACH ROW
    EXECUTE FUNCTION public.update_updated_column();

---- Table: public.Story

DROP TABLE IF EXISTS public."Story" CASCADE;

CREATE TABLE IF NOT EXISTS public."Story"
(
    "Id" integer NOT NULL,
    "UserId" text NOT NULL,
    "Type" text NOT NULL,
    "Rating" integer NOT NULL,
    created timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT story_pkey PRIMARY KEY ("UserId", "Id"),
    CONSTRAINT story_user_fkey FOREIGN KEY ("UserId")
        REFERENCES "User"("Id")
        ON DELETE CASCADE
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."Story"
    OWNER to postgres;

-- Trigger: story_updated_at

DROP TRIGGER IF EXISTS story_updated_at ON public."Story" CASCADE;

CREATE OR REPLACE TRIGGER story_updated_at
    BEFORE UPDATE
    ON public."Story"
    FOR EACH ROW
    EXECUTE FUNCTION public.update_updated_column();

-- How far a player has got on one AI base's bridge. Progress is per base, not
-- per player: every settlement has its own set of ten crossings. An absent row
-- means level zero, so nothing has to be seeded.

---- Table: public.BridgeProgress

DROP TABLE IF EXISTS public."BridgeProgress" CASCADE;

CREATE TABLE IF NOT EXISTS public."BridgeProgress"
(
    "UserId" text COLLATE pg_catalog."default" NOT NULL,
    "ZoneId" text COLLATE pg_catalog."default" NOT NULL,
    "Level" integer NOT NULL DEFAULT 0,
    "Updated" timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT bridgeprogress_pkey PRIMARY KEY ("UserId", "ZoneId")
)
TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."BridgeProgress"
    OWNER to postgres;

-- Every campaign an alliance has declared against a settlement, and how far
-- that settlement was worn down while it lasted.
--
-- A war belongs to the alliance, not to whoever pressed the button, so the
-- player is nowhere in this table: every member sees the same war, and the
-- record outlives any of them. A war stamped with its declarer would leave the
-- history reading as a list of individuals, and a member who left would take
-- their part of it with them.
--
-- A row is never deleted. Standing down stamps "Ended" and leaves the row where
-- it is, which is what makes this a history as well as a state: an alliance's
-- record is every row it ever declared, and a war that could be deleted would
-- take that record with it. The war an alliance is currently waging is its row
-- with no "Ended" on it, and the partial unique index at the end of the file is
-- what holds it to one at a time.
--
-- "StartHp" is what the place stood at the day war was declared and never moves
-- again; "Hp" is what it was last seen at. The pair is the progress of the war,
-- which neither figure could tell on its own. Nothing pushes the second one
-- a raid writes the zone and knows nothing about who is campaigning against it
-- so it is brought up to date whenever the war is read.
--
-- The settlement is referenced and not copied, so its name, level and
-- coordinates are always the current ones.

---- Table: public.War

DROP TABLE IF EXISTS public."War" CASCADE;

CREATE TABLE IF NOT EXISTS public."War"
(
    -- character(36), not text: these carry foreign keys, and the ids they point
    -- at are declared that way. A guid is exactly thirty-six characters, so
    -- nothing is padded.
    "Id" character(36) COLLATE pg_catalog."default" NOT NULL,
    "ZoneId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "AllianceId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "StartHp" bigint NOT NULL DEFAULT 0,
    "Hp" bigint NOT NULL DEFAULT 0,
    "Declared" timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "Updated" timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    -- When it finished and how, and the two move together: 'c' called off, 'w'
    -- carried, 'r' carried and let go see War.Outcome. A record that only
    -- said a war had finished would be a list of dates which of them an
    -- alliance won is the whole of what it is for. The check used to know
    -- only 'c' and 'w', so releasing a fallen settlement fell over on it.
    "Ended" timestamp without time zone,
    "Outcome" text COLLATE pg_catalog."default",
    CONSTRAINT war_outcome_chk CHECK (
        ("Ended" IS NULL AND "Outcome" IS NULL)
        OR ("Ended" IS NOT NULL AND "Outcome" IN ('c', 'w', 'r'))),
    CONSTRAINT war_pkey PRIMARY KEY ("Id"),
    -- Disbanding takes the alliance's wars with it: there is nobody left to be
    -- waging them, and a record belonging to an alliance that no longer exists
    -- is a record nothing can read.
    CONSTRAINT war_alliance_fkey FOREIGN KEY ("AllianceId")
        REFERENCES public."Alliance" ("Id") ON DELETE CASCADE,
    CONSTRAINT war_zone_fkey FOREIGN KEY ("ZoneId")
        REFERENCES public."Zone" ("Id") ON DELETE CASCADE
)
TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."War"
    OWNER to postgres;

-- Alliance against alliance -- see AllianceWar. No clock: it lasts until one
-- side gives up ('s' in "Outcome", and "SurrenderedBy" says which). While it
-- does, every settlement either side holds is open to the other, and the two
-- counts are how many each has taken off the other.

---- Table: public.AllianceWar

DROP TABLE IF EXISTS public."AllianceWar" CASCADE;

CREATE TABLE IF NOT EXISTS public."AllianceWar"
(
    "Id" character(36) COLLATE pg_catalog."default" NOT NULL,
    "AttackerId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "DefenderId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "Declared" timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "Ended" timestamp without time zone,
    "Outcome" text COLLATE pg_catalog."default",
    "SurrenderedBy" character(36) COLLATE pg_catalog."default",
    "AttackerTaken" integer NOT NULL DEFAULT 0,
    "DefenderTaken" integer NOT NULL DEFAULT 0,
    -- 's' one side surrendered; 't' its twelve hours ran out, and the side
    -- that took more carried it.
    CONSTRAINT alliancewar_outcome_chk CHECK (
        ("Ended" IS NULL AND "Outcome" IS NULL)
        OR ("Ended" IS NOT NULL AND "Outcome" IN ('s', 't'))),
    CONSTRAINT alliancewar_pkey PRIMARY KEY ("Id"),
    -- Disbanding either side takes the war with it, as it does a War.
    CONSTRAINT alliancewar_attacker_fkey FOREIGN KEY ("AttackerId")
        REFERENCES public."Alliance" ("Id") ON DELETE CASCADE,
    CONSTRAINT alliancewar_defender_fkey FOREIGN KEY ("DefenderId")
        REFERENCES public."Alliance" ("Id") ON DELETE CASCADE
)
TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."AllianceWar"
    OWNER to postgres;

-- A captured settlement rising against the alliance holding it -- see Revolt.
-- Every seven days from its capture, for an hour; the rebels attack every five
-- minutes, and four of their wins ("Hp") free it. 'h' held, 'l' lost, 'c'
-- changed hands some other way while it went on.

---- Table: public.Revolt

DROP TABLE IF EXISTS public."Revolt" CASCADE;

CREATE TABLE IF NOT EXISTS public."Revolt"
(
    "Id" character(36) COLLATE pg_catalog."default" NOT NULL,
    "ZoneId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "AllianceId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "Window" timestamp without time zone NOT NULL,
    "Started" timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "Ended" timestamp without time zone,
    "Outcome" text COLLATE pg_catalog."default",
    "StartHp" integer NOT NULL DEFAULT 4,
    "Hp" integer NOT NULL DEFAULT 4,
    "Attacks" integer NOT NULL DEFAULT 0,
    "RebelWins" integer NOT NULL DEFAULT 0,
    CONSTRAINT revolt_outcome_chk CHECK (
        ("Ended" IS NULL AND "Outcome" IS NULL)
        OR ("Ended" IS NOT NULL AND "Outcome" IN ('h', 'l', 'c'))),
    CONSTRAINT revolt_pkey PRIMARY KEY ("Id"),
    CONSTRAINT revolt_zone_fkey FOREIGN KEY ("ZoneId")
        REFERENCES public."Zone" ("Id") ON DELETE CASCADE
)
TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."Revolt"
    OWNER to postgres;

-- Every attack the rebels make during a revolt, for the Alliance notices of the
-- alliance it rose against -- see RevoltAttack. "HpLeft" is the revolt's "Hp" after
-- it; "Fought" when it fell due; none in "Defenders" is a win without a fight.

---- Table: public.RevoltAttack

DROP TABLE IF EXISTS public."RevoltAttack" CASCADE;

CREATE TABLE IF NOT EXISTS public."RevoltAttack"
(
    "Id" integer GENERATED ALWAYS AS IDENTITY,
    "RevoltId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "Number" integer NOT NULL,
    "RebelsWon" boolean NOT NULL,
    "Defenders" integer NOT NULL DEFAULT 0,
    "HpLeft" integer NOT NULL,
    "Fought" timestamp without time zone NOT NULL,
    CONSTRAINT revoltattack_pkey PRIMARY KEY ("Id"),
    CONSTRAINT revoltattack_revolt_fkey FOREIGN KEY ("RevoltId")
        REFERENCES public."Revolt" ("Id") ON DELETE CASCADE
)
TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."RevoltAttack"
    OWNER to postgres;

-- Where everything stands on the world map, and how much ground it covers.
-- Every player and every zone has a row, so "is this spot free" is one query
-- against one table rather than a walk over Users and Zones working out each
-- footprint on the way past.
--
-- Pending = false is where the owner is now, and never lapses.
-- Pending = true  is a spot held while they decide whether to move there;
--                 ExpiresAt is the safety net for a client that never answers.
-- An owner may hold both at once, which is why the key is "Id" (the owner id,
-- or the owner id + ':p' for a pending row) rather than the owner.

---- Table: public.BaseLock

DROP TABLE IF EXISTS public."BaseLock" CASCADE;

CREATE TABLE IF NOT EXISTS public."BaseLock"
(
    "Id" text COLLATE pg_catalog."default" NOT NULL,
    "OwnerId" text COLLATE pg_catalog."default" NOT NULL,
    "Kind" text COLLATE pg_catalog."default" NOT NULL,
    "Pending" boolean NOT NULL DEFAULT false,
    "X" double precision NOT NULL,
    "Y" double precision NOT NULL,
    "Width" double precision NOT NULL,
    "Height" double precision NOT NULL,
    "ExpiresAt" timestamp without time zone,
    "Created" timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT baselock_pkey PRIMARY KEY ("Id")
)
TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."BaseLock"
    OWNER to postgres;

---- Table: public.March
--
-- The army -- or one hero -- out on the world map.
--
-- The key is the player and the hero, which is the lock: the army's attack
-- names no hero ('' in "HeroId"), so a player has one; a gathering run names the
-- hero digging, so a hero has one road and a player may have several out. A row
-- exists only while somebody is out; coming home deletes it.
--
-- Out and back are one row, not two. Both legs are the same distance, so
-- "Seconds" is what a leg takes and "Phase" says which stretch is being walked
-- -- 'o' out, 'w' working the node, 'b' back -- and each stretch restamps
-- "StartTime" rather than laying a second row, so there is never a moment where
-- a journey has two rows or none. "WorkSeconds" is the middle stretch, set when
-- a gathering run arrives and is put to work, and zero on an attack.
--
-- The destination is a kind and an id rather than a foreign key, because it may
-- be a player's holding or a settlement and those are different tables. Nothing
-- else about it is copied in: a place that is worn down or moved while the army
-- walks is met as it is on arrival.
--
-- Kept in step with march.sql, which is the same table for a database that is
-- already up.

DROP TABLE IF EXISTS public."March" CASCADE;

CREATE TABLE IF NOT EXISTS public."March"
(
    "UserId" character(36) COLLATE pg_catalog."default" NOT NULL,
    -- What it went to do: 'a' attack, 'g' gather, 'h' hold a settlement (a
    -- garrison: the walk there, and the walk home from it).
    "Errand" text COLLATE pg_catalog."default" NOT NULL,
    -- Where: 'u' a player's holding, 'z' a settlement or node.
    "TargetType" text COLLATE pg_catalog."default" NOT NULL,
    "TargetId" text COLLATE pg_catalog."default" NOT NULL,
    -- Where the place stood when they set out, its corner in tiles: the road
    -- there and back is drawn from here whatever becomes of the place -- a
    -- base overrun and moved, a camp pitched elsewhere. Null on a row written
    -- before it was kept, drawn off the place as it stands.
    "TargetX" double precision,
    "TargetY" double precision,
    -- The one hero sent to gather. Empty on an attack, which takes the lot.
    "HeroId" text COLLATE pg_catalog."default" NOT NULL DEFAULT '',
    -- Which stretch is being walked: 'o' out, 'w' working the node, 'b' back.
    "Phase" character(1) COLLATE pg_catalog."default" NOT NULL,
    "StartTime" timestamp with time zone NOT NULL,
    -- One leg, in seconds. An hour is the longest there is, corner to corner.
    "Seconds" integer NOT NULL,
    -- The work at the node, in seconds. Zero until a gather arrives; zero on an attack.
    "WorkSeconds" integer NOT NULL DEFAULT 0,
    created timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT march_pkey PRIMARY KEY ("UserId", "HeroId"),
    CONSTRAINT march_user_fkey FOREIGN KEY ("UserId")
        REFERENCES public."User" ("Id")
        ON DELETE CASCADE
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."March"
    OWNER to postgres;

-- Trigger: march_updated_at

DROP TRIGGER IF EXISTS march_updated_at ON public."March" CASCADE;

CREATE OR REPLACE TRIGGER march_updated_at
    BEFORE UPDATE
    ON public."March"
    FOR EACH ROW
    EXECUTE FUNCTION public.update_updated_column();

---- Table: public.NodeFight
--
-- Fights in the ring for a resource node another player is working.
--
-- A node is held by another player's hero on his way to it or digging it, and a
-- player who wants to send a hero there fights that hero first: sword, block or
-- push, best of three. One row a player a node. "LostAt" null is the fight
-- being fought (a player has one at most); set, it is a fight lost, which bars
-- fighting the same run again while it holds the node. A fight won is deleted:
-- the march that comes of it is the record.
--
-- Kept in step with temp/nodefight.sql, which adds the same table to a world
-- that is already up.

DROP TABLE IF EXISTS public."NodeFight" CASCADE;

CREATE TABLE IF NOT EXISTS public."NodeFight"
(
    "UserId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "ZoneId" character(36) COLLATE pg_catalog."default" NOT NULL,
    -- The hero this player would send, who stands for them in the ring.
    "HeroId" text COLLATE pg_catalog."default" NOT NULL,
    -- The run holding the node: its player and the hero on it.
    "FoeUserId" text COLLATE pg_catalog."default" NOT NULL,
    "FoeHeroId" text COLLATE pg_catalog."default" NOT NULL,
    "RoundsWon" integer NOT NULL DEFAULT 0,
    "RoundsLost" integer NOT NULL DEFAULT 0,
    "Started" timestamp with time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "LostAt" timestamp with time zone,
    CONSTRAINT nodefight_pkey PRIMARY KEY ("UserId", "ZoneId"),
    CONSTRAINT nodefight_user_fkey FOREIGN KEY ("UserId")
        REFERENCES public."User" ("Id") ON DELETE CASCADE,
    CONSTRAINT nodefight_zone_fkey FOREIGN KEY ("ZoneId")
        REFERENCES public."Zone" ("Id") ON DELETE CASCADE
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."NodeFight"
    OWNER to postgres;

---- Table: public.NodeFightRecord
--
-- A fight for a node once it was over: who came for it, who held it, which way
-- it went, and what the holder's hero brought home if he was beaten off
-- mid-dig. A record rather than a state, like "Haul": written when the match is
-- decided (or conceded) and never touched again, and read by both players.
-- The names and the node's place are copied in, since a node moves and a hero
-- is dismissed.
--
-- Kept in step with temp/nodefightrecord.sql, which adds the same table to a
-- world that is already up.

DROP TABLE IF EXISTS public."NodeFightRecord" CASCADE;

CREATE TABLE IF NOT EXISTS public."NodeFightRecord"
(
    "Id" integer NOT NULL GENERATED BY DEFAULT AS IDENTITY,
    "ChallengerId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "ChallengerName" text COLLATE pg_catalog."default" NOT NULL DEFAULT '',
    "ChallengerHeroName" text COLLATE pg_catalog."default" NOT NULL DEFAULT '',
    "HolderId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "HolderName" text COLLATE pg_catalog."default" NOT NULL DEFAULT '',
    "HolderHeroName" text COLLATE pg_catalog."default" NOT NULL DEFAULT '',
    "ZoneId" text COLLATE pg_catalog."default" NOT NULL,
    -- The node's kind as shown -- "Gold Ore" -- and where it stood.
    "ZoneName" text COLLATE pg_catalog."default" NOT NULL DEFAULT '',
    "X" double precision NOT NULL DEFAULT 0,
    "Y" double precision NOT NULL DEFAULT 0,
    -- Whether the challenger won, and the node went to them.
    "Won" boolean NOT NULL,
    -- What the holder's hero brought home, beaten off mid-dig: m, f, w, e, g.
    "Resource" text COLLATE pg_catalog."default" NOT NULL DEFAULT '',
    "Amount" integer NOT NULL DEFAULT 0,
    "Created" timestamp with time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT nodefightrecord_pkey PRIMARY KEY ("Id"),
    CONSTRAINT nodefightrecord_challenger_fkey FOREIGN KEY ("ChallengerId")
        REFERENCES public."User" ("Id") ON DELETE CASCADE,
    CONSTRAINT nodefightrecord_holder_fkey FOREIGN KEY ("HolderId")
        REFERENCES public."User" ("Id") ON DELETE CASCADE
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."NodeFightRecord"
    OWNER to postgres;

CREATE INDEX IF NOT EXISTS nodefightrecord_challenger_idx ON public."NodeFightRecord" ("ChallengerId");
CREATE INDEX IF NOT EXISTS nodefightrecord_holder_idx ON public."NodeFightRecord" ("HolderId");

---- Table: public.Craft
--
-- Work on the Crafter's bench.
--
-- One row to a player, which is the lock: one bench, one thing on it. A row
-- exists only while something is being made, and taking the work off the bench
-- deletes it.
--
-- What is being made is a kind and a code rather than a half-built row in
-- "Equip". Nothing exists until it is collected: a piece whose tier were rolled
-- at the press would be one the player could see the tier of before deciding to
-- wait for it, and one banked in "Equip" would have to be marked somehow as not
-- yet theirs.
--
-- The price is taken at the press rather than at the collection, or a bench
-- could be filled for nothing and emptied when the shards finally arrived.

DROP TABLE IF EXISTS public."Craft" CASCADE;

CREATE TABLE IF NOT EXISTS public."Craft"
(
    "UserId" character(36) COLLATE pg_catalog."default" NOT NULL,
    -- Which Crafter the work is on: the building's own id on that base. One
    -- order to a bench, and a base may raise more than one bench.
    "Id" integer NOT NULL DEFAULT 0,
    -- Which bench: 'e' equipment, 's' a skill.
    "Kind" text COLLATE pg_catalog."default" NOT NULL,
    -- What was ordered: a slot code on the one bench, a skill's code on the
    -- other.
    "Type" text COLLATE pg_catalog."default" NOT NULL,
    -- Which arm, where the order is for the weapon slot.
    "WeaponType" text COLLATE pg_catalog."default" NOT NULL DEFAULT '',
    -- The crafter's level when the order was placed, which is what decides how
    -- good a tier can be rolled. Kept, so a building raised while the work sat
    -- there does not improve work it had no hand in.
    "Level" integer NOT NULL DEFAULT 1,
    "StartTime" timestamp with time zone NOT NULL,
    -- A day at the first level, a quarter hour less at every one above it.
    "Seconds" integer NOT NULL,
    created timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT craft_pkey PRIMARY KEY ("UserId", "Id"),
    CONSTRAINT craft_user_fkey FOREIGN KEY ("UserId")
        REFERENCES public."User" ("Id")
        ON DELETE CASCADE
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."Craft"
    OWNER to postgres;

-- Trigger: craft_updated_at

DROP TRIGGER IF EXISTS craft_updated_at ON public."Craft" CASCADE;

CREATE OR REPLACE TRIGGER craft_updated_at
    BEFORE UPDATE
    ON public."Craft"
    FOR EACH ROW
    EXECUTE FUNCTION public.update_updated_column();

---- Table: public.GiftRecord
--
-- A held settlement's gift, paid to every member of the alliance holding it at
-- the end of a day (Gifts.PayDay, from EventDays.Open): for which alliance,
-- from where, and what every member was sent -- equip shards as the item, ten
-- a level of the place, and special shards beside them, five a level. A record
-- rather than a state, the way a haul is -- written as the day is paid and
-- never touched again, for the alliance's notices. The names are copied in
-- rather than joined: a settlement is renamed when it changes hands, and the
-- record says what happened with the names things had when it happened.
--
-- Gifts were collected, one item drawn from the catalogue, until 11-29: a
-- record from then names the member who collected it, and has no special
-- shards. The AllianceGift table kept each place's collection clock; nothing
-- reads it now, and a world that has it keeps it.

DROP TABLE IF EXISTS public."GiftRecord" CASCADE;

CREATE TABLE IF NOT EXISTS public."GiftRecord"
(
    "Id" integer NOT NULL GENERATED BY DEFAULT AS IDENTITY,
    -- The member who collected it, on a gift from before 11-29; null on every
    -- one since, which paid itself.
    "UserId" character(36) COLLATE pg_catalog."default",
    "UserName" text COLLATE pg_catalog."default" NOT NULL DEFAULT '',
    "AllianceId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "ZoneId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "ZoneName" text COLLATE pg_catalog."default" NOT NULL DEFAULT '',
    -- The settlement's level, which set how many were sent: ten equip shards
    -- and five special shards a level.
    "ZoneLevel" integer NOT NULL,
    "ItemType" text COLLATE pg_catalog."default" NOT NULL,
    "ItemDisplay" text COLLATE pg_catalog."default" NOT NULL DEFAULT '',
    -- How many of it every member was sent.
    "Amount" integer NOT NULL,
    -- And the special shards every member was sent with it; 0 on a gift from
    -- before 11-29.
    "SpecialShards" integer NOT NULL DEFAULT 0,
    created timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT giftrecord_pkey PRIMARY KEY ("Id"),
    CONSTRAINT giftrecord_user_fkey FOREIGN KEY ("UserId")
        REFERENCES public."User" ("Id")
        ON DELETE CASCADE
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."GiftRecord"
    OWNER to postgres;

---- Table: public.LastLoot
--
-- What each player's last won fight paid, so an ad watched on the rewards can
-- pay it once more (AdMutations.DoubleRewards). One row a player, written
-- over by every fight won, and marked once it has been doubled. Paid is the
-- shelf's entries as JSON, which is what is paid again; Lines the reward
-- panel's, which is what the double is answered with.

DROP TABLE IF EXISTS public."LastLoot" CASCADE;

CREATE TABLE IF NOT EXISTS public."LastLoot"
(
    "UserId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "Paid" text COLLATE pg_catalog."default" NOT NULL DEFAULT '[]',
    "Lines" text COLLATE pg_catalog."default" NOT NULL DEFAULT '[]',
    "PaidAt" timestamp with time zone NOT NULL,
    "Doubled" boolean NOT NULL DEFAULT false,
    CONSTRAINT lastloot_pkey PRIMARY KEY ("UserId"),
    CONSTRAINT lastloot_user_fkey FOREIGN KEY ("UserId")
        REFERENCES public."User" ("Id")
        ON DELETE CASCADE
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."LastLoot"
    OWNER to postgres;

---- Table: public.AdReward
--
-- Rewarded ads Google says were watched to the end, one row an ad view, written
-- by AdMob's server-side verification callback (AdVerification). "TransactionId"
-- is AdMob's own, so a callback sent twice is one row. "Placement" is what the
-- app said the ad was for, "double" or "speedup"; "UsedAt" is set once a reward
-- has been paid for it (AdMutations.TakeAd, while Ads:Verify is on). Rows older
-- than a week are let go.

DROP TABLE IF EXISTS public."AdReward" CASCADE;

CREATE TABLE IF NOT EXISTS public."AdReward"
(
    "TransactionId" text COLLATE pg_catalog."default" NOT NULL,
    "UserId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "Placement" text COLLATE pg_catalog."default" NOT NULL,
    "AdUnit" text COLLATE pg_catalog."default" NOT NULL DEFAULT '',
    "Created" timestamp with time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "UsedAt" timestamp with time zone,
    CONSTRAINT adreward_pkey PRIMARY KEY ("TransactionId"),
    CONSTRAINT adreward_user_fkey FOREIGN KEY ("UserId")
        REFERENCES public."User" ("Id")
        ON DELETE CASCADE
)
TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."AdReward"
    OWNER to postgres;

CREATE INDEX IF NOT EXISTS idx_adreward_unused ON public."AdReward" ("UserId", "Placement", "Created");

---- Table: public.FreebieClaim
--
-- What each player has taken of the shop's Freebies today (FreebieMutations):
-- one row a player and pack, saying whether the day's free pack and the extra
-- one an ad pays for have been taken. "Day" is the UTC day they are for; the
-- first claim of a new day rolls the row over.

DROP TABLE IF EXISTS public."FreebieClaim" CASCADE;

CREATE TABLE IF NOT EXISTS public."FreebieClaim"
(
    "UserId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "Pack" text COLLATE pg_catalog."default" NOT NULL,
    "Day" timestamp with time zone NOT NULL,
    "FreeTaken" boolean NOT NULL DEFAULT false,
    "AdTaken" boolean NOT NULL DEFAULT false,
    CONSTRAINT freebieclaim_pkey PRIMARY KEY ("UserId", "Pack"),
    CONSTRAINT freebieclaim_user_fkey FOREIGN KEY ("UserId")
        REFERENCES public."User" ("Id")
        ON DELETE CASCADE
)
TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."FreebieClaim"
    OWNER to postgres;

---- Table: public.TradeWagon
--
-- Each player's wagon from the Trade Center (TradeMutations): gold out, and
-- goods back an hour later. One row a player, written over by every wagon
-- sent, so it is both the wagon on the road and the day's allowance. Goods is
-- what it carries, as the reward lines' JSON -- what the screen shows and what
-- unloading pays. "Day" is the UTC day it was sent on, kept apart from
-- "StartTime" because a speed-up moves the start back, and one a day is read
-- off the day. "Draw" is which of the day's offers is on show, 0 for the
-- day's own and higher for each time new goods were bought, for the day in
-- "DrawDay" only (TradeMutations.RedrawTradeGoods). A row written only to
-- keep a draw, before any wagon has gone, is unloaded and dated 1970.

DROP TABLE IF EXISTS public."TradeWagon" CASCADE;

CREATE TABLE IF NOT EXISTS public."TradeWagon"
(
    "UserId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "Goods" text COLLATE pg_catalog."default" NOT NULL DEFAULT '[]',
    "Gold" integer NOT NULL DEFAULT 0,
    "Level" integer NOT NULL DEFAULT 0,
    "Day" timestamp with time zone NOT NULL,
    "StartTime" timestamp with time zone NOT NULL,
    "Seconds" integer NOT NULL DEFAULT 0,
    "Unloaded" boolean NOT NULL DEFAULT false,
    "Draw" integer NOT NULL DEFAULT 0,
    "DrawDay" timestamp with time zone,
    -- The set of goods improved, ten times over (TradeMutations.ImproveTradeGoods):
    -- the day and which of its draws. Once a set; another draw or day is another set.
    "ImprovedDay" timestamp with time zone,
    "ImprovedDraw" integer NOT NULL DEFAULT 0,
    CONSTRAINT tradewagon_pkey PRIMARY KEY ("UserId"),
    CONSTRAINT tradewagon_user_fkey FOREIGN KEY ("UserId")
        REFERENCES public."User" ("Id")
        ON DELETE CASCADE
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."TradeWagon"
    OWNER to postgres;

---- Table: public.ImmortalScore
--
-- Each player against The Immortal, the event's hero who cannot be killed
-- (ImmortalMutations): "Best" is the most damage done him in one fight, the
-- board's figure, and "BestAt" when, which settles a tie -- whoever got there
-- first. "Fights" is how many have been filed. "StartedAt" is the fight under
-- way, stamped when one starts and cleared when it is filed, so a fight is
-- filed once; null between fights. "DayBest" is the most in one fight on
-- "Day", the UTC day it is for, today's board's figure, and "DayBestAt"
-- when; a fight filed on a later day starts the day's afresh. "WeekBest",
-- "Week" (the week's Saturday) and "WeekBestAt" are the same for the week.

DROP TABLE IF EXISTS public."ImmortalScore" CASCADE;

CREATE TABLE IF NOT EXISTS public."ImmortalScore"
(
    "UserId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "Best" bigint NOT NULL DEFAULT 0,
    "BestAt" timestamp with time zone,
    "Fights" integer NOT NULL DEFAULT 0,
    "StartedAt" timestamp with time zone,
    "DayBest" bigint NOT NULL DEFAULT 0,
    "DayBestAt" timestamp with time zone,
    "Day" timestamp with time zone,
    "WeekBest" bigint NOT NULL DEFAULT 0,
    "WeekBestAt" timestamp with time zone,
    "Week" timestamp with time zone,
    CONSTRAINT immortalscore_pkey PRIMARY KEY ("UserId"),
    CONSTRAINT immortalscore_user_fkey FOREIGN KEY ("UserId")
        REFERENCES public."User" ("Id")
        ON DELETE CASCADE
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."ImmortalScore"
    OWNER to postgres;

-- The board reads them most damage first.
CREATE INDEX IF NOT EXISTS immortalscore_best_idx
    ON public."ImmortalScore" USING btree ("Best" DESC);
CREATE INDEX IF NOT EXISTS immortalscore_week_idx
    ON public."ImmortalScore" USING btree ("Week", "WeekBest" DESC);
CREATE INDEX IF NOT EXISTS immortalscore_day_idx
    ON public."ImmortalScore" USING btree ("Day", "DayBest" DESC);

---- Table: public.Haul
--
-- What a gathering run brought home: which hero, from which node, how much of
-- what, and when. A record rather than a state -- the march is the state of a
-- run and is gone when the hero is back in; this is written the moment the
-- haul goes into the stores and never touched again, so the battle history can
-- list a dig beside a fight.
--
-- The names are copied in rather than joined: a node moves, is worked out and
-- renamed, and a hero is dismissed. The record keeps the names things had when
-- it happened, the way a battle record keeps the enemy's.

DROP TABLE IF EXISTS public."Haul" CASCADE;

CREATE TABLE IF NOT EXISTS public."Haul"
(
    "Id" integer NOT NULL GENERATED BY DEFAULT AS IDENTITY,
    "UserId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "HeroId" text COLLATE pg_catalog."default" NOT NULL,
    "HeroName" text COLLATE pg_catalog."default" NOT NULL DEFAULT '',
    "ZoneId" text COLLATE pg_catalog."default" NOT NULL,
    -- The node's kind as shown -- "Metal Ore" -- not its generated place name.
    "ZoneName" text COLLATE pg_catalog."default" NOT NULL DEFAULT '',
    -- What was dug, as the resource's ApplyType code: m, f, w, e, g, d.
    "Resource" text COLLATE pg_catalog."default" NOT NULL,
    "Amount" integer NOT NULL,
    created timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    -- Where the node stood when it was dug, the corner the map anchors it by:
    -- a node dug out is laid down again elsewhere under the same id, and the
    -- record points at where the hero worked. Null on a row from before it.
    "X" double precision,
    "Y" double precision,
    CONSTRAINT haul_pkey PRIMARY KEY ("Id"),
    CONSTRAINT haul_user_fkey FOREIGN KEY ("UserId")
        REFERENCES public."User" ("Id")
        ON DELETE CASCADE
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."Haul"
    OWNER to postgres;

-- The events read a day's hauls.
CREATE INDEX IF NOT EXISTS haul_created_idx
    ON public."Haul" USING btree (created);

---- Table: public.EventDay
--
-- A day the events have been opened for. Writing the row is the claim on opening
-- it: the winners settled and Friday's mines laid or taken down, once (EventDays).

DROP TABLE IF EXISTS public."EventDay" CASCADE;

CREATE TABLE IF NOT EXISTS public."EventDay"
(
    "Day" timestamp with time zone NOT NULL,
    CONSTRAINT eventday_pkey PRIMARY KEY ("Day")
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."EventDay"
    OWNER to postgres;

---- Table: public.EventWinner
--
-- Who won each event's day or week, with the name they had then. "Event" is
-- gather, immortal, diamond, tower or kills; "Period" day or week; "Start" that day, or the
-- week's Saturday. See GameEvents.

DROP TABLE IF EXISTS public."EventWinner" CASCADE;

CREATE TABLE IF NOT EXISTS public."EventWinner"
(
    "Event" text COLLATE pg_catalog."default" NOT NULL,
    "Period" text COLLATE pg_catalog."default" NOT NULL,
    "Start" timestamp with time zone NOT NULL,
    "UserId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "Name" text COLLATE pg_catalog."default" NOT NULL DEFAULT '',
    "Score" bigint NOT NULL DEFAULT 0,
    CONSTRAINT eventwinner_pkey PRIMARY KEY ("Event", "Period", "Start"),
    CONSTRAINT eventwinner_user_fkey FOREIGN KEY ("UserId")
        REFERENCES public."User" ("Id")
        ON DELETE CASCADE
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."EventWinner"
    OWNER to postgres;

---- Table: public.EventReward
--
-- What an event paid each player when its day or week closed, and where they came:
-- the record for their notifications, the shards being on the player already.
-- "Event", "Period" and "Start" as EventWinner's above. See GameEvents.

DROP TABLE IF EXISTS public."EventReward" CASCADE;

CREATE TABLE IF NOT EXISTS public."EventReward"
(
    "Id" integer GENERATED ALWAYS AS IDENTITY,
    "UserId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "Event" text COLLATE pg_catalog."default" NOT NULL,
    "Period" text COLLATE pg_catalog."default" NOT NULL,
    "Start" timestamp with time zone NOT NULL,
    "Place" integer NOT NULL,
    "Score" bigint NOT NULL DEFAULT 0,
    "SpecialShards" integer NOT NULL DEFAULT 0,
    "EquipShards" integer NOT NULL DEFAULT 0,
    -- Treasure Maps the place won, on the shelf already (Diamond Friday's top three).
    "TreasureMaps" integer NOT NULL DEFAULT 0,
    "Seen" boolean NOT NULL DEFAULT false,
    "Created" timestamp with time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT eventreward_pkey PRIMARY KEY ("Id"),
    CONSTRAINT eventreward_user_fkey FOREIGN KEY ("UserId")
        REFERENCES public."User" ("Id")
        ON DELETE CASCADE
)
TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."EventReward"
    OWNER to postgres;

-- A treasure a Treasure Map has buried near a player's base, for them and their
-- alliance to send a hero to dig up. What it holds (Find) is rolled once; up to
-- twenty players each claim the same find (TreasureClaim), counted in Claims; a
-- spent or lapsed row is kept a week.
CREATE TABLE IF NOT EXISTS public."TreasureSite"
(
    "Id" character varying(36) NOT NULL,
    "OwnerId" character(36) NOT NULL,
    "X" double precision NOT NULL,
    "Y" double precision NOT NULL,
    "Created" timestamp without time zone NOT NULL DEFAULT (now() AT TIME ZONE 'utc'),
    "Expires" timestamp without time zone NOT NULL,
    "Find" integer NOT NULL DEFAULT 0,
    "Claims" integer NOT NULL DEFAULT 0,
    CONSTRAINT treasuresite_pkey PRIMARY KEY ("Id"),
    CONSTRAINT treasuresite_owner_fkey FOREIGN KEY ("OwnerId")
        REFERENCES public."User" ("Id")
        ON DELETE CASCADE
)
TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."TreasureSite"
    OWNER to postgres;

CREATE INDEX IF NOT EXISTS idx_treasuresite_ownerid ON public."TreasureSite" ("OwnerId");

-- One player's dig of one treasure: each player may dig a treasure once, and
-- the treasure is spent after TreasureSite."Claims" reaches twenty.
CREATE TABLE IF NOT EXISTS public."TreasureClaim"
(
    "SiteId" character varying(36) NOT NULL,
    "UserId" character(36) NOT NULL,
    "ClaimedAt" timestamp without time zone NOT NULL,
    "Loot" text NOT NULL DEFAULT '',
    CONSTRAINT treasureclaim_pkey PRIMARY KEY ("SiteId", "UserId"),
    CONSTRAINT treasureclaim_site_fkey FOREIGN KEY ("SiteId")
        REFERENCES public."TreasureSite" ("Id") ON DELETE CASCADE,
    CONSTRAINT treasureclaim_user_fkey FOREIGN KEY ("UserId")
        REFERENCES public."User" ("Id") ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_treasureclaim_userid ON public."TreasureClaim" ("UserId");


CREATE UNIQUE INDEX IF NOT EXISTS eventreward_once_uniq ON public."EventReward" ("Event", "Period", "Start", "UserId");
CREATE INDEX IF NOT EXISTS idx_eventreward_user ON public."EventReward" ("UserId", "Created" DESC);

---- Table: public.TowerScore
--
-- Each player's points in the Game Tower's event on one day, "LastAt" settling a
-- tie: a 1v1 match won, or a bridge crossed on the run for the first time. The
-- Today and Weekly boards are added up from these. See GameEvents.

DROP TABLE IF EXISTS public."TowerScore" CASCADE;

CREATE TABLE IF NOT EXISTS public."TowerScore"
(
    "UserId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "Day" timestamp with time zone NOT NULL,
    "Points" bigint NOT NULL DEFAULT 0,
    "LastAt" timestamp with time zone NOT NULL,
    CONSTRAINT towerscore_pkey PRIMARY KEY ("UserId", "Day"),
    CONSTRAINT towerscore_user_fkey FOREIGN KEY ("UserId")
        REFERENCES public."User" ("Id")
        ON DELETE CASCADE
)
TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."TowerScore"
    OWNER to postgres;

CREATE INDEX IF NOT EXISTS towerscore_day_idx ON public."TowerScore" USING btree ("Day");

---- Table: public.Purchase
--
-- Diamonds bought for real money, one row a payment, written in the same
-- transaction that credits them (DiamondPacks.Credit). "Store" is "apple",
-- "google" or "stripe"; "TransactionId" is Apple's transaction id, a hash of
-- Google's purchase token, or Stripe's checkout session id. The two are unique
-- together, which is what credits a payment once however often it is claimed.
-- "Amount" and "Currency" are what was paid, where the payment says (Stripe's,
-- in cents); null for the stores, which charge their own price.

DROP TABLE IF EXISTS public."Purchase" CASCADE;

CREATE TABLE IF NOT EXISTS public."Purchase"
(
    "Id" character(36) COLLATE pg_catalog."default" NOT NULL,
    "UserId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "Store" text COLLATE pg_catalog."default" NOT NULL,
    "TransactionId" text COLLATE pg_catalog."default" NOT NULL,
    "Pack" text COLLATE pg_catalog."default" NOT NULL,
    "Diamonds" integer NOT NULL,
    "Amount" bigint,
    "Currency" text COLLATE pg_catalog."default",
    "Created" timestamp with time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT purchase_pkey PRIMARY KEY ("Id"),
    CONSTRAINT purchase_user_fkey FOREIGN KEY ("UserId")
        REFERENCES public."User" ("Id")
        ON DELETE CASCADE
)
TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."Purchase"
    OWNER to postgres;

CREATE UNIQUE INDEX IF NOT EXISTS purchase_once_uniq ON public."Purchase" ("Store", "TransactionId");
CREATE INDEX IF NOT EXISTS idx_purchase_user ON public."Purchase" ("UserId", "Created" DESC);

-- A scout sent at a holding: who sent them, at what, whether they got a look
-- and what they saw -- the defence as the pre-battle screen draws it, at the
-- moment of the look, kept as text since a report is a picture of a moment.
-- For "Seconds" after it was sent the row is also a scout away from home,
-- which is what holds a player to the scouts they have. See Scout.cs and
-- ScoutMutations.

---- Table: public.Scout

DROP TABLE IF EXISTS public."Scout" CASCADE;

CREATE TABLE IF NOT EXISTS public."Scout"
(
    "Id" character(36) COLLATE pg_catalog."default" NOT NULL,
    "UserId" character(36) COLLATE pg_catalog."default" NOT NULL,
    "UserName" text COLLATE pg_catalog."default" NOT NULL DEFAULT '',
    -- "u" for a player's base, "z" for a settlement.
    "TargetType" text COLLATE pg_catalog."default" NOT NULL,
    "TargetId" text COLLATE pg_catalog."default" NOT NULL,
    "TargetName" text COLLATE pg_catalog."default" NOT NULL DEFAULT '',
    -- The chance the scout had, in percent: the sender's Watch Tower level, capped.
    "Chance" integer NOT NULL,
    "Success" boolean NOT NULL,
    "Report" text COLLATE pg_catalog."default" NOT NULL DEFAULT '',
    -- How long the scout is away: the walk there and home.
    "Seconds" integer NOT NULL,
    created timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT scout_pkey PRIMARY KEY ("Id"),
    CONSTRAINT scout_user_fkey FOREIGN KEY ("UserId")
        REFERENCES public."User" ("Id")
        ON DELETE CASCADE
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."Scout"
    OWNER to postgres;

---- Table: public.Sack

-- Stores taken off a player: who came for them, and how much of each was
-- carried off. The other direction from "Haul", and kept the same way -- a
-- record written the moment the stores come down and never touched again,
-- because it is the only thing that tells a player what a raid on them
-- actually cost; a battle record says they were attacked and says nothing
-- about the warehouse.
--
-- Three things file one: a camp at the gate given up, a camp at the gate that
-- won, and another player carrying the holding in a raid. All three are one
-- thing from the player's side -- a defence that was not made -- and all three
-- cost a twentieth of every store. See Sack.cs and ChallengeMutations.Sacked,
-- which is the one place any of it is worked out.
--
-- The amounts are what was taken, and they are a loss rather than a transfer:
-- nothing is credited to whoever came, whose own spoils are a separate
-- reckoning (UserMutations.GenerateRewards).

DROP TABLE IF EXISTS public."Sack" CASCADE;

CREATE TABLE IF NOT EXISTS public."Sack"
(
    "Id" integer NOT NULL GENERATED BY DEFAULT AS IDENTITY,
    "UserId" character(36) COLLATE pg_catalog."default" NOT NULL,
    -- Who came: "z" a camp off the world map, "u" another player.
    "ByType" text COLLATE pg_catalog."default" NOT NULL,
    "ById" text COLLATE pg_catalog."default" NOT NULL,
    -- Their name at the time.
    "ByName" text COLLATE pg_catalog."default" NOT NULL DEFAULT '',
    -- Where they came from -- the camp's tents or the raider's base -- as they
    -- stood when the stores came down. Kept, like the name, because neither
    -- stays put. Null on a row filed before this was kept.
    "FromX" double precision,
    "FromY" double precision,
    -- Whether it was given up rather than fought out. Only a camp's challenge
    -- can be given up, so this is false for every "u".
    "GaveUp" boolean NOT NULL DEFAULT false,
    -- What was taken, a share of stores that are bigint, so bigint too.
    "Gold" bigint NOT NULL DEFAULT 0,
    "Metal" bigint NOT NULL DEFAULT 0,
    "Food" bigint NOT NULL DEFAULT 0,
    "Wood" bigint NOT NULL DEFAULT 0,
    "Energy" bigint NOT NULL DEFAULT 0,
    -- Whether the player has seen it happen: false only for a camp the server
    -- answered for them while they were away, which counts on the history's
    -- badge until the history is opened. Every other sack is seen as it
    -- happens or is told by its own fight's record.
    "Seen" boolean NOT NULL DEFAULT true,
    created timestamp without time zone NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT sack_pkey PRIMARY KEY ("Id"),
    CONSTRAINT sack_user_fkey FOREIGN KEY ("UserId")
        REFERENCES public."User" ("Id")
        ON DELETE CASCADE
)

TABLESPACE pg_default;

ALTER TABLE IF EXISTS public."Sack"
    OWNER to postgres;

-- ********************** Indexes **********************

-- Index: fki_Hero_ArmyId_fkey

CREATE INDEX IF NOT EXISTS "fki_Hero_ArmyId_fkey"
    ON public."Hero" USING btree
    ("Id" COLLATE pg_catalog."default" ASC NULLS LAST)
    WITH (fillfactor=100, deduplicate_items=True)
    TABLESPACE pg_default;

-- Each holding has at most one body of men see the note over "Troop".
CREATE UNIQUE INDEX IF NOT EXISTS troop_user_uniq ON public."Troop" ("UserId") WHERE "UserId" IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS troop_zone_uniq ON public."Troop" ("ZoneId") WHERE "ZoneId" IS NOT NULL;

-- One war at a time, held where it cannot be forgotten and it is the alliance
-- that is held to one, not the member who happened to declare it. Partial, so
-- it means one *unfinished* war rather than one ever: the finished ones are the
-- record, and there is no limit on how many of those an alliance may have.
CREATE UNIQUE INDEX IF NOT EXISTS war_active_uniq
    ON public."War" ("AllianceId") WHERE "Ended" IS NULL;

-- Every settlement is a candidate for a siege by several players at once, so
-- the other direction "who is at war with this place" is worth an index.
CREATE INDEX IF NOT EXISTS idx_war_zoneid ON public."War" ("ZoneId");

-- One alliance war at a time for an alliance, as attacker or as defender.
CREATE UNIQUE INDEX IF NOT EXISTS alliancewar_attacker_active_uniq
    ON public."AllianceWar" ("AttackerId") WHERE "Ended" IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS alliancewar_defender_active_uniq
    ON public."AllianceWar" ("DefenderId") WHERE "Ended" IS NULL;

-- Who is holding a settlement is read by the settlement.
CREATE INDEX IF NOT EXISTS idx_hero_garrisonid ON public."Hero" ("GarrisonId");

-- One revolt a week a place.
CREATE UNIQUE INDEX IF NOT EXISTS revolt_zone_window_uniq ON public."Revolt" ("ZoneId", "Window");

-- One row an attack; also what stops two reads fighting the same one.
CREATE UNIQUE INDEX IF NOT EXISTS revoltattack_revolt_number_uniq ON public."RevoltAttack" ("RevoltId", "Number");

-- Every lookup is "what is near here", so the coordinates carry the index.
CREATE INDEX IF NOT EXISTS idx_baselock_xy ON public."BaseLock" ("X", "Y");

CREATE INDEX IF NOT EXISTS idx_haul_userid ON public."Haul" ("UserId");

-- A player's own scouts, and the scouts sent at them.
CREATE INDEX IF NOT EXISTS idx_scout_userid ON public."Scout" ("UserId");
CREATE INDEX IF NOT EXISTS idx_scout_target ON public."Scout" ("TargetType", "TargetId");

-- What has been taken off one player's stores, which is the only way this is
-- ever read: their own history, newest first.
CREATE INDEX IF NOT EXISTS idx_sack_userid ON public."Sack" ("UserId");

-- No two alliances with the same name, whatever the case. The server compares
-- them trimmed as well and keeps them trimmed (see Uniqueness.cs); this is what
-- refuses two foundings of one name landing at once.
CREATE UNIQUE INDEX IF NOT EXISTS alliance_name_lower_key ON public."Alliance" (lower("Name"));

CREATE INDEX IF NOT EXISTS idx_zone_level  ON public."Zone"  ("Level");
CREATE INDEX IF NOT EXISTS idx_hero_zoneid ON public."Hero"  ("ZoneId");
CREATE INDEX IF NOT EXISTS idx_region_zoneid ON public."Region" ("ZoneId");
-- "Gift" had an idx_gift_userid here; it became "AllianceGift", keyed on the
-- alliance and the place, which nothing reads since the gifts pay themselves.
-- The alliance's gift notices, newest first.
CREATE INDEX IF NOT EXISTS idx_giftrecord_alliance ON public."GiftRecord" ("AllianceId", created);
-- Troop had an idx_troop_heroid here. The men belong to the holding now, not to
-- a hero, and there has been no "HeroId" column since -- so the last statement
-- in the file was one that could only fail, taking the whole script with it.
-- What it was for is covered by troop_user_uniq and troop_zone_uniq above.


---- One special a hero, and no ballista

-- The same block as onespecial.sql, which is what a world built before either
-- change is put through. On a world this file has just built there is nothing
-- for it to find every table above is new and empty so it runs and changes
-- nothing; it is here so this file holds every rule the data is held to, and
-- the two cannot drift apart unseen. See onespecial.sql for the why of each
-- step. One DO is one statement, and all or nothing on its own.
--
-- 1. Every ballista becomes a catapult, on a hero and in a pack alike.
-- 2. A hero carrying more than one special keeps the first he was given, and
--    the rest go back into his player's pack, one item each.
-- 3. Stacks of the same special in one pack are put together, the way the
--    server stacks them (UsableMutations.CreateUsable).

DO $$
DECLARE
    r record;
    converted_heroes integer;
    converted_pack integer;
    returned integer := 0;
    merged integer := 0;
BEGIN
    -- 1. Ballistas into catapults.
    UPDATE public."Skill" SET "Type" = 'cat', updated = now() WHERE "Type" = 'bal';
    GET DIAGNOSTICS converted_heroes = ROW_COUNT;
    UPDATE public."Usable" SET "Type" = 'cat', updated = now()
        WHERE "Type" = 'bal' AND "ApplyType" = 'skl';
    GET DIAGNOSTICS converted_pack = ROW_COUNT;

    -- 2. Every special but each hero's first, back into the pack.
    FOR r IN
        SELECT "UserId", "Id", "Type"
        FROM (
            SELECT s."UserId", s."Id", s."Type",
                   row_number() OVER (PARTITION BY s."HeroId" ORDER BY s.created, s."Id") AS place
            FROM public."Skill" s
            WHERE s."HeroId" IS NOT NULL
        ) ranked
        WHERE place > 1
    LOOP
        -- Onto the stack the player already holds, or a new one of one.
        UPDATE public."Usable" u SET "Amount" = u."Amount" + 1, updated = now()
        WHERE (u."UserId", u."Id") = (
            SELECT x."UserId", x."Id" FROM public."Usable" x
            WHERE x."UserId" = r."UserId" AND x."Type" = r."Type" AND x."ApplyType" = 'skl'
            ORDER BY x."Id" LIMIT 1);
        IF NOT FOUND AND r."Type" <> '' THEN
            INSERT INTO public."Usable"
                ("Id", "UserId", "Type", "Category", "Amount", "IsActive", "BuffAmount", "BuffType", "ApplyType")
            VALUES (
                (SELECT coalesce(max(x."Id"), 0) + 1 FROM public."Usable" x WHERE x."UserId" = r."UserId"),
                r."UserId", r."Type", 'a', 1, true, 1, '', 'skl');
        END IF;
        DELETE FROM public."Skill" WHERE "UserId" = r."UserId" AND "Id" = r."Id";
        returned := returned + 1;
    END LOOP;

    -- 3. One stack per special per player: the rest added onto the first.
    FOR r IN
        SELECT "UserId", "Type", "Category", "BuffAmount", "BuffType", "IsActive",
               min("Id") AS keep, sum("Amount") AS total
        FROM public."Usable"
        WHERE "ApplyType" = 'skl'
        GROUP BY "UserId", "Type", "Category", "BuffAmount", "BuffType", "IsActive"
        HAVING count(*) > 1
    LOOP
        UPDATE public."Usable" SET "Amount" = r.total, updated = now()
            WHERE "UserId" = r."UserId" AND "Id" = r.keep;
        DELETE FROM public."Usable"
            WHERE "UserId" = r."UserId" AND "Type" = r."Type" AND "ApplyType" = 'skl'
              AND "Category" = r."Category" AND "BuffAmount" = r."BuffAmount"
              AND "BuffType" = r."BuffType" AND "IsActive" = r."IsActive"
              AND "Id" <> r.keep;
        merged := merged + 1;
    END LOOP;

    RAISE NOTICE 'ballistas made catapults: % on heroes, % pack stacks', converted_heroes, converted_pack;
    RAISE NOTICE 'specials returned to packs: %', returned;
    RAISE NOTICE 'pack stacks merged: %', merged;
END
$$;

---- Troop camps

-- The same block as troopcap.sql, which is what a world built before the
-- change is put through: every camp brought to 150 and five men a level
-- (155 at level 1, 500 at level 70), and each settlement's stored power
-- written again to match. On a world this file has just built there is
-- nothing for it to find the settlements are GenerateServer.sql's, run
-- after this file, and they are generated with these numbers so it runs
-- and changes nothing; it is here so this file holds every rule the data is
-- held to. See troopcap.sql for the why of each step.

DO $$
DECLARE
    zones_capped integer;
    players_capped integer;
    powered integer;
BEGIN
    -- 1. Settlements, by their own level. A camp at full strength stays at full
    --    strength, whichever way its room moved; one that has lost men keeps
    --    the men it has, up to the room.
    UPDATE public."Troop" t
       SET "MaxCount" = cap.n,
           "Count" = CASE WHEN t."Count" >= t."MaxCount" THEN cap.n ELSE LEAST(t."Count", cap.n) END,
           updated = now()
      FROM (SELECT "Id", CASE WHEN "Level" <= 0 THEN 0 ELSE 155 + ("Level" - 1) * 5 END AS n
              FROM public."Zone") cap
     WHERE t."ZoneId" = cap."Id"
       AND (t."MaxCount" <> cap.n OR t."Count" > cap.n);
    GET DIAGNOSTICS zones_capped = ROW_COUNT;

    -- 2. Players, by their Troop Camp ("at") once it is finished.
    UPDATE public."Troop" t
       SET "MaxCount" = cap.n,
           "Count" = LEAST(t."Count", cap.n),
           updated = now()
      FROM (SELECT "UserId", 155 + (max("Level") - 1) * 5 AS n
              FROM public."Building"
             WHERE "Type" = 'at' AND "Level" > 0
             GROUP BY "UserId") cap
     WHERE t."UserId" = cap."UserId"
       AND (t."MaxCount" <> cap.n OR t."Count" > cap.n);
    GET DIAGNOSTICS players_capped = ROW_COUNT;

    -- 3. Settlements' stored power, from the very figures GenerateServer.sql
    --    seeds a settlement with: five heroes of the level, lifted by the ranks
    --    they actually hold, and its men. A hero's rank lends him a twentieth a
    --    pin (Gear.PerRank), counted twice (PowerScale.GearWeight), so a party's
    --    share is the sum of 1 + 0.1 * rank over its heroes: five for a bare
    --    party, eight and a half for one all at rank 7. Read off the Hero rows
    --    rather than assumed, since the ranks are drawn (ai_hero_rank).
    UPDATE public."Zone" z
       SET "Power" = ROUND(
               ((s.h_strength * s.lift_sum) + s.t_strength * s.t_count)    -- what it lands
               * ((s.h_hp * s.lift_sum)                                    -- heroes' health
                   + s.t_hp::NUMERIC * s.t_count                           -- the men's
                   + (5 * (100 + (s.lvl - 1) * 200)))                      -- the camp
               / 200
           )::BIGINT
      FROM (SELECT zr."Id",
                   zr."Level" AS lvl,
                   (10 + (zr."Level" - 1) * 2)::NUMERIC(8,2)          AS h_strength,
                   1500 + (zr."Level" - 1) * 300                      AS h_hp,
                   155 + (zr."Level" - 1) * 5                         AS t_count,
                   ((10 + (zr."Level" - 1) * 2) * 0.07)::NUMERIC(8,2) AS t_strength,
                   ROUND((1500 + (zr."Level" - 1) * 300) * 0.6)::INT  AS t_hp,
                   COALESCE(hr.lift_sum, 5)                           AS lift_sum
              FROM public."Zone" zr
              LEFT JOIN (SELECT "ZoneId",
                                sum(1 + 2 * 0.05 * LEAST(GREATEST("Rank", 0), 7)) AS lift_sum
                           FROM public."Hero"
                          WHERE "ZoneId" IS NOT NULL
                          GROUP BY "ZoneId") hr ON hr."ZoneId" = zr."Id"
             WHERE zr."Level" > 0) s
     WHERE z."Id" = s."Id"
       AND z."Power" IS DISTINCT FROM ROUND(
               ((s.h_strength * s.lift_sum) + s.t_strength * s.t_count)
               * ((s.h_hp * s.lift_sum) + s.t_hp::NUMERIC * s.t_count + (5 * (100 + (s.lvl - 1) * 200)))
               / 200
           )::BIGINT;
    GET DIAGNOSTICS powered = ROW_COUNT;

    RAISE NOTICE 'settlement camps capped: %', zones_capped;
    RAISE NOTICE 'player camps capped: %', players_capped;
    RAISE NOTICE 'settlement power rewritten: %', powered;
END
$$;
