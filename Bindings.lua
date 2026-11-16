-- Freewood: Namen der Tastenbelegungen (Optionen > Tastaturbelegung). Die Belegungen selbst stehen in Bindings.xml.
local de = (GetLocale and GetLocale() == "deDE")
BINDING_CATEGORY_FREEWOOD = "Freewood"   -- eigener Bereich in Optionen > Tastaturbelegung (statt "AddOns")

BINDING_HEADER_FREEWOOD_BOARD = de and "Freewood Brett" or "Freewood Board"
BINDING_NAME_FREEWOOD_BOARD_TAB = de and "Brett auf/zu" or "Toggle Board"
