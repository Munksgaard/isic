defmodule Isic.Classification do
  @moduledoc """
  A loaded classification system with prebuilt indexes.

  You normally don't need to use this module directly — the functions in the
  main `Isic` module delegate here. This module is useful if you want to
  work with a single classification in isolation.
  """

  alias Isic.Code

  defmodule Entry do
    @moduledoc """
    An entry in a classification: a code together with its title and a longer
    description (explanatory notes).

    For ISIC Rev. 5 and NACE 2.1 the `description` field contains the official
    explanatory notes (inclusions, exclusions, boundary notes). For DB25, where
    no such notes are available in the source data, `description` is the same
    as `title`.
    """
    @enforce_keys [:code, :title, :description]
    defstruct [:code, :title, :description]

    @type t :: %__MODULE__{
            code: Code.t(),
            title: String.t(),
            description: String.t()
          }
  end

  @enforce_keys [:name, :entries, :children]
  defstruct [:name, :entries, :children]

  @type t :: %__MODULE__{
          name: String.t(),
          entries: %{Code.t() => Entry.t()},
          children: %{Code.t() => [Code.t()]}
        }

  @doc """
  Build a `Classification` from a list of entries.

  This constructs:
  - a lookup map from code → entry
  - a children index from parent code → list of direct child codes
  """
  @spec new([Entry.t()], String.t()) :: t()
  def new(entries, name) do
    entry_map =
      entries
      |> Enum.map(fn %Entry{code: code} = e -> {code, e} end)
      |> Map.new()

    children_map = build_children_index(entries)

    %__MODULE__{name: name, entries: entry_map, children: children_map}
  end

  @doc """
  Look up an entry by its code.

  Returns `{:ok, entry}` or `:error` if the code doesn't exist in this
  classification.
  """
  @spec lookup(t(), Code.t()) :: {:ok, Entry.t()} | :error
  def lookup(%__MODULE__{entries: entries}, code) do
    Map.fetch(entries, code)
  end

  @doc """
  Get the direct children of a code in this classification.

  Returns an empty list if the code has no children (e.g. a class code in
  ISIC, which has no subclass level).
  """
  @spec children(t(), Code.t()) :: [Code.t()]
  def children(%__MODULE__{children: children}, code) do
    Map.get(children, code, [])
  end

  @doc """
  Get all descendant codes (children, grandchildren, etc.) in a
  depth-first order.
  """
  @spec descendants(t(), Code.t()) :: [Code.t()]
  def descendants(%__MODULE__{} = classification, code) do
    kids = children(classification, code)
    Enum.flat_map(kids, fn kid -> [kid | descendants(classification, kid)] end)
  end

  @doc """
  Get all entries in the classification as an unordered list.
  """
  @spec entries(t()) :: [Entry.t()]
  def entries(%__MODULE__{entries: entries}) do
    Map.values(entries)
  end

  @doc """
  Get the display name of the classification (e.g. "ISIC Rev. 5").
  """
  @spec name(t()) :: String.t()
  def name(%__MODULE__{name: name}), do: name

  # Build a children index: for each code, the list of direct child codes.
  defp build_children_index(entries) do
    entries
    |> Enum.flat_map(fn %Entry{code: code} ->
      case Code.parent(code) do
        {:ok, p} -> [{p, code}]
        :error -> []
      end
    end)
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
  end
end
