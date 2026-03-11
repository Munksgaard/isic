# Isic

An Elixir library for working with industry classification codes — parse, look
up, and navigate the hierarchy of ISIC, NACE, and national variants like the
Danish DB standard.

## Background

Governments and statistical agencies around the world use standardised
classification systems to categorise economic activities. These systems form a
hierarchy:

### ISIC — International Standard Industrial Classification

Maintained by the [United Nations Statistics Division](https://unstats.un.org/unsd/classifications/Econ/isic),
**ISIC** is the global reference classification. The current version is
[ISIC Rev. 5](https://unstats.un.org/unsd/classifications/Econ/Download/In%20Text/ISIC5_Intro_11Mar2024.pdf)
(2024), with four hierarchical levels:

| Level    | Format   | Count | Example                                   |
|----------|----------|------:|-------------------------------------------|
| Section  | letter   |    22 | **A** — Agriculture, forestry and fishing  |
| Division | 2-digit  |    87 | **01** — Crop and animal production        |
| Group    | 3-digit  |   258 | **011** — Growing of non-perennial crops   |
| Class    | 4-digit  |   463 | **0111** — Growing of cereals              |

ISIC codes use plain digits with no separators: `0111`.

### NACE — Statistical Classification of Economic Activities in the European Community

Maintained by [Eurostat](https://ec.europa.eu/eurostat/web/nace), **NACE**
([Wikipedia](https://en.wikipedia.org/wiki/Statistical_Classification_of_Economic_Activities_in_the_European_Community))
is the EU's activity classification, derived from ISIC. It is identical at the
division level (2-digit); at group and class levels NACE may add finer detail.
The current version is
[NACE Rev. 2.1](https://showvoc.op.europa.eu/#/datasets/ESTAT_Statistical_Classification_of_Economic_Activities_in_the_European_Community_Rev._2.1_%28NACE_2.1%29/data)
(2025).

NACE Rev. 2.1 uses dot-separated notation: `01.11`.

### DB — Dansk Branchekode (Danish Industrial Classification)

Denmark's national adaptation of NACE, maintained by
[Danmarks Statistik](https://www.dst.dk/da/Statistik/dokumentation/nomenklaturer/db).
**DB25** extends NACE classes with a two-digit national subclass, giving five
hierarchical levels. For example, `01.11.00` is the DB25 subclass under NACE
class `01.11`.

```text
ISIC Rev. 5   (UN, global)       0111
 └─ NACE 2.1  (EU)              01.11
     └─ DB25   (Denmark)       01.11.00
```

## Usage

```elixir
alias Isic.Code

# Load the classifications you need (do this once and reuse them)
db = Isic.db25()
nace = Isic.nace21()
isic_rev5 = Isic.isic_rev5()

# Parse a Danish industry code
{:ok, c} = Isic.parse("01.11.00", :db)
# c == Isic.Code.subclass("A", 1, 1, 1, 0)

# Look it up — get the Danish title
{:ok, dk} = Isic.lookup(db, c)
dk.title
# "Dyrkning af korn (undtagen ris), bælgfrugter og olieholdige frø"

# Navigate the hierarchy
{:ok, parent} = Isic.parent(c)
# parent == Code.class("A", 1, 1, 1)

kids = Isic.children(db, parent)
# [Code.subclass("A", 1, 1, 1, 0)]

# Sections and divisions are shared across systems, so you can look
# up the same code in different classifications:
div = Code.division("A", 1)
{:ok, dk_div} = Isic.lookup(db, div)
dk_div.title   # "Plante- og husdyravl, jagt og serviceydelser i forbindelse hermed"

{:ok, en_div} = Isic.lookup(nace, div)
en_div.title   # "Crop and animal production, hunting and related service activities"

# Format back to strings
Isic.to_isic_string(Code.class("A", 1, 1, 1))   # "0111"
Isic.to_nace_string(Code.class("A", 1, 1, 1))    # "01.11"
Isic.to_db_string(c)                               # "01.11.00"
```

### Constructing codes

Codes are structs created via constructor functions:

```elixir
Code.section("A")               # section A
Code.division("A", 1)           # division 01 in section A
Code.group("A", 1, 1)           # group 01.1
Code.class("A", 1, 1, 1)        # class 01.11
Code.subclass("A", 1, 1, 1, 0)  # subclass 01.11.00
```

Or parsed from strings:

```elixir
Isic.parse("0111", :isic)       # {:ok, Code.class("A", 1, 1, 1)}
Isic.parse("01.11", :nace)      # {:ok, Code.class("A", 1, 1, 1)}
Isic.parse("01.11.00", :db)     # {:ok, Code.subclass("A", 1, 1, 1, 0)}
```

The system parameter enforces format strictness — `:nace` rejects subclass
codes and `:isic` only accepts plain digits.

### Explanatory notes

ISIC and NACE entries include the official explanatory notes (what is
included, what is excluded, boundary cases). Access them via the
`description` field:

```elixir
isic_rev5 = Isic.isic_rev5()
{:ok, entry} = Isic.lookup(isic_rev5, Code.class("A", 1, 1, 1))
entry.description
# "This class includes all forms of growing of cereals, leguminous
#  crops and oil seeds in open fields...
#  This class excludes:
#  - growing of rice, see 0112
#  - growing of sweet corn, see 0113
#  ..."
```

For DB25 entries, where no official notes are available in the source data,
`description` is the same as `title`.

### Cross-system mapping

ISIC, NACE, and DB share the same section and division codes, but **diverge at
group and class levels**. This library does not provide automatic cross-system
conversion (e.g. NACE → ISIC) because a correct mapping requires official
correspondence tables from the UN/Eurostat. Use `Isic.Code.to_division/1` or
`Isic.Code.to_section/1` to navigate to the shared levels.

## API overview

| Function | Description |
|---|---|
| `Isic.isic_rev5()` | Build the ISIC Rev. 5 classification |
| `Isic.nace21()` | Build the NACE Rev. 2.1 classification |
| `Isic.db25()` | Build the DB25 classification |
| `Isic.parse(string, system)` | Parse a code string (`:isic`, `:nace`, `:db`) |
| `Isic.parse!(string, system)` | Like `parse/2`, but raises on error |
| `Isic.lookup(classification, code)` | Look up title and description |
| `Isic.parent(code)` | Get the parent code |
| `Isic.ancestors(code)` | List all ancestors to the root |
| `Isic.children(classification, code)` | Direct children in a classification |
| `Isic.descendants(classification, code)` | All descendants |
| `Isic.level(code)` | Get the hierarchical level |
| `Isic.to_section(code)` | Convert to section level |
| `Isic.to_division(code)` | Convert to division level |
| `Isic.to_group(code)` | Convert to group level |
| `Isic.to_class(code)` | Convert to class level |
| `Isic.to_isic_string(code)` | Format as `"0111"` (raises on subclass) |
| `Isic.to_nace_string(code)` | Format as `"01.11"` (raises on subclass) |
| `Isic.to_db_string(code)` | Format as `"01.11.00"` (all levels) |
| `Isic.entries(classification)` | All entries in a classification |
| `Isic.name(classification)` | Display name of a classification |

See also `Isic.Code` for constructor functions (`section/1`, `division/2`,
`group/3`, `class/4`, `subclass/5`) and field accessors (`get_section/1`,
`get_division/1`, `get_group/1`, `get_class/1`, `get_subclass/1`).

## Data sources

The classification data is compiled into the library at build time from
official sources:

| System | Source | Entries |
|---|---|---:|
| ISIC Rev. 5 | [UNSD](https://unstats.un.org/unsd/classifications/Econ/isic) CSV + explanatory notes Excel | 830 |
| NACE 2.1 | [EU Vocabularies](https://publications.europa.eu/webapi/rdf/sparql) SPARQL endpoint | 1 047 |
| DB25 | Danmarks Statistik `DB25.xlsx` | 1 785 |

To regenerate the data modules after updating source files:

```sh
just generate-data
```

This requires Python 3 with `openpyxl` (provided by the Nix flake).

## Development

Prerequisites: [Nix](https://nixos.org/) with flakes enabled.

```sh
# Enter the dev shell
nix develop

# Run tests (also regenerates data)
just test

# Build
just build

# Generate HTML docs
just docs
```

## Installation

Add `isic` to your list of dependencies in `mix.exs`:

```elixir
def deps do
  [
    {:isic, "~> 0.1.0"}
  ]
end
```
