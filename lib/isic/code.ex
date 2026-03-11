defmodule Isic.Code do
  @moduledoc """
  Types and functions for working with individual classification codes.

  A code represents a position in the ISIC/NACE/DB classification
  hierarchy. Use the constructor functions (`section/1`, `division/2`,
  `group/3`, `class/4`, `subclass/5`) or `Isic.parse/2` to create codes,
  and the accessor/conversion functions to work with them.

  ## The hierarchy

  All three supported classification systems share the same top four
  levels. National variants like DB25 add a fifth:

      Level      ISIC example   NACE example   DB example
      ─────────  ────────────   ────────────   ──────────
      Section    A              A              A
      Division   01             01             01
      Group      011            01.1           01.1
      Class      0111           01.11          01.11
      Subclass   —              —              01.11.00

  ## Code structure

  Each code carries its section letter and a list of numeric components
  whose length determines the level:

      Isic.Code.section("A")              # section A
      Isic.Code.division("A", 1)          # division 01 in section A
      Isic.Code.group("A", 1, 1)          # group 01.1
      Isic.Code.class("A", 1, 1, 1)       # class 01.11
      Isic.Code.subclass("A", 1, 1, 1, 0) # subclass 01.11.00

  The section letter is always included so that a code is self-contained
  — you can derive the full path to the root without any external lookup.

  > #### Constructor validation {: .info}
  > The constructors validate types (binary section, non-negative integer parts)
  > but not value ranges. Valid ISIC/NACE/DB codes use single digits (0–9) for
  > group and class components. Use `Isic.parse/2` when working with untrusted input.
  """

  @enforce_keys [:section, :parts]
  defstruct [:section, :parts]

  # Custom Inspect to avoid charlist display of parts (e.g. [99] rendering
  # as ~c"c") and to show the code in a compact, readable format.
  defimpl Inspect do
    import Inspect.Algebra

    def inspect(%Isic.Code{section: s, parts: p}, opts) do
      parts_doc =
        container_doc("[", p, "]", opts, &Inspect.inspect/2, separator: ",", break: :flex)

      concat([
        "%Isic.Code{section: ",
        Inspect.inspect(s, opts),
        ", parts: ",
        parts_doc,
        "}"
      ])
    end
  end

  @type t :: %__MODULE__{section: String.t(), parts: [non_neg_integer()]}

  @type level :: :section | :division | :group | :class | :subclass

  @type system :: :isic | :nace | :db

  @type parse_error :: {:invalid_format, String.t()} | {:unknown_division, non_neg_integer()}

  # ── Constructors ──────────────────────────────────────────────────────

  @doc """
  Create a section-level code.

  ## Examples

      iex> Isic.Code.section("A")
      %Isic.Code{section: "A", parts: []}
  """
  @spec section(String.t()) :: t()
  def section(letter) when is_binary(letter), do: %__MODULE__{section: letter, parts: []}

  @doc """
  Create a division-level code.

  ## Examples

      iex> Isic.Code.division("A", 1)
      %Isic.Code{section: "A", parts: [1]}
  """
  @spec division(String.t(), non_neg_integer()) :: t()
  def division(section, div) when is_binary(section) and is_integer(div) and div >= 0,
    do: %__MODULE__{section: section, parts: [div]}

  @doc """
  Create a group-level code.

  ## Examples

      iex> Isic.Code.group("A", 1, 1)
      %Isic.Code{section: "A", parts: [1, 1]}
  """
  @spec group(String.t(), non_neg_integer(), non_neg_integer()) :: t()
  def group(section, div, grp)
      when is_binary(section) and is_integer(div) and div >= 0 and is_integer(grp) and grp >= 0,
      do: %__MODULE__{section: section, parts: [div, grp]}

  @doc """
  Create a class-level code.

  ## Examples

      iex> Isic.Code.class("A", 1, 1, 1)
      %Isic.Code{section: "A", parts: [1, 1, 1]}
  """
  @spec class(String.t(), non_neg_integer(), non_neg_integer(), non_neg_integer()) :: t()
  def class(section, div, grp, cls)
      when is_binary(section) and is_integer(div) and div >= 0 and is_integer(grp) and grp >= 0 and
             is_integer(cls) and cls >= 0,
      do: %__MODULE__{section: section, parts: [div, grp, cls]}

  @doc """
  Create a subclass-level code.

  ## Examples

      iex> Isic.Code.subclass("A", 1, 1, 1, 0)
      %Isic.Code{section: "A", parts: [1, 1, 1, 0]}
  """
  @spec subclass(
          String.t(),
          non_neg_integer(),
          non_neg_integer(),
          non_neg_integer(),
          non_neg_integer()
        ) :: t()
  def subclass(section, div, grp, cls, sub)
      when is_binary(section) and is_integer(div) and div >= 0 and is_integer(grp) and grp >= 0 and
             is_integer(cls) and cls >= 0 and is_integer(sub) and sub >= 0,
      do: %__MODULE__{section: section, parts: [div, grp, cls, sub]}

  # ── Level detection ───────────────────────────────────────────────────

  @doc """
  Returns the hierarchical level of a code.

  ## Examples

      iex> Isic.Code.level(Isic.Code.section("A"))
      :section

      iex> Isic.Code.level(Isic.Code.class("A", 1, 1, 1))
      :class
  """
  @spec level(t()) :: level()
  def level(%__MODULE__{parts: []}), do: :section
  def level(%__MODULE__{parts: [_]}), do: :division
  def level(%__MODULE__{parts: [_, _]}), do: :group
  def level(%__MODULE__{parts: [_, _, _]}), do: :class
  def level(%__MODULE__{parts: [_, _, _, _]}), do: :subclass

  # ── Hierarchy ─────────────────────────────────────────────────────────

  @doc """
  Returns the parent code, or `:error` if already at the section level.

  ## Examples

      iex> Isic.Code.parent(Isic.Code.class("A", 1, 1, 1))
      {:ok, %Isic.Code{section: "A", parts: [1, 1]}}

      iex> Isic.Code.parent(Isic.Code.section("A"))
      :error
  """
  @spec parent(t()) :: {:ok, t()} | :error
  def parent(%__MODULE__{parts: []}), do: :error

  def parent(%__MODULE__{} = code),
    do: {:ok, %{code | parts: Enum.drop(code.parts, -1)}}

  @doc """
  Returns all ancestors from the immediate parent up to (and including)
  the section. The list is ordered from nearest parent to root.

  ## Examples

      iex> Isic.Code.ancestors(Isic.Code.class("A", 1, 1, 1))
      [
        %Isic.Code{section: "A", parts: [1, 1]},
        %Isic.Code{section: "A", parts: [1]},
        %Isic.Code{section: "A", parts: []}
      ]

      iex> Isic.Code.ancestors(Isic.Code.section("A"))
      []
  """
  @spec ancestors(t()) :: [t()]
  def ancestors(%__MODULE__{parts: []}), do: []

  def ancestors(%__MODULE__{} = code) do
    {:ok, p} = parent(code)
    [p | ancestors(p)]
  end

  @doc """
  Returns the section letter for any code, regardless of level.

  ## Examples

      iex> Isic.Code.get_section(Isic.Code.class("A", 1, 1, 1))
      "A"
  """
  @spec get_section(t()) :: String.t()
  def get_section(%__MODULE__{section: s}), do: s

  # ── Level extraction ──────────────────────────────────────────────────

  @doc """
  Converts any code to its group-level equivalent.
  Returns `:error` if the code is at section or division level
  (above group in the hierarchy).

  ## Examples

      iex> Isic.Code.to_group(Isic.Code.class("A", 1, 2, 3))
      {:ok, %Isic.Code{section: "A", parts: [1, 2]}}

      iex> Isic.Code.to_group(Isic.Code.division("A", 1))
      :error
  """
  @spec to_group(t()) :: {:ok, t()} | :error
  def to_group(%__MODULE__{parts: parts}) when length(parts) < 2, do: :error
  def to_group(%__MODULE__{} = code), do: {:ok, %{code | parts: Enum.take(code.parts, 2)}}

  @doc """
  Converts any code to its division-level equivalent.
  Returns `:error` if the code is at section level.

  ## Examples

      iex> Isic.Code.to_division(Isic.Code.class("A", 1, 2, 3))
      {:ok, %Isic.Code{section: "A", parts: [1]}}

      iex> Isic.Code.to_division(Isic.Code.section("A"))
      :error
  """
  @spec to_division(t()) :: {:ok, t()} | :error
  def to_division(%__MODULE__{parts: []}), do: :error
  def to_division(%__MODULE__{} = code), do: {:ok, %{code | parts: Enum.take(code.parts, 1)}}

  @doc """
  Converts any code to its class-level equivalent.
  Returns `:error` if the code is at section, division, or group level
  (above class in the hierarchy).

  ## Examples

      iex> Isic.Code.to_class(Isic.Code.subclass("A", 1, 1, 1, 0))
      {:ok, %Isic.Code{section: "A", parts: [1, 1, 1]}}

      iex> Isic.Code.to_class(Isic.Code.group("A", 1, 1))
      :error
  """
  @spec to_class(t()) :: {:ok, t()} | :error
  def to_class(%__MODULE__{parts: parts}) when length(parts) < 3, do: :error
  def to_class(%__MODULE__{} = code), do: {:ok, %{code | parts: Enum.take(code.parts, 3)}}

  @doc """
  Converts any code to its section-level equivalent.

  ## Examples

      iex> Isic.Code.to_section(Isic.Code.class("A", 1, 2, 3))
      %Isic.Code{section: "A", parts: []}
  """
  @spec to_section(t()) :: t()
  def to_section(%__MODULE__{} = code), do: %{code | parts: []}

  @doc """
  Extracts the division number from a code.
  Returns `:error` if the code is at section level.

  ## Examples

      iex> Isic.Code.get_division(Isic.Code.class("K", 61, 2, 3))
      {:ok, 61}

      iex> Isic.Code.get_division(Isic.Code.section("A"))
      :error
  """
  @spec get_division(t()) :: {:ok, non_neg_integer()} | :error
  def get_division(%__MODULE__{parts: []}), do: :error
  def get_division(%__MODULE__{parts: [d | _]}), do: {:ok, d}

  @doc """
  Extracts the group number from a code.
  Returns `:error` if the code doesn't have a group level.

  ## Examples

      iex> Isic.Code.get_group(Isic.Code.class("A", 1, 2, 3))
      {:ok, 2}

      iex> Isic.Code.get_group(Isic.Code.division("A", 1))
      :error
  """
  @spec get_group(t()) :: {:ok, non_neg_integer()} | :error
  def get_group(%__MODULE__{parts: parts}) when length(parts) < 2, do: :error
  def get_group(%__MODULE__{parts: [_, g | _]}), do: {:ok, g}

  @doc """
  Extracts the class number from a code.
  Returns `:error` if the code doesn't have a class level.

  ## Examples

      iex> Isic.Code.get_class(Isic.Code.class("A", 1, 2, 9))
      {:ok, 9}

      iex> Isic.Code.get_class(Isic.Code.group("A", 1, 2))
      :error
  """
  @spec get_class(t()) :: {:ok, non_neg_integer()} | :error
  def get_class(%__MODULE__{parts: parts}) when length(parts) < 3, do: :error
  def get_class(%__MODULE__{parts: [_, _, c | _]}), do: {:ok, c}

  @doc """
  Extracts the subclass number from a code.
  Returns `:error` if the code doesn't have a subclass level.

  ## Examples

      iex> Isic.Code.get_subclass(Isic.Code.subclass("A", 1, 2, 3, 42))
      {:ok, 42}

      iex> Isic.Code.get_subclass(Isic.Code.class("A", 1, 2, 3))
      :error
  """
  @spec get_subclass(t()) :: {:ok, non_neg_integer()} | :error
  def get_subclass(%__MODULE__{parts: [_, _, _, s]}), do: {:ok, s}
  def get_subclass(%__MODULE__{}), do: :error

  # ── Parsing ───────────────────────────────────────────────────────────

  @doc """
  Parse a code string into a code struct.

  The `system` parameter determines the expected string format (`:isic`,
  `:nace`, or `:db`). The `section_for_division` callback resolves a
  division number to its section letter — this is needed because the section
  letter is not encoded in the numeric part of the code.

  Note that the system parameter enforces format strictness: parsing a
  subclass code like `"01.11.00"` with `:nace` will return an error, since
  NACE has no subclass level. Use `:db` for codes with subclasses.

  In practice you won't call this directly; use `Isic.parse/2` instead,
  which supplies the right callback automatically.
  """
  @spec parse(String.t(), system(), (non_neg_integer() -> {:ok, String.t()} | :error)) ::
          {:ok, t()} | {:error, parse_error()}
  def parse(input, system, section_for_division) do
    trimmed = String.trim(input)

    if String.length(trimmed) == 1 do
      if section_letter?(trimmed) do
        {:ok, section(String.upcase(trimmed))}
      else
        {:error, {:invalid_format, input}}
      end
    else
      case system do
        :isic -> parse_isic(trimmed, section_for_division)
        :nace -> parse_dotted(trimmed, section_for_division, _allow_subclass = false)
        :db -> parse_dotted(trimmed, section_for_division, _allow_subclass = true)
      end
    end
  end

  defp section_letter?(s) do
    String.upcase(s) in ~w(A B C D E F G H I J K L M N O P Q R S T U V)
  end

  # Parse ISIC format: plain digits "01", "011", "0111"
  defp parse_isic(input, section_for_division) do
    case String.length(input) do
      2 ->
        with {div, ""} <- Integer.parse(input) do
          resolve_division(div, section_for_division)
        else
          _ -> {:error, {:invalid_format, input}}
        end

      3 ->
        with {div, ""} <- Integer.parse(String.slice(input, 0, 2)),
             {grp, ""} <- Integer.parse(String.slice(input, 2, 1)) do
          case section_for_division.(div) do
            {:ok, s} -> {:ok, group(s, div, grp)}
            :error -> {:error, {:unknown_division, div}}
          end
        else
          _ -> {:error, {:invalid_format, input}}
        end

      4 ->
        with {div, ""} <- Integer.parse(String.slice(input, 0, 2)),
             {grp, ""} <- Integer.parse(String.slice(input, 2, 1)),
             {cls, ""} <- Integer.parse(String.slice(input, 3, 1)) do
          case section_for_division.(div) do
            {:ok, s} -> {:ok, class(s, div, grp, cls)}
            :error -> {:error, {:unknown_division, div}}
          end
        else
          _ -> {:error, {:invalid_format, input}}
        end

      _ ->
        {:error, {:invalid_format, input}}
    end
  end

  # Parse NACE/DB dotted format: "01", "01.1", "01.11", "01.11.00"
  # Disambiguates group vs. class by string length of the segment after the dot:
  # 1 char → group (e.g. "01.1"), 2 chars → class (e.g. "01.11" or "11.01").
  defp parse_dotted(input, section_for_division, allow_subclass) do
    case String.split(input, ".") do
      [div_str] ->
        with {div, ""} <- Integer.parse(div_str) do
          resolve_division(div, section_for_division)
        else
          _ -> {:error, {:invalid_format, input}}
        end

      [div_str, after_dot] ->
        parse_dotted_two_parts(input, div_str, after_dot, section_for_division)

      [div_str, cls_str, sub_str] ->
        parse_dotted_three_parts(input, div_str, cls_str, sub_str, section_for_division,
          allow_subclass
        )

      _ ->
        {:error, {:invalid_format, input}}
    end
  end

  # "01.1" → group, "01.11" or "11.01" → class
  defp parse_dotted_two_parts(input, div_str, after_dot, section_for_division) do
    with {div, ""} <- Integer.parse(div_str),
         {num, ""} <- Integer.parse(after_dot) do
      case String.length(after_dot) do
        1 ->
          case section_for_division.(div) do
            {:ok, s} -> {:ok, group(s, div, num)}
            :error -> {:error, {:unknown_division, div}}
          end

        2 ->
          case section_for_division.(div) do
            {:ok, s} -> {:ok, class(s, div, div(num, 10), rem(num, 10))}
            :error -> {:error, {:unknown_division, div}}
          end

        _ ->
          {:error, {:invalid_format, input}}
      end
    else
      _ -> {:error, {:invalid_format, input}}
    end
  end

  # "01.11.00" → subclass (only when allow_subclass is true)
  defp parse_dotted_three_parts(input, div_str, cls_str, sub_str, section_for_division, allow_subclass) do
    if allow_subclass do
      with {div, ""} <- Integer.parse(div_str),
           {cls, ""} <- Integer.parse(cls_str),
           {sub, ""} <- Integer.parse(sub_str),
           true <- String.length(cls_str) == 2 and String.length(sub_str) == 2 do
        case section_for_division.(div) do
          {:ok, s} -> {:ok, subclass(s, div, div(cls, 10), rem(cls, 10), sub)}
          :error -> {:error, {:unknown_division, div}}
        end
      else
        _ -> {:error, {:invalid_format, input}}
      end
    else
      {:error, {:invalid_format, input}}
    end
  end

  defp resolve_division(div, section_for_division) do
    case section_for_division.(div) do
      {:ok, s} -> {:ok, division(s, div)}
      :error -> {:error, {:unknown_division, div}}
    end
  end

  # ── Formatting ────────────────────────────────────────────────────────

  @doc """
  Format a code as an ISIC string (plain digits, no dots).

  ## Examples

      iex> Isic.Code.to_isic_string(Isic.Code.section("A"))
      "A"

      iex> Isic.Code.to_isic_string(Isic.Code.division("A", 1))
      "01"

      iex> Isic.Code.to_isic_string(Isic.Code.group("A", 1, 1))
      "011"

      iex> Isic.Code.to_isic_string(Isic.Code.class("A", 1, 1, 1))
      "0111"
  """
  @spec to_isic_string(t()) :: String.t()
  def to_isic_string(%__MODULE__{section: s, parts: []}), do: s
  def to_isic_string(%__MODULE__{parts: [d]}), do: pad2(d)
  def to_isic_string(%__MODULE__{parts: [d, g]}), do: "#{pad2(d)}#{g}"
  def to_isic_string(%__MODULE__{parts: [d, g, c]}), do: "#{pad2(d)}#{g}#{c}"

  def to_isic_string(%__MODULE__{parts: [_, _, _, _]}),
    do: raise(ArgumentError, "ISIC has no subclass level; use to_nace_string/1 or to_db_string/1")

  @doc """
  Format a code as a NACE string (dotted notation).

  ## Examples

      iex> Isic.Code.to_nace_string(Isic.Code.section("A"))
      "A"

      iex> Isic.Code.to_nace_string(Isic.Code.division("A", 1))
      "01"

      iex> Isic.Code.to_nace_string(Isic.Code.group("A", 1, 1))
      "01.1"

      iex> Isic.Code.to_nace_string(Isic.Code.class("A", 1, 1, 1))
      "01.11"

  Raises `ArgumentError` for subclass codes (NACE has no subclass level).
  """
  @spec to_nace_string(t()) :: String.t()
  def to_nace_string(%__MODULE__{section: s, parts: []}), do: s
  def to_nace_string(%__MODULE__{parts: [d]}), do: pad2(d)
  def to_nace_string(%__MODULE__{parts: [d, g]}), do: "#{pad2(d)}.#{g}"
  def to_nace_string(%__MODULE__{parts: [d, g, c]}), do: "#{pad2(d)}.#{g}#{c}"

  def to_nace_string(%__MODULE__{parts: [_, _, _, _]}),
    do: raise(ArgumentError, "NACE has no subclass level; use to_db_string/1")

  @doc """
  Format a code as a DB string (dotted notation, with subclass support).

  Uses the same dot-separated format as NACE for section through class levels.
  Unlike `to_nace_string/1`, this function also handles subclass codes.

  ## Examples

      iex> Isic.Code.to_db_string(Isic.Code.class("A", 1, 1, 1))
      "01.11"

      iex> Isic.Code.to_db_string(Isic.Code.subclass("A", 1, 1, 1, 0))
      "01.11.00"
  """
  @spec to_db_string(t()) :: String.t()
  def to_db_string(%__MODULE__{section: s, parts: []}), do: s
  def to_db_string(%__MODULE__{parts: [d]}), do: pad2(d)
  def to_db_string(%__MODULE__{parts: [d, g]}), do: "#{pad2(d)}.#{g}"
  def to_db_string(%__MODULE__{parts: [d, g, c]}), do: "#{pad2(d)}.#{g}#{c}"
  def to_db_string(%__MODULE__{parts: [d, g, c, s]}), do: "#{pad2(d)}.#{g}#{c}.#{pad2(s)}"

  defp pad2(n) when n < 10, do: "0" <> Integer.to_string(n)
  defp pad2(n), do: Integer.to_string(n)
end
