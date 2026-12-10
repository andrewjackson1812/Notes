-- ForeverPriceNotes 0.3.35: boss pins on the dungeon floor maps.
-- GENERATED from /workspace/fpn_dungeon_research/pins/mop_journal_usable_classic_pins.json
-- (research 2026-11-28). Source: Blizzard's Dungeon Journal (JournalEncounter map
-- coordinates, 0-1 on the same classic UiMap floors), MoP Classic 5.5.4.71089 via
-- wago.tools. Only the 107 bosses whose names match Forever 1.60.1 DungeonEncounter
-- in dungeons whose layout is unchanged from classic. Not used: Deadmines, Shadowfang
-- Keep, Stockade and Ragefire Chasm (Cataclysm remakes in the Journal), raids,
-- Scarlet Monastery, Scholomance, Zul'Gurub (no classic Journal), and Blackrock
-- Spire bosses with no Journal floor. No CMaNGOS data. Not checked in game.
-- Key = floor ui (MapDungeonFloors.lua); name = boss name as Forever lists it.
local _, ns = ...

ns.MAP_DUNGEON_BOSS_NOTE = "Boss positions from Blizzard's Dungeon Journal; not checked in game."
ns.MAP_DUNGEON_BOSSES = {
  [219] = {
    { name = "Hydromancer Velratha", x = 0.3362, y = 0.4484 },
    { name = "Gahz'rilla", x = 0.2809, y = 0.3828 },
    { name = "Antu'sul", x = 0.6462, y = 0.2766 },
    { name = "Theka the Martyr", x = 0.5314, y = 0.2623 },
    { name = "Witch Doctor Zum'rah", x = 0.4426, y = 0.1762 },
    { name = "Chief Ukorz Sandscalp", x = 0.4221, y = 0.3299 },
  },
  [220] = {
    { name = "Avatar of Hakkar", x = 0.2432, y = 0.4590 },
    { name = "Jammal'an the Prophet", x = 0.7609, y = 0.4590 },
    { name = "Shade of Eranikus", x = 0.6708, y = 0.8770 },
  },
  [221] = {
    { name = "Ghamoo-ra", x = 0.3333, y = 0.6069 },
    { name = "Gelihast", x = 0.5433, y = 0.5642 },
    { name = "Lady Sarevess", x = 0.1119, y = 0.3896 },
  },
  [222] = {
    { name = "Twilight Lord Kelris", x = 0.5239, y = 0.8082 },
    { name = "Aku'mai", x = 0.8552, y = 0.8642 },
  },
  [223] = {
    { name = "Old Serra'kis", x = 0.5866, y = 0.3090 },
  },
  [226] = {
    { name = "Grubbis", x = 0.7787, y = 0.6701 },
  },
  [227] = {
    { name = "Viscous Fallout", x = 0.7596, y = 0.4652 },
    { name = "Electrocutioner 6000", x = 0.2432, y = 0.6844 },
  },
  [228] = {
    { name = "Crowd Pummeler 9-60", x = 0.4317, y = 0.8832 },
  },
  [229] = {
    { name = "Mekgineer Thermaplugg", x = 0.3115, y = 0.3033 },
  },
  [230] = {
    { name = "Revelosh", x = 0.5342, y = 0.7254 },
    { name = "The Lost Dwarves", x = 0.5847, y = 0.9201 },
    { name = "Ironaya", x = 0.3730, y = 0.7398 },
    { name = "Ancient Stone Keeper", x = 0.4754, y = 0.4406 },
    { name = "Galgann Firehammer", x = 0.2678, y = 0.3279 },
    { name = "Grimlok", x = 0.2199, y = 0.2561 },
    { name = "Obsidian Sentinel", x = 0.2894, y = 0.5974 },
  },
  [231] = {
    { name = "Archaedas", x = 0.5533, y = 0.5041 },
  },
  [235] = {
    { name = "Guard Mol'dar", x = 0.6954, y = 0.7602 },
    { name = "Stomper Kreeg", x = 0.6120, y = 0.6926 },
    { name = "Guard Fengus", x = 0.4945, y = 0.7807 },
    { name = "Guard Slip'kik", x = 0.2664, y = 0.5717 },
    { name = "Captain Kromcrush", x = 0.3183, y = 0.5061 },
    { name = "Cho'Rush the Observer", x = 0.3195, y = 0.3037 },
    { name = "King Gordok", x = 0.3195, y = 0.2295 },
  },
  [236] = {
    { name = "Tendris Warpwood", x = 0.3361, y = 0.5369 },
    { name = "Illyanna Ravenoak", x = 0.2036, y = 0.7766 },
  },
  [237] = {
    { name = "Magister Kalendris", x = 0.3388, y = 0.4508 },
  },
  [238] = {
    { name = "Immol'thar", x = 0.3497, y = 0.5758 },
    { name = "Prince Tortheldrin", x = 0.6230, y = 0.2316 },
  },
  [239] = {
    { name = "Lethtendris", x = 0.4385, y = 0.4816 },
  },
  [240] = {
    { name = "Zevrim Thornhoof", x = 0.5751, y = 0.7439 },
    { name = "Hydrospawn", x = 0.5369, y = 0.7152 },
    { name = "Alzzin the Wildshaper", x = 0.5669, y = 0.2889 },
  },
  [242] = {
    { name = "High Interrogator Gerstahn", x = 0.4740, y = 0.9221 },
    { name = "Lord Roccor", x = 0.5560, y = 0.6701 },
    { name = "Houndmaster Grebmar", x = 0.5350, y = 0.5735 },
    { name = "Ring of Law", x = 0.4978, y = 0.6458 },
    { name = "Lord Incendius", x = 0.5642, y = 0.3115 },
    { name = "Fineous Darkvire", x = 0.6352, y = 0.2111 },
    { name = "Bael'Gar", x = 0.2514, y = 0.5348 },
  },
  [243] = {
    { name = "Phalanx", x = 0.4582, y = 0.5647 },
    { name = "Pyromancer Loregrain", x = 0.5492, y = 0.9488 },
    { name = "Warder Stilgiss", x = 0.6025, y = 0.6598 },
    { name = "General Angerforge", x = 0.3634, y = 0.8238 },
    { name = "Golem Lord Argelmach", x = 0.3648, y = 0.6516 },
    { name = "Hurley Blackbreath", x = 0.5057, y = 0.7048 },
    { name = "Ribbly Screwspigot", x = 0.5255, y = 0.6254 },
    { name = "Plugger Spazzring", x = 0.4772, y = 0.6571 },
    { name = "Ambassador Flamelash", x = 0.5383, y = 0.4857 },
    { name = "The Seven", x = 0.5383, y = 0.2480 },
    { name = "Magmus", x = 0.7964, y = 0.1189 },
    { name = "Emperor Dagran Thaurissan", x = 0.9098, y = 0.1189 },
  },
  [250] = {
    { name = "War Master Voone", x = 0.5246, y = 0.5451 },
  },
  [251] = {
    { name = "Shadow Hunter Vosh'gajin", x = 0.5533, y = 0.6926 },
    { name = "Mother Smolderweb", x = 0.6207, y = 0.7414 },
  },
  [252] = {
    { name = "Highlord Omokk", x = 0.3866, y = 0.5902 },
  },
  [253] = {
    { name = "Urok Doomhowl", x = 0.4549, y = 0.5574 },
  },
  [254] = {
    { name = "Quartermaster Zigris", x = 0.5396, y = 0.8443 },
    { name = "Halycon", x = 0.3798, y = 0.8402 },
    { name = "Gizrul the Slavener", x = 0.3948, y = 0.7930 },
  },
  [255] = {
    { name = "Overlord Wyrmthalak", x = 0.5751, y = 0.6004 },
    { name = "Pyroguard Emberseer", x = 0.3033, y = 0.2664 },
  },
  [279] = {
    { name = "Lady Anacondra", x = 0.3060, y = 0.4303 },
    { name = "Lord Cobrahn", x = 0.1667, y = 0.5676 },
    { name = "Lord Pythas", x = 0.1913, y = 0.3955 },
    { name = "Kresh", x = 0.3852, y = 0.3607 },
    { name = "Skum", x = 0.6230, y = 0.7439 },
    { name = "Lord Serpentis", x = 0.6161, y = 0.5389 },
    { name = "Verdan the Everliving", x = 0.5546, y = 0.4652 },
    { name = "Mutanus the Devourer", x = 0.3456, y = 0.1373 },
  },
  [280] = {
    { name = "Noxxion", x = 0.3620, y = 0.0984 },
    { name = "Razorlash", x = 0.1667, y = 0.3443 },
    { name = "Tinkerer Gizlock", x = 0.5096, y = 0.5307 },
    { name = "Lord Vyletongue", x = 0.3784, y = 0.7049 },
  },
  [281] = {
    { name = "Celebras the Cursed", x = 0.2459, y = 0.1434 },
    { name = "Landslide", x = 0.4085, y = 0.4877 },
    { name = "Rotgrip", x = 0.4139, y = 0.8176 },
    { name = "Princess Theradras", x = 0.2582, y = 0.7889 },
  },
  [300] = {
    { name = "Tuten'kash", x = 0.5943, y = 0.3402 },
    { name = "Mordresh Fire Eye", x = 0.8607, y = 0.4672 },
    { name = "Glutton", x = 0.3429, y = 0.6680 },
    { name = "Amnennar the Coldbringer", x = 0.4454, y = 0.6045 },
  },
  [301] = {
    { name = "Death Speaker Jargba", x = 0.8730, y = 0.4221 },
    { name = "Aggem Thorncurse", x = 0.8019, y = 0.5164 },
    { name = "Overlord Ramtusk", x = 0.5710, y = 0.3053 },
    { name = "Agathelos the Raging", x = 0.0806, y = 0.6885 },
    { name = "Charlga Razorflank", x = 0.2172, y = 0.3135 },
  },
  [317] = {
    { name = "Hearthsinger Forresten", x = 0.6052, y = 0.3135 },
    { name = "Timmy the Cruel", x = 0.5000, y = 0.1783 },
    { name = "Balnazzar", x = 0.2049, y = 0.8217 },
    { name = "The Unforgiven", x = 0.7350, y = 0.2049 },
  },
  [318] = {
    { name = "Baroness Anastari", x = 0.7459, y = 0.4693 },
    { name = "Nerub'enkan", x = 0.5724, y = 0.4611 },
    { name = "Maleki the Pallid", x = 0.6749, y = 0.2275 },
    { name = "Magistrate Barthilas", x = 0.5669, y = 0.1619 },
    { name = "Ramstein the Gorger", x = 0.4563, y = 0.1988 },
  },
}
