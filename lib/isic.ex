defmodule Isic do
  @moduledoc """
  Parse, look up, and navigate ISIC, NACE, and DB industry classification codes.

  This is the main public API. See the [README](readme.html) for background on
  the classification systems and a full usage guide.

  ## Quick start

      # Load the classifications you need (once, then reuse)
      db = Isic.db25()
      nace = Isic.nace21()
      isic_rev5 = Isic.isic_rev5()

      # Parse a Danish industry code
      {:ok, c} = Isic.parse("62.01.00", :db)

      # Look it up in each system
      {:ok, dk} = Isic.lookup(db, c)
      dk.title   # "Computerprogrammering"

      # Navigate the hierarchy
      {:ok, parent} = Isic.parent(c)
      kids = Isic.children(db, parent)

      # Format back to strings
      Isic.to_db_string(c)   # "62.01.00"

  ## Modules

  - `Isic` — public API (this module): parsing, lookup, hierarchy, formatting
  - `Isic.Code` — code struct and utilities (constructors, accessors, level extraction)
  - `Isic.Classification` — loaded classification with prebuilt indexes
  - `Isic.Classification.Entry` — an entry with `:code`, `:title`, and `:description`

  ## Cross-system mapping

  ISIC, NACE, and DB share the same section and division codes, but diverge
  at group and class levels. This library does **not** provide cross-system
  conversion functions (e.g. NACE → ISIC) because a correct mapping requires
  official correspondence tables from the UN/Eurostat. You can safely use
  `Isic.Code.to_division/1` or `Isic.Code.to_section/1` to navigate to the
  shared levels.
  """

  alias Isic.Classification
  alias Isic.Classification.Entry
  alias Isic.Code

  # ── Classification builders ───────────────────────────────────────────

  @doc """
  Build the ISIC Rev. 5 classification.

  This is a moderately expensive operation (it builds lookup maps and
  parent→children indexes). Call it once at application start and
  reuse the result.
  """
  @spec isic_rev5() :: Classification.t()
  def isic_rev5, do: build_classification(Isic.Data.IsicRev5)

  @doc """
  Build the NACE Rev. 2.1 classification.

  This is a moderately expensive operation (it builds lookup maps and
  parent→children indexes). Call it once at application start and
  reuse the result.
  """
  @spec nace21() :: Classification.t()
  def nace21, do: build_classification(Isic.Data.Nace21)

  @doc """
  Build the DB25 classification.

  This is a moderately expensive operation (it builds lookup maps and
  parent→children indexes). Call it once at application start and
  reuse the result.
  """
  @spec db25() :: Classification.t()
  def db25, do: build_classification(Isic.Data.DB25)

  defp build_classification(data_module) do
    data_module.entries()
    |> Enum.map(fn {code, title, desc} -> %Entry{code: code, title: title, description: desc} end)
    |> Classification.new(data_module.name())
  end

  # ── Parsing ───────────────────────────────────────────────────────────

  @doc """
  Parse a code string into a code struct.

  The `system` argument determines the expected format:

  | System  | Section | Division | Group   | Class    | Subclass     |
  |---------|---------|----------|---------|----------|--------------|
  | `:isic` | `"A"`   | `"01"`   | `"011"` | `"0111"` | —            |
  | `:nace` | `"A"`   | `"01"`   | `"01.1"`| `"01.11"`| —            |
  | `:db`   | `"A"`   | `"01"`   | `"01.1"`| `"01.11"`| `"01.11.00"` |

  Note that the system enforces format strictness: parsing a subclass code
  like `"01.11.00"` with `:nace` will return an error, since NACE has no
  subclass level. Use `:db` for codes with subclasses.

  ## Examples

      iex> Isic.parse("0111", :isic)
      {:ok, %Isic.Code{section: "A", parts: [1, 1, 1]}}

      iex> Isic.parse("01.11", :nace)
      {:ok, %Isic.Code{section: "A", parts: [1, 1, 1]}}

      iex> Isic.parse("01.11.00", :db)
      {:ok, %Isic.Code{section: "A", parts: [1, 1, 1, 0]}}

      iex> Isic.parse("A", :isic)
      {:ok, %Isic.Code{section: "A", parts: []}}

      iex> Isic.parse("01.11.00", :nace)
      {:error, {:invalid_format, "01.11.00"}}
  """
  @spec parse(String.t(), Code.system()) :: {:ok, Code.t()} | {:error, Code.parse_error()}
  def parse(input, system) do
    section_fn =
      case system do
        :isic -> &Isic.Data.IsicRev5.section_for_division/1
        :nace -> &Isic.Data.Nace21.section_for_division/1
        :db -> &Isic.Data.DB25.section_for_division/1
      end

    Code.parse(input, system, section_fn)
  end

  @doc """
  Like `parse/2`, but raises on error.

  ## Examples

      iex> Isic.parse!("01.11", :nace)
      %Isic.Code{section: "A", parts: [1, 1, 1]}
  """
  @spec parse!(String.t(), Code.system()) :: Code.t()
  def parse!(input, system) do
    case parse(input, system) do
      {:ok, code} ->
        code

      {:error, {:invalid_format, s}} ->
        raise ArgumentError, "invalid #{system} code format: #{inspect(s)}"

      {:error, {:unknown_division, d}} ->
        raise ArgumentError, "unknown division #{d} in #{system}"
    end
  end

  # ── Lookup ────────────────────────────────────────────────────────────

  @doc """
  Look up an entry by code in the given classification.

  Returns `{:ok, entry}` with the `Isic.Classification.Entry` (title and
  description/explanatory notes), or `:error` if the code doesn't exist
  in that classification.

  ## Examples

      iex> isic = Isic.isic_rev5()
      iex> {:ok, entry} = Isic.lookup(isic, Isic.Code.class("A", 1, 1, 1))
      iex> entry.title
      "Growing of cereals (except rice), leguminous crops and oil seeds"
  """
  @spec lookup(Classification.t(), Code.t()) :: {:ok, Entry.t()} | :error
  def lookup(classification, code) do
    Classification.lookup(classification, code)
  end

  # ── Hierarchy navigation ──────────────────────────────────────────────

  @doc """
  Get the direct children of a code in the given classification.

  Different classifications may have different children for the same code.

  ## Examples

      iex> isic = Isic.isic_rev5()
      iex> kids = Isic.children(isic, Isic.Code.section("A"))
      iex> Isic.Code.division("A", 1) in kids
      true
  """
  @spec children(Classification.t(), Code.t()) :: [Code.t()]
  def children(classification, code) do
    Classification.children(classification, code)
  end

  @doc """
  Get all descendant codes (children, grandchildren, etc.) in the given
  classification.
  """
  @spec descendants(Classification.t(), Code.t()) :: [Code.t()]
  def descendants(classification, code) do
    Classification.descendants(classification, code)
  end

  @doc """
  Get the parent code. Returns `:error` for section-level codes
  (which have no parent).

  This is a pure structural operation — the parent of a code is always
  just "drop the most specific component" — so it doesn't need the
  classification.

  ## Examples

      iex> Isic.parent(Isic.Code.class("A", 1, 1, 1))
      {:ok, %Isic.Code{section: "A", parts: [1, 1]}}

      iex> Isic.parent(Isic.Code.section("A"))
      :error
  """
  @spec parent(Code.t()) :: {:ok, Code.t()} | :error
  defdelegate parent(code), to: Code

  @doc """
  Get all ancestors from the immediate parent up to (and including) the
  section. The list is ordered from nearest to root.

  ## Examples

      iex> Isic.ancestors(Isic.Code.class("A", 1, 1, 1))
      [
        %Isic.Code{section: "A", parts: [1, 1]},
        %Isic.Code{section: "A", parts: [1]},
        %Isic.Code{section: "A", parts: []}
      ]
  """
  @spec ancestors(Code.t()) :: [Code.t()]
  defdelegate ancestors(code), to: Code

  @doc """
  Get the hierarchical level of a code.
  """
  @spec level(Code.t()) :: Code.level()
  defdelegate level(code), to: Code

  # ── Formatting ────────────────────────────────────────────────────────

  @doc """
  Format a code as an ISIC string (plain digits).

  | Level    | Example    |
  |----------|------------|
  | Section  | `"A"`      |
  | Division | `"01"`     |
  | Group    | `"011"`    |
  | Class    | `"0111"`   |

  Raises `ArgumentError` for subclass codes (ISIC has no subclass level).
  """
  @spec to_isic_string(Code.t()) :: String.t()
  defdelegate to_isic_string(code), to: Code

  @doc """
  Format a code as a NACE string (dotted notation).

  | Level    | Example      |
  |----------|--------------|
  | Section  | `"A"`        |
  | Division | `"01"`       |
  | Group    | `"01.1"`     |
  | Class    | `"01.11"`    |

  Raises `ArgumentError` for subclass codes (NACE has no subclass level).
  """
  @spec to_nace_string(Code.t()) :: String.t()
  defdelegate to_nace_string(code), to: Code

  @doc """
  Format a code as a DB string (dotted notation, with subclass support).

  Uses the same dot-separated format as NACE for section through class levels.
  Unlike `to_nace_string/1`, this function also handles subclass codes.
  """
  @spec to_db_string(Code.t()) :: String.t()
  defdelegate to_db_string(code), to: Code

  # ── Level extraction (delegated from Isic.Code) ──────────────────────

  @doc """
  Convert a code to its section-level equivalent.

  ## Examples

      iex> Isic.to_section(Isic.Code.class("A", 1, 2, 3))
      %Isic.Code{section: "A", parts: []}
  """
  @spec to_section(Code.t()) :: Code.t()
  defdelegate to_section(code), to: Code

  @doc """
  Convert a code to its division-level equivalent.
  Returns `:error` if the code is at section level.

  ## Examples

      iex> Isic.to_division(Isic.Code.class("A", 1, 2, 3))
      {:ok, %Isic.Code{section: "A", parts: [1]}}
  """
  @spec to_division(Code.t()) :: {:ok, Code.t()} | :error
  defdelegate to_division(code), to: Code

  @doc """
  Convert a code to its group-level equivalent.
  Returns `:error` if the code is at section or division level.

  ## Examples

      iex> Isic.to_group(Isic.Code.class("A", 1, 2, 3))
      {:ok, %Isic.Code{section: "A", parts: [1, 2]}}
  """
  @spec to_group(Code.t()) :: {:ok, Code.t()} | :error
  defdelegate to_group(code), to: Code

  @doc """
  Convert a code to its class-level equivalent.
  Returns `:error` if the code is at section, division, or group level.

  ## Examples

      iex> Isic.to_class(Isic.Code.subclass("A", 1, 1, 1, 0))
      {:ok, %Isic.Code{section: "A", parts: [1, 1, 1]}}
  """
  @spec to_class(Code.t()) :: {:ok, Code.t()} | :error
  defdelegate to_class(code), to: Code

  # ── Classification accessors ──────────────────────────────────────────

  @doc """
  Get all entries in the classification as an unordered list.
  """
  @spec entries(Classification.t()) :: [Entry.t()]
  defdelegate entries(classification), to: Classification

  @doc """
  Get the display name of the classification (e.g. "ISIC Rev. 5").
  """
  @spec name(Classification.t()) :: String.t()
  defdelegate name(classification), to: Classification
end
