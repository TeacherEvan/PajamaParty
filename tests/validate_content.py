#!/usr/bin/env python3
"""Headless content validator for Prince Parody (content contract v2, plus the
additive contract v3 building-upgrade checks; ``schema_version`` stays 2).

Run from the workspace root:

    python3 tests/validate_content.py

This script discovers every JSON file under ``data/factions/`` and
``data/reference/`` and checks it against ``data/SCHEMA.md``. It is designed
to run with no Godot installation and with no third-party packages: missing
directories, missing files, unreadable files and malformed JSON are all
reported clearly instead of raising an uncaught exception.

Exit status is 0 only when every discovered file passes and every expected
Phase 1 file is present and valid.
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path
from typing import Any

# ---------------------------------------------------------------------------
# Contract constants (data/SCHEMA.md — content contract v2)
# ---------------------------------------------------------------------------

ROOT = Path(__file__).resolve().parents[1]
FACTION_DIR = ROOT / "data" / "factions"
REFERENCE_DIR = ROOT / "data" / "reference"

SCHEMA_VERSION = 2

ALLOWED_RESOURCES = frozenset(
    {
        "paperwork",
        "stamps",
        "approvals",
        "patience",
        "xp",
        "career_points",
        "reality_integrity",
    }
)
ALLOWED_TONES = frozenset({"deadpan", "slapstick", "surreal"})
ALLOWED_TRIGGERS = frozenset(
    {
        "any_time",
        "era_advance",
        "combat_won",
        "creep_cleared",
        "boss_defeated",
        "patience_zero",
        "saturation_high",
    }
)
ALLOWED_ROLES = frozenset(
    {"infantry", "support", "heavy", "recon", "airborne", "siege", "leader"}
)
STAT_KEYS = ("hp", "attack", "defense", "move", "upkeep", "headcount")

# --- Contract v3: building upgrades (additive; schema_version stays 2) ---
UPGRADE_COUNT = 5
UPGRADE_KEYS = ("id", "name", "level", "cost", "ability", "effects", "tone", "lore")
ABILITY_KEYS = ("kind", "name", "description", "params")
ABILITY_STATS = frozenset({"attack", "defense", "hp", "move"})
BANNED_UPGRADE_PHRASES = ("no further upgrades", "no further amendments")

# Closed ability-kind enum -> exact set of required params for each kind.
ABILITY_PARAMS: dict[str, tuple[str, ...]] = {
    "output": ("resource", "percent"),
    "aura_buff": ("stat", "amount", "radius"),
    "aura_debuff": ("stat", "amount", "radius"),
    "shield": ("amount", "radius"),
    "vision": ("radius",),
    "heal": ("amount", "radius"),
    "xp_boost": ("percent", "radius"),
    "saturation_relief": ("amount",),
    "discount": ("percent",),
    "decoy_field": ("radius",),
    "immunity": (),
    "automation": ("resource", "amount", "ticks"),
    "ward": ("amount",),
    "morale": ("amount",),
}

FACTION_KEYS = (
    "schema_version",
    "id",
    "name",
    "epithet",
    "motto",
    "capital",
    "signature_mechanic",
    "sigils",
    "tone_tags",
    "lore",
    "resources",
    "traits",
    "buildings",
    "units",
    "heroes",
    "agenda_cards",
    "events",
)
LORE_KEYS = (
    "origin",
    "deity_or_principle",
    "military_doctrine",
    "economy",
    "relationship_to_time",
    "signature_absurdity",
)

# section -> (expected count, required keys on every entry)
SECTION_SPECS: dict[str, tuple[int, tuple[str, ...]]] = {
    "traits": (5, ("id", "name", "effect", "tone", "lore")),
    "buildings": (
        10,
        (
            "id",
            "name",
            "tier",
            "cost",
            "produces",
            "effects",
            "hex_footprint",
            "blueprint_hint",
            "animation_hooks",
            "tone",
            "lore",
        ),
    ),
    "units": (
        10,
        (
            "id",
            "name",
            "role",
            "cost",
            "stats",
            "ability",
            "counters",
            "countered_by",
            "animation_hooks",
            "tone",
            "lore",
        ),
    ),
    "heroes": (
        2,
        ("id", "name", "title", "branches", "items", "death_flavor", "tone", "lore"),
    ),
    "agenda_cards": (
        10,
        ("id", "name", "tier", "shipment_delay_seconds", "effect", "tone", "lore"),
    ),
    "events": (
        20,
        ("id", "title", "description", "weight", "trigger", "tone", "lore", "choices"),
    ),
}

EXPECTED_FACTIONS = (
    "paperwork_hegemony",
    "cargo_cult_confederacy",
    "synergy_syndicate",
    "aesthetic_imperium",
    "revisionist_collective",
)
EXPECTED_REFERENCES = {
    "eras": 4,
    "biomes": 5,
    "global_events": 12,
    "generic_buildings": 10,
    "absurdity_annex": 12,
    "technologies": 12,
    "seasons": 4,
    "elements": 5,
    "wildlife": 10,
    "missions": 12,
    "deep_lore": 5,
    "underground": 6,
}
REFERENCE_KEYS = ("id", "name", "entries")

ID_RE = re.compile(r"^[a-z][a-z0-9]*(?:_[a-z0-9]+)*$")
LINE = "=" * 72
DASH = "-" * 72


# ---------------------------------------------------------------------------
# Small check harness
# ---------------------------------------------------------------------------


class Checker:
    """Accumulates checks, errors and warnings for a single file."""

    def __init__(self, label: str) -> None:
        self.label = label
        self.errors: list[str] = []
        self.warnings: list[str] = []
        self.checks = 0
        self.details = ""

    def require(self, condition: bool, message: str) -> bool:
        self.checks += 1
        if not condition:
            self.errors.append(message)
        return bool(condition)

    def warn(self, message: str) -> None:
        self.warnings.append(message)


def is_text(value: Any) -> bool:
    return isinstance(value, str) and bool(value.strip())


def is_number(value: Any) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def required_key(checker: Checker, obj: dict, key: str, ctx: str) -> Any:
    if checker.require(key in obj, f"{ctx}: missing required key '{key}'"):
        return obj[key]
    return None


def required_text(checker: Checker, obj: dict, key: str, ctx: str) -> None:
    if key in obj:
        checker.require(is_text(obj[key]), f"{ctx}.{key}: must be a non-empty string")


def required_dict(checker: Checker, obj: dict, key: str, ctx: str) -> dict | None:
    value = required_key(checker, obj, key, ctx)
    if value is None and key not in obj:
        return None
    if checker.require(
        isinstance(value, dict),
        f"{ctx}.{key}: expected an object, got {type(value).__name__}",
    ):
        return value
    return None


def required_list(checker: Checker, obj: dict, key: str, ctx: str) -> list | None:
    value = required_key(checker, obj, key, ctx)
    if value is None and key not in obj:
        return None
    if checker.require(
        isinstance(value, list),
        f"{ctx}.{key}: expected an array, got {type(value).__name__}",
    ):
        return value
    return None


def check_id(checker: Checker, value: Any, ctx: str) -> None:
    checker.require(is_text(value), f"{ctx}: id must be a non-empty string")
    if is_text(value):
        checker.require(
            bool(ID_RE.fullmatch(value)),
            f"{ctx}: id '{value}' must be snake_case (lowercase letters, digits, underscores)",
        )


def check_resource_dict(checker: Checker, value: Any, ctx: str) -> None:
    """Validate a resource-keyed object such as cost, produces or effects."""
    if not checker.require(
        isinstance(value, dict),
        f"{ctx}: expected a resource-keyed object, got {type(value).__name__}",
    ):
        return
    for key, amount in value.items():
        checker.require(
            key in ALLOWED_RESOURCES,
            f"{ctx}: unknown resource key '{key}' "
            f"(allowed: {', '.join(sorted(ALLOWED_RESOURCES))})",
        )
        checker.require(
            is_number(amount),
            f"{ctx}.{key}: amount must be a number, got {type(amount).__name__}",
        )


def check_effects(checker: Checker, value: Any, ctx: str) -> None:
    """Schema uses a list of tag strings; accept a resource dict as well."""
    if isinstance(value, dict):
        check_resource_dict(checker, value, ctx)
    elif isinstance(value, list):
        checker.require(
            all(is_text(tag) for tag in value),
            f"{ctx}: effect tags must be non-empty strings",
        )
    else:
        checker.require(
            False,
            f"{ctx}: expected a list of strings or a resource-keyed object, "
            f"got {type(value).__name__}",
        )


def check_tag_list(checker: Checker, obj: dict, key: str, ctx: str) -> None:
    tags = required_list(checker, obj, key, ctx)
    if tags is not None:
        checker.require(
            all(is_text(tag) for tag in tags),
            f"{ctx}.{key}: every tag must be a non-empty string",
        )


# ---------------------------------------------------------------------------
# Faction validation
# ---------------------------------------------------------------------------


def validate_lore(checker: Checker, lore: dict, ctx: str) -> None:
    for key in LORE_KEYS:
        required_text(checker, lore, key, f"{ctx}.{key}")


def validate_stats(checker: Checker, stats: dict, ctx: str) -> None:
    for key in STAT_KEYS:
        if key not in stats:
            checker.require(False, f"{ctx}: missing stat '{key}'")
            continue
        checker.require(
            is_number(stats[key]),
            f"{ctx}.{key}: stat must be a number, got {type(stats[key]).__name__}",
        )
    if is_number(stats.get("headcount")):
        checker.require(stats["headcount"] >= 1, f"{ctx}.headcount: must be at least 1")


def validate_named_description_pairs(
    checker: Checker, obj: dict, key: str, ctx: str
) -> None:
    """Validate arrays of {name, description} (hero abilities and items)."""
    items = required_list(checker, obj, key, ctx)
    if items is None:
        return
    checker.require(len(items) > 0, f"{ctx}.{key}: must contain at least one entry")
    for index, item in enumerate(items):
        item_ctx = f"{ctx}.{key}[{index}]"
        if not checker.require(
            isinstance(item, dict),
            f"{item_ctx}: expected an object, got {type(item).__name__}",
        ):
            continue
        required_text(checker, item, "name", item_ctx)
        required_text(checker, item, "description", item_ctx)


def validate_ability(checker: Checker, ability: dict, ctx: str) -> None:
    """Validate an upgrade's typed ability object (contract v3)."""
    for key in ABILITY_KEYS:
        required_key(checker, ability, key, ctx)
    required_text(checker, ability, "name", ctx)
    required_text(checker, ability, "description", ctx)

    kind = ability.get("kind")
    if "kind" in ability:
        checker.require(
            kind in ABILITY_PARAMS,
            f"{ctx}.kind: unknown ability kind '{kind}' "
            f"(allowed: {', '.join(sorted(ABILITY_PARAMS))})",
        )

    if "params" not in ability:
        return
    params = ability["params"]
    if not checker.require(
        isinstance(params, dict),
        f"{ctx}.params: expected an object, got {type(params).__name__}",
    ):
        return
    if kind not in ABILITY_PARAMS:
        return

    expected = set(ABILITY_PARAMS[kind])
    actual = set(params.keys())
    missing = sorted(expected - actual)
    extra = sorted(actual - expected)
    checker.require(
        not missing,
        f"{ctx}.params: kind '{kind}' is missing required key(s) {missing}",
    )
    checker.require(
        not extra,
        f"{ctx}.params: kind '{kind}' has unexpected key(s) {extra} "
        f"(allowed: {sorted(expected)})",
    )

    for key in expected & actual:
        value = params[key]
        v_ctx = f"{ctx}.params.{key}"
        if key == "stat":
            checker.require(
                value in ABILITY_STATS,
                f"{v_ctx}: must be one of {sorted(ABILITY_STATS)}, got {value!r}",
            )
        elif key == "resource":
            checker.require(
                value in ALLOWED_RESOURCES,
                f"{v_ctx}: unknown resource key '{value}' "
                f"(allowed: {', '.join(sorted(ALLOWED_RESOURCES))})",
            )
        elif key == "radius":
            checker.require(
                type(value) is int and 1 <= value <= 4,
                f"{v_ctx}: must be an integer 1..4, got {value!r}",
            )
        elif key == "percent":
            checker.require(
                is_number(value) and 1 <= value <= 100,
                f"{v_ctx}: must be a number 1..100, got {value!r}",
            )
        elif key == "ticks":
            checker.require(
                is_number(value) and value >= 1,
                f"{v_ctx}: must be a number >= 1, got {value!r}",
            )
        elif key == "amount":
            checker.require(
                is_number(value),
                f"{v_ctx}: must be a number, got {type(value).__name__}",
            )


def validate_upgrades(
    checker: Checker,
    building: dict,
    building_id: str,
    ctx: str,
    global_ids: dict[str, str],
) -> set[str]:
    """Validate a building's five nested upgrades (contract v3).

    Returns the set of valid upgrade tones so they can be folded into the
    faction-wide tone mix. Every check is defensive: missing or wrongly typed
    keys yield clear errors rather than exceptions.
    """
    found_tones: set[str] = set()
    upgrades = required_list(checker, building, "upgrades", ctx)
    if upgrades is None:
        return found_tones

    checker.require(
        len(upgrades) == UPGRADE_COUNT,
        f"{ctx}.upgrades: expected exactly {UPGRADE_COUNT} upgrades, "
        f"got {len(upgrades)}",
    )

    levels: set[int] = set()
    totals: dict[int, float] = {}
    expected_levels = set(range(1, UPGRADE_COUNT + 1))

    for index, upgrade in enumerate(upgrades):
        u_ctx = f"{ctx}.upgrades[{index}]"
        if not checker.require(
            isinstance(upgrade, dict),
            f"{u_ctx}: expected an object, got {type(upgrade).__name__}",
        ):
            continue

        for key in UPGRADE_KEYS:
            required_key(checker, upgrade, key, u_ctx)

        ident = upgrade.get("id")
        level = upgrade.get("level")
        valid_level = type(level) is int and 1 <= level <= UPGRADE_COUNT
        checker.require(
            valid_level,
            f"{u_ctx}.level: must be an integer 1..{UPGRADE_COUNT}, got {level!r}",
        )
        if valid_level:
            levels.add(level)

        if is_text(ident):
            check_id(checker, ident, f"{u_ctx}.id")
            if valid_level:
                expected_id = f"{building_id}_upgrade_0{level}"
                checker.require(
                    ident == expected_id,
                    f"{u_ctx}.id: '{ident}' must equal '{expected_id}' "
                    "(pattern <building_id>_upgrade_0<level>)",
                )
            if ident in global_ids:
                checker.require(
                    False,
                    f"{u_ctx}.id: duplicate id '{ident}' across sections "
                    f"(also in '{global_ids[ident]}')",
                )
            else:
                global_ids[ident] = "building_upgrades"

        if "name" in upgrade:
            required_text(checker, upgrade, "name", u_ctx)
        if "lore" in upgrade:
            required_text(checker, upgrade, "lore", u_ctx)

        if "tone" in upgrade:
            tone = upgrade["tone"]
            checker.require(
                tone in ALLOWED_TONES,
                f"{u_ctx}.tone: tone '{tone}' is not one of {sorted(ALLOWED_TONES)}",
            )
            if tone in ALLOWED_TONES:
                found_tones.add(tone)

        if "cost" in upgrade:
            cost = upgrade["cost"]
            check_resource_dict(checker, cost, f"{u_ctx}.cost")
            if isinstance(cost, dict):
                for resource, amount in cost.items():
                    if is_number(amount):
                        checker.require(
                            amount >= 1,
                            f"{u_ctx}.cost.{resource}: amount must be >= 1 "
                            f"(positive), got {amount!r}",
                        )
                if valid_level:
                    totals[level] = sum(
                        amount for amount in cost.values() if is_number(amount)
                    )

        if "effects" in upgrade:
            effects = required_list(checker, upgrade, "effects", u_ctx)
            if effects is not None:
                checker.require(
                    all(is_text(tag) for tag in effects),
                    f"{u_ctx}.effects: every effect must be a non-empty string",
                )
                for e_index, tag in enumerate(effects):
                    if not is_text(tag):
                        continue
                    lowered = tag.lower()
                    for phrase in BANNED_UPGRADE_PHRASES:
                        checker.require(
                            phrase not in lowered,
                            f"{u_ctx}.effects[{e_index}]: upgrades must not "
                            f"contain banned phrase '{phrase}'",
                        )

        if "ability" in upgrade:
            ability = upgrade["ability"]
            if checker.require(
                isinstance(ability, dict),
                f"{u_ctx}.ability: expected an object, got {type(ability).__name__}",
            ):
                validate_ability(checker, ability, f"{u_ctx}.ability")

    checker.require(
        levels == expected_levels,
        f"{ctx}.upgrades: levels must be exactly {sorted(expected_levels)}, "
        f"got {sorted(levels)}",
    )
    for level in range(2, UPGRADE_COUNT + 1):
        if level in totals and (level - 1) in totals:
            checker.require(
                totals[level] > totals[level - 1],
                f"{ctx}.upgrades: total cost must rise with level "
                f"(level {level} total {totals[level]} must exceed "
                f"level {level - 1} total {totals[level - 1]})",
            )

    return found_tones


def validate_entry(
    checker: Checker, section: str, entry: dict, ctx: str, global_ids: dict[str, str]
) -> set[str]:
    """Validate one content entry. Returns the set of valid tones it contains."""
    ident = entry.get("id", "?")
    tone = entry.get("tone")
    tones: set[str] = set()

    # Identity / naming. Events use `title` rather than `name`.
    if section == "events":
        required_text(checker, entry, "title", ctx)
    else:
        required_text(checker, entry, "name", ctx)
    if section != "events":
        required_text(checker, entry, "lore", ctx)
    else:
        required_text(checker, entry, "description", ctx)

    if "tone" in entry:
        checker.require(
            tone in ALLOWED_TONES,
            f"{ctx}: tone '{tone}' is not one of {sorted(ALLOWED_TONES)}",
        )
        if tone in ALLOWED_TONES:
            tones.add(tone)

    if section == "traits":
        required_text(checker, entry, "effect", ctx)

    elif section == "buildings":
        if is_number(entry.get("tier")):
            checker.require(entry["tier"] >= 1, f"{ctx}.tier: must be at least 1")
        else:
            checker.require(False, f"{ctx}.tier: must be a positive integer")
        check_resource_dict(checker, entry.get("cost"), f"{ctx}.cost")
        check_resource_dict(checker, entry.get("produces"), f"{ctx}.produces")
        check_effects(checker, entry.get("effects"), f"{ctx}.effects")
        if "hex_footprint" in entry:
            checker.require(
                is_number(entry["hex_footprint"]) and entry["hex_footprint"] > 0,
                f"{ctx}.hex_footprint: must be a positive number",
            )
        required_text(checker, entry, "blueprint_hint", ctx)
        check_tag_list(checker, entry, "animation_hooks", ctx)
        building_id = ident if is_text(ident) else "?"
        tones.update(validate_upgrades(checker, entry, building_id, ctx, global_ids))

    elif section == "units":
        checker.require(
            entry.get("role") in ALLOWED_ROLES,
            f"{ctx}: role '{entry.get('role')}' is not one of {sorted(ALLOWED_ROLES)}",
        )
        check_resource_dict(checker, entry.get("cost"), f"{ctx}.cost")
        stats = required_dict(checker, entry, "stats", ctx)
        if stats is not None:
            validate_stats(checker, stats, f"{ctx}.stats")
        ability = required_dict(checker, entry, "ability", ctx)
        if ability is not None:
            required_text(checker, ability, "name", f"{ctx}.ability")
            required_text(checker, ability, "description", f"{ctx}.ability")
        check_tag_list(checker, entry, "counters", ctx)
        check_tag_list(checker, entry, "countered_by", ctx)
        check_tag_list(checker, entry, "animation_hooks", ctx)

    elif section == "heroes":
        required_text(checker, entry, "title", ctx)
        required_text(checker, entry, "death_flavor", ctx)
        branches = required_list(checker, entry, "branches", ctx)
        if branches is not None:
            checker.require(
                len(branches) > 0, f"{ctx}.branches: must contain at least one branch"
            )
            for b_index, branch in enumerate(branches):
                b_ctx = f"{ctx}.branches[{b_index}]"
                if not checker.require(
                    isinstance(branch, dict),
                    f"{b_ctx}: expected an object, got {type(branch).__name__}",
                ):
                    continue
                required_text(checker, branch, "name", b_ctx)
                validate_named_description_pairs(checker, branch, "abilities", b_ctx)
        validate_named_description_pairs(checker, entry, "items", ctx)

    elif section == "agenda_cards":
        if is_number(entry.get("tier")):
            checker.require(entry["tier"] >= 1, f"{ctx}.tier: must be at least 1")
        else:
            checker.require(False, f"{ctx}.tier: must be a positive integer")
        if "shipment_delay_seconds" in entry:
            checker.require(
                is_number(entry["shipment_delay_seconds"])
                and entry["shipment_delay_seconds"] >= 0,
                f"{ctx}.shipment_delay_seconds: must be a non-negative number",
            )
        required_text(checker, entry, "effect", ctx)

    elif section == "events":
        required_text(checker, entry, "description", ctx)
        if "weight" in entry:
            checker.require(
                is_number(entry["weight"]) and entry["weight"] >= 0,
                f"{ctx}.weight: must be a non-negative number",
            )
        checker.require(
            entry.get("trigger") in ALLOWED_TRIGGERS,
            f"{ctx}: trigger '{entry.get('trigger')}' is not one of "
            f"{sorted(ALLOWED_TRIGGERS)}",
        )
        choices = required_list(checker, entry, "choices", ctx)
        if choices is not None:
            checker.require(
                len(choices) == 3,
                f"{ctx}.choices: expected exactly 3 choices, got {len(choices)} "
                f"for event '{ident}'",
            )
            for c_index, choice in enumerate(choices):
                c_ctx = f"{ctx}.choices[{c_index}]"
                if not checker.require(
                    isinstance(choice, dict),
                    f"{c_ctx}: expected an object, got {type(choice).__name__}",
                ):
                    continue
                required_text(checker, choice, "text", c_ctx)
                required_text(checker, choice, "outcome", c_ctx)
                check_resource_dict(checker, choice.get("effects"), f"{c_ctx}.effects")

    return tones


def validate_faction(data: Any, checker: Checker) -> None:
    if not checker.require(
        isinstance(data, dict),
        f"top-level JSON value must be an object, got {type(data).__name__}",
    ):
        return

    version = data.get("schema_version")
    checker.require(
        type(version) is int and version == SCHEMA_VERSION,
        f"schema_version must be the integer {SCHEMA_VERSION}, got {version!r}",
    )

    for key in FACTION_KEYS:
        required_key(checker, data, key, "faction")

    check_id(checker, data.get("id"), "faction.id")
    for key in ("name", "epithet", "motto", "capital", "signature_mechanic"):
        required_text(checker, data, key, "faction")

    sigils = required_list(checker, data, "sigils", "faction")
    if sigils is not None:
        checker.require(len(sigils) > 0, "faction.sigils: must contain at least one sigil")
        checker.require(
            all(is_text(sigil) for sigil in sigils),
            "faction.sigils: every sigil must be a non-empty string",
        )

    tone_tags = required_list(checker, data, "tone_tags", "faction")
    if tone_tags is not None:
        for tag in tone_tags:
            checker.require(
                tag in ALLOWED_TONES,
                f"faction.tone_tags: unknown tone '{tag}' "
                f"(allowed: {sorted(ALLOWED_TONES)})",
            )
        checker.require(
            len(set(tone_tags)) >= 2,
            "faction.tone_tags: must cover at least 2 of deadpan/slapstick/surreal",
        )

    lore = required_dict(checker, data, "lore", "faction")
    if lore is not None:
        validate_lore(checker, lore, "faction.lore")

    resources = required_dict(checker, data, "resources", "faction")
    if resources is not None:
        for key, description in resources.items():
            checker.require(
                key in ALLOWED_RESOURCES,
                f"faction.resources: unknown resource key '{key}' "
                f"(allowed: {', '.join(sorted(ALLOWED_RESOURCES))})",
            )
            checker.require(
                is_text(description),
                f"faction.resources.{key}: description must be a non-empty string",
            )

    # IDs must be unique within each section and across all sections.
    global_ids: dict[str, str] = {}
    faction_id = data.get("id")
    if is_text(faction_id):
        global_ids[faction_id] = "faction"

    all_tones: set[str] = set()
    counts: dict[str, int] = {}

    for section, (expected_count, required_keys) in SECTION_SPECS.items():
        entries = required_list(checker, data, section, "faction")
        if entries is None:
            counts[section] = 0
            continue
        counts[section] = len(entries)
        checker.require(
            len(entries) == expected_count,
            f"faction.{section}: expected exactly {expected_count} entries, "
            f"got {len(entries)}",
        )

        section_ids: set[str] = set()
        for index, entry in enumerate(entries):
            ctx = f"faction.{section}[{index}]"
            if not checker.require(
                isinstance(entry, dict),
                f"{ctx}: expected an object, got {type(entry).__name__}",
            ):
                continue

            for key in required_keys:
                required_key(checker, entry, key, ctx)

            ident = entry.get("id")
            check_id(checker, ident, ctx)
            if is_text(ident):
                if ident in section_ids:
                    checker.require(
                        False, f"{ctx}: duplicate id '{ident}' within section '{section}'"
                    )
                section_ids.add(ident)
                if ident in global_ids:
                    checker.require(
                        False,
                        f"{ctx}: duplicate id '{ident}' across sections "
                        f"(also in '{global_ids[ident]}')",
                    )
                else:
                    global_ids[ident] = section

            tones = validate_entry(checker, section, entry, ctx, global_ids)
            all_tones.update(tones)

    # Content contract: tone must be a mix across the faction, not one mode.
    checker.require(
        len(all_tones) >= 2,
        "faction: tone must be a mix across entries (found "
        f"{sorted(all_tones) if all_tones else 'no valid tones'}; "
        "expected at least 2 of deadpan/slapstick/surreal)",
    )

    checker.details = " ".join(
        f"{name}={counts.get(name, 0)}" for name in SECTION_SPECS
    )


# ---------------------------------------------------------------------------
# Reference file validation
# ---------------------------------------------------------------------------


def validate_reference(data: Any, checker: Checker, expected_count: int) -> None:
    if not checker.require(
        isinstance(data, dict),
        f"top-level JSON value must be an object, got {type(data).__name__}",
    ):
        return

    for key in REFERENCE_KEYS:
        required_key(checker, data, key, "reference")
    check_id(checker, data.get("id"), "reference.id")
    required_text(checker, data, "name", "reference")

    entries = required_list(checker, data, "entries", "reference")
    if entries is None:
        checker.details = "entries=0"
        return
    checker.require(
        len(entries) == expected_count,
        f"reference.entries: expected exactly {expected_count} entries, "
        f"got {len(entries)}",
    )
    checker.details = f"entries={len(entries)}"

    seen: dict[str, int] = {}
    for index, entry in enumerate(entries):
        ctx = f"reference.entries[{index}]"
        if not checker.require(
            isinstance(entry, dict),
            f"{ctx}: expected an object, got {type(entry).__name__}",
        ):
            continue
        ident = entry.get("id")
        check_id(checker, ident, ctx)
        required_text(checker, entry, "name", ctx)
        # Only checks lore when the key is present (required_text is a no-op
        # otherwise), so reference files that omit lore, such as global_events,
        # are unaffected. Every authored reference entry that has lore must be
        # a non-empty string.
        required_text(checker, entry, "lore", ctx)
        if is_text(ident):
            if ident in seen:
                checker.require(
                    False,
                    f"{ctx}: duplicate id '{ident}' "
                    f"(first seen at index {seen[ident]})",
                )
            else:
                seen[ident] = index
        if len(entry) < 3:
            checker.warn(
                f"{ctx} ('{ident}'): only {len(entry)} keys — reference entries "
                "should be rich objects with descriptive fields"
            )


# ---------------------------------------------------------------------------
# Discovery + reporting
# ---------------------------------------------------------------------------


def discover(directory: Path) -> list[Path]:
    if not directory.is_dir():
        return []
    return sorted(path for path in directory.glob("*.json") if path.is_file())


def relative(path: Path) -> str:
    try:
        return str(path.relative_to(ROOT))
    except ValueError:
        return str(path)


def load_json(path: Path, checker: Checker) -> Any | None:
    try:
        text = path.read_text(encoding="utf-8")
    except OSError as exc:
        checker.require(False, f"cannot read file: {exc}")
        return None
    try:
        return json.loads(text)
    except json.JSONDecodeError as exc:
        checker.require(
            False, f"invalid JSON at line {exc.lineno}, column {exc.colno}: {exc.msg}"
        )
        return None


def print_result(checker: Checker, path: Path | None, status: str) -> None:
    tag = "PASS" if status == "pass" else "FAIL" if status == "fail" else "MISS"
    name = relative(path) if path is not None else checker.label
    suffix = f"  [{checker.details}]" if checker.details else ""
    print(f"  [{tag}] {name}{suffix}")
    if checker.checks or checker.errors:
        print(f"         {checker.checks} checks, {len(checker.errors)} error(s)")
    for error in checker.errors:
        print(f"         ! {error}")
    for warning in checker.warnings:
        print(f"         ~ {warning}")


def main() -> int:
    print(LINE)
    print("Prince Parody — Content Validation (content contract v2)")
    print(LINE)
    print(f"Workspace root: {ROOT}")
    print(f"Schema: schema_version == {SCHEMA_VERSION}")
    print(f"Faction dir:    {relative(FACTION_DIR)}")
    print(f"Reference dir:  {relative(REFERENCE_DIR)}")
    print()

    faction_files = discover(FACTION_DIR)
    reference_files = discover(REFERENCE_DIR)
    expected_faction_paths = {
        FACTION_DIR / f"{name}.json": name for name in EXPECTED_FACTIONS
    }
    expected_reference_paths = {
        REFERENCE_DIR / f"{name}.json": count
        for name, count in EXPECTED_REFERENCES.items()
    }

    print("Discovery")
    if FACTION_DIR.is_dir():
        print(f"  Faction JSON files found:   {len(faction_files)}")
    else:
        print(f"  Faction directory missing:  {relative(FACTION_DIR)}")
    if REFERENCE_DIR.is_dir():
        print(f"  Reference JSON files found: {len(reference_files)}")
    else:
        print(f"  Reference directory missing: {relative(REFERENCE_DIR)}")
    if not faction_files and not reference_files:
        print()
        print("  NOTE: No content JSON found. Phase 1 faction/reference files are")
        print("  authored by other agents; this validator reports what is present.")
    print()

    print("Validation results")
    checked = 0
    passed = 0
    failed = 0
    missing = 0
    total_checks = 0
    total_errors = 0
    total_warnings = 0

    def record(checker: Checker, path: Path | None, status: str) -> None:
        nonlocal checked, passed, failed, missing, total_checks, total_errors
        nonlocal total_warnings
        total_checks += checker.checks
        total_errors += len(checker.errors)
        total_warnings += len(checker.warnings)
        if status == "miss":
            missing += 1
        else:
            checked += 1
            if status == "pass":
                passed += 1
            else:
                failed += 1
        print_result(checker, path, status)

    # Validate every discovered faction file.
    for path in faction_files:
        checker = Checker(relative(path))
        data = load_json(path, checker)
        if data is not None:
            validate_faction(data, checker)
        record(checker, path, "pass" if not checker.errors else "fail")

    # Validate every discovered reference file.
    for path in reference_files:
        checker = Checker(relative(path))
        data = load_json(path, checker)
        if data is not None:
            expected = expected_reference_paths.get(path)
            if expected is None:
                checker.warn(
                    "unexpected reference file — no expected entry count in the "
                    "contract; only structural checks applied"
                )
                validate_reference(data, checker, len(data.get("entries", [])) if isinstance(data, dict) else 0)
            else:
                validate_reference(data, checker, expected)
        record(checker, path, "pass" if not checker.errors else "fail")

    # Expected Phase 1 files that were not discovered.
    for path in faction_files + reference_files:
        expected_faction_paths.pop(path, None)
        expected_reference_paths.pop(path, None)
    for path in sorted(expected_faction_paths):
        checker = Checker(relative(path))
        checker.require(False, "expected Phase 1 faction file is missing")
        record(checker, None, "miss")
    for path in sorted(expected_reference_paths):
        checker = Checker(relative(path))
        checker.require(False, "expected Phase 1 reference file is missing")
        record(checker, None, "miss")

    print(DASH)
    print("Summary")
    print(
        f"  Faction files: {len(faction_files)} found / "
        f"{len(EXPECTED_FACTIONS)} expected"
    )
    print(
        f"  Reference files: {len(reference_files)} found / "
        f"{len(EXPECTED_REFERENCES)} expected"
    )
    print(
        f"  Files validated: {checked} "
        f"({passed} passed, {failed} failed, {missing} missing)"
    )
    print(f"  Checks executed: {total_checks}")
    print(f"  Errors: {total_errors}")
    print(f"  Warnings: {total_warnings}")

    ok = total_errors == 0
    print()
    if ok:
        print("RESULT: PASS — all content satisfies contract v2")
        return 0
    print(f"RESULT: FAIL — {total_errors} error(s) found")
    return 1


if __name__ == "__main__":
    sys.exit(main())
