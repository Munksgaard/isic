#!/usr/bin/env python3
"""
Generate Elixir data modules from ISIC Rev.5, NACE 2.1, and DB25 source data.

Usage:
    python3 scripts/generate_data.py
"""

import csv
import os
import openpyxl

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_DIR = os.path.dirname(SCRIPT_DIR)
DATA_DIR = os.path.join(PROJECT_DIR, "lib", "isic", "data")


def escape_elixir_string(s: str) -> str:
    """Escape a string for use in an Elixir string literal."""
    if s is None:
        return ""
    return (s.replace("\\", "\\\\").replace('"', '\\"')
             .replace("_x000D_", "")
             .replace("\r\n", "\n").replace("\r", "\n").replace("\x0d", "\n")
             .strip())


def code_level(code_str: str) -> str:
    """Determine the level of an ISIC-style code."""
    if len(code_str) == 1 and code_str.isalpha():
        return "section"
    elif len(code_str) <= 2 and code_str.isdigit():
        return "division"
    elif len(code_str) == 3 and code_str.isdigit():
        return "group"
    elif len(code_str) == 4 and code_str.isdigit():
        return "class"
    else:
        return "unknown"


def nace_code_level(code_str: str) -> str:
    """Determine the level of a NACE-style code."""
    if len(code_str) == 1 and code_str.isalpha():
        return "section"
    parts = code_str.split(".")
    if len(parts) == 1 and parts[0].isdigit():
        return "division"
    elif len(parts) == 2 and len(parts[1]) == 1:
        return "group"
    elif len(parts) == 2 and len(parts[1]) == 2:
        return "class"
    return "unknown"


def db_code_level(code_str: str) -> str:
    """Determine the level of a DB-style code."""
    if len(code_str) == 1 and code_str.isalpha():
        return "section"
    parts = code_str.split(".")
    if len(parts) == 1 and parts[0].isdigit():
        return "division"
    elif len(parts) == 2 and len(parts[1]) == 1:
        return "group"
    elif len(parts) == 2 and len(parts[1]) == 2:
        return "class"
    elif len(parts) == 3:
        return "subclass"
    return "unknown"


def isic_to_elixir_code(code_str: str, section_map: dict) -> str | None:
    """Convert an ISIC code string to an Elixir %Isic.Code{} struct."""
    lvl = code_level(code_str)
    if lvl == "section":
        return f'%Isic.Code{{section: "{code_str}", parts: []}}'
    elif lvl == "division":
        d = int(code_str)
        s = section_map.get(d)
        if s is None:
            return None
        return f'%Isic.Code{{section: "{s}", parts: [{d}]}}'
    elif lvl == "group":
        d = int(code_str[:2])
        g = int(code_str[2])
        s = section_map.get(d)
        if s is None:
            return None
        return f'%Isic.Code{{section: "{s}", parts: [{d}, {g}]}}'
    elif lvl == "class":
        d = int(code_str[:2])
        g = int(code_str[2])
        c = int(code_str[3])
        s = section_map.get(d)
        if s is None:
            return None
        return f'%Isic.Code{{section: "{s}", parts: [{d}, {g}, {c}]}}'
    return None


def nace_to_elixir_code(code_str: str, section_map: dict) -> str | None:
    """Convert a NACE code string to an Elixir %Isic.Code{} struct."""
    lvl = nace_code_level(code_str)
    if lvl == "section":
        return f'%Isic.Code{{section: "{code_str}", parts: []}}'
    parts = code_str.split(".")
    if lvl == "division":
        d = int(parts[0])
        s = section_map.get(d)
        if s is None:
            return None
        return f'%Isic.Code{{section: "{s}", parts: [{d}]}}'
    elif lvl == "group":
        d = int(parts[0])
        g = int(parts[1])
        s = section_map.get(d)
        if s is None:
            return None
        return f'%Isic.Code{{section: "{s}", parts: [{d}, {g}]}}'
    elif lvl == "class":
        d = int(parts[0])
        g = int(parts[1][0])
        c = int(parts[1][1])
        s = section_map.get(d)
        if s is None:
            return None
        return f'%Isic.Code{{section: "{s}", parts: [{d}, {g}, {c}]}}'
    return None


def db_to_elixir_code(code_str: str, section_letter: str, section_map: dict) -> str | None:
    """Convert a DB code string to an Elixir %Isic.Code{} struct."""
    lvl = db_code_level(code_str)
    if lvl == "section":
        return f'%Isic.Code{{section: "{code_str}", parts: []}}'
    parts = code_str.split(".")
    if lvl == "division":
        d = int(parts[0])
        s = section_map.get(d, section_letter)
        return f'%Isic.Code{{section: "{s}", parts: [{d}]}}'
    elif lvl == "group":
        d = int(parts[0])
        g = int(parts[1])
        s = section_map.get(d, section_letter)
        return f'%Isic.Code{{section: "{s}", parts: [{d}, {g}]}}'
    elif lvl == "class":
        d = int(parts[0])
        g = int(parts[1][0])
        c = int(parts[1][1])
        s = section_map.get(d, section_letter)
        return f'%Isic.Code{{section: "{s}", parts: [{d}, {g}, {c}]}}'
    elif lvl == "subclass":
        d = int(parts[0])
        g = int(parts[1][0])
        c = int(parts[1][1])
        sub = int(parts[2])
        s = section_map.get(d, section_letter)
        return f'%Isic.Code{{section: "{s}", parts: [{d}, {g}, {c}, {sub}]}}'
    return None


def build_isic_section_map():
    """Build division->section mapping from ISIC Rev.5 CSV (sections appear before their divisions)."""
    csv_path = os.path.join(PROJECT_DIR, "ISIC_Rev5_structure.csv")
    section_map = {}
    current_section = None
    with open(csv_path, encoding="latin-1") as f:
        reader = csv.DictReader(f)
        for row in reader:
            c = row["ISIC Rev 5 Code"]
            if len(c) == 1 and c.isalpha():
                current_section = c
            elif len(c) == 2 and c.isdigit():
                section_map[int(c)] = current_section
    return section_map


def generate_isic_rev5(section_map):
    """Generate lib/isic/data/isic_rev5.ex from CSV + Excel."""
    print("Generating ISIC Rev.5 data...")

    # Read structure from CSV
    csv_path = os.path.join(PROJECT_DIR, "ISIC_Rev5_structure.csv")
    with open(csv_path, encoding="latin-1") as f:
        reader = csv.DictReader(f)
        structure = list(reader)

    # Read explanatory notes from Excel
    xlsx_path = os.path.join(PROJECT_DIR, "ISIC5_Explanatory_Notes.xlsx")
    wb = openpyxl.load_workbook(xlsx_path)
    ws = wb["ISIC5"]

    notes_map = {}
    for row in ws.iter_rows(min_row=2, values_only=True):
        code_with_section, code_num, title, intro, includes, includes_also, excludes = row
        if not code_with_section:
            continue

        parts = []
        if intro:
            parts.append(escape_elixir_string(str(intro)))
        if includes:
            parts.append(escape_elixir_string(str(includes)))
        if includes_also:
            parts.append(escape_elixir_string(str(includes_also)))
        if excludes:
            parts.append(escape_elixir_string(str(excludes)))
        description = "\n\n".join(parts) if parts else ""

        if len(code_with_section) == 1:
            key = code_with_section
        else:
            key = code_with_section[1:]
            if len(key) == 1:
                key = "0" + key

        notes_map[key] = description

    entries = []
    for row in structure:
        code_str = row["ISIC Rev 5 Code"]
        title = row["ISIC Rev 5 Title"]
        elixir_code = isic_to_elixir_code(code_str, section_map)
        if elixir_code is None:
            print(f"  Warning: skipping unknown code format: {code_str}")
            continue

        description = notes_map.get(code_str, "")
        escaped_title = escape_elixir_string(title)
        escaped_desc = escape_elixir_string(description) if description else escaped_title

        entries.append(
            f'      {{{elixir_code}, "{escaped_title}", "{escaped_desc}"}}'
        )

    section_lines = []
    for div, sec in sorted(section_map.items()):
        section_lines.append(f'      {div} -> {{:ok, "{sec}"}}')

    write_elixir_data_file(
        "isic_rev5",
        "Isic.Data.IsicRev5",
        "ISIC Rev. 5",
        entries,
        section_lines,
    )

    print(f"  Generated {len(entries)} entries, {len(section_map)} divisions")


def generate_nace21(section_map):
    """Generate lib/isic/data/nace21.ex from SPARQL CSV data."""
    print("Generating NACE 2.1 data...")

    csv_path = os.path.join(PROJECT_DIR, "nace21_full.csv")
    seen = {}
    with open(csv_path, encoding="utf-8") as f:
        reader = csv.DictReader(f)
        for row in reader:
            code_str = row["code"]
            if code_str not in seen:
                seen[code_str] = row

    entries = []
    for code_str in sorted(seen.keys(), key=lambda x: (0 if x[0].isalpha() else 1, x)):
        row = seen[code_str]
        label = row["label"]
        if " " in label:
            prefix, rest = label.split(" ", 1)
            if prefix == code_str:
                label = rest

        elixir_code = nace_to_elixir_code(code_str, section_map)
        if elixir_code is None:
            print(f"  Warning: skipping unknown code format: {code_str}")
            continue

        escaped_title = escape_elixir_string(label)

        parts = []
        if row.get("contentNote"):
            parts.append(escape_elixir_string(row["contentNote"]))
        if row.get("exclusionNote"):
            parts.append(escape_elixir_string(row["exclusionNote"]))
        description = "\n\n".join(parts) if parts else escaped_title

        entries.append(
            f'      {{{elixir_code}, "{escaped_title}", "{description}"}}'
        )

    section_lines = []
    for div, sec in sorted(section_map.items()):
        section_lines.append(f'      {div} -> {{:ok, "{sec}"}}')

    write_elixir_data_file(
        "nace21",
        "Isic.Data.Nace21",
        "NACE Rev. 2.1",
        entries,
        section_lines,
    )

    print(f"  Generated {len(entries)} entries, {len(section_map)} divisions")


def generate_db25():
    """Generate lib/isic/data/db25.ex from DB25 Excel."""
    print("Generating DB25 data...")

    xlsx_path = os.path.join(PROJECT_DIR, "DB25.xlsx")
    wb = openpyxl.load_workbook(xlsx_path)
    ws = wb["3. DB25 Alle koder"]

    section_map = {}
    raw_entries = []
    for row in ws.iter_rows(min_row=2, values_only=True):
        section_letter, code_str, title = row[0], row[1], row[2]
        if code_str is None or title is None:
            continue
        code_str = str(code_str).strip()
        title = str(title).strip()
        section_letter = str(section_letter).strip() if section_letter else None

        if not section_letter:
            continue

        raw_entries.append((section_letter, code_str, title))

        lvl = db_code_level(code_str)
        if lvl == "division":
            section_map[int(code_str)] = section_letter

    entries = []
    for section_letter, code_str, title in raw_entries:
        elixir_code = db_to_elixir_code(code_str, section_letter, section_map)
        if elixir_code is None:
            print(f"  Warning: skipping unknown code format: {code_str}")
            continue

        escaped_title = escape_elixir_string(title)
        entries.append(
            f'      {{{elixir_code}, "{escaped_title}", "{escaped_title}"}}'
        )

    section_lines = []
    for div, sec in sorted(section_map.items()):
        section_lines.append(f'      {div} -> {{:ok, "{sec}"}}')

    write_elixir_data_file(
        "db25",
        "Isic.Data.DB25",
        "DB25 (Danish Industrial Classification 2025)",
        entries,
        section_lines,
    )

    print(f"  Generated {len(entries)} entries, {len(section_map)} divisions")


def write_elixir_data_file(file_name, module_name, display_name, entries, section_lines):
    """Write an Elixir data module."""
    os.makedirs(DATA_DIR, exist_ok=True)
    path = os.path.join(DATA_DIR, f"{file_name}.ex")

    entries_str = ",\n".join(entries)
    sections_str = "\n".join(section_lines)

    content = f'''# THIS FILE IS GENERATED — do not edit by hand.
# Regenerate with: python3 scripts/generate_data.py

defmodule {module_name} do
  @moduledoc false

  @doc "The display name of this classification."
  def name, do: "{display_name}"

  @doc "Returns all entries as a list of {{code, title, description}} tuples."
  def entries do
    [
{entries_str}
    ]
  end

  @doc "Map a division number to its section letter."
  def section_for_division(division) do
    case division do
{sections_str}
      _ -> :error
    end
  end
end
'''

    with open(path, "w", encoding="utf-8") as f:
        f.write(content)

    print(f"  Wrote {path}")


if __name__ == "__main__":
    section_map = build_isic_section_map()
    print(f"Built section map: {len(section_map)} divisions")
    generate_isic_rev5(section_map)
    generate_nace21(section_map)
    generate_db25()
    print("Done!")
