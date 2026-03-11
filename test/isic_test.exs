defmodule IsicTest do
  use ExUnit.Case, async: true
  doctest Isic
  doctest Isic.Code

  alias Isic.Code

  # -- Parsing tests --

  test "parse ISIC section" do
    assert Isic.parse("A", :isic) == {:ok, Code.section("A")}
  end

  test "parse ISIC division" do
    assert Isic.parse("01", :isic) == {:ok, Code.division("A", 1)}
  end

  test "parse ISIC group" do
    assert Isic.parse("011", :isic) == {:ok, Code.group("A", 1, 1)}
  end

  test "parse ISIC class" do
    assert Isic.parse("0111", :isic) == {:ok, Code.class("A", 1, 1, 1)}
  end

  test "parse NACE division" do
    assert Isic.parse("01", :nace) == {:ok, Code.division("A", 1)}
  end

  test "parse NACE group" do
    assert Isic.parse("01.1", :nace) == {:ok, Code.group("A", 1, 1)}
  end

  test "parse NACE class" do
    assert Isic.parse("01.11", :nace) == {:ok, Code.class("A", 1, 1, 1)}
  end

  test "parse NACE rejects subclass" do
    assert {:error, {:invalid_format, "01.11.00"}} = Isic.parse("01.11.00", :nace)
  end

  test "parse DB subclass" do
    assert Isic.parse("01.11.00", :db) == {:ok, Code.subclass("A", 1, 1, 1, 0)}
  end

  test "parse DB subclass nonzero" do
    assert Isic.parse("10.71.10", :db) == {:ok, Code.subclass("C", 10, 7, 1, 10)}
  end

  test "parse section K" do
    assert Isic.parse("K", :isic) == {:ok, Code.section("K")}
  end

  test "parse division 61" do
    assert Isic.parse("61", :isic) == {:ok, Code.division("K", 61)}
  end

  test "parse invalid format" do
    assert {:error, _} = Isic.parse("not-a-code", :isic)
  end

  test "parse lowercase section" do
    assert Isic.parse("a", :isic) == {:ok, Code.section("A")}
    assert Isic.parse("k", :nace) == {:ok, Code.section("K")}
  end

  test "parse with whitespace" do
    assert Isic.parse(" 01 ", :isic) == {:ok, Code.division("A", 1)}
    assert Isic.parse("  A  ", :isic) == {:ok, Code.section("A")}
  end

  # Codes with group digit 0 — critical edge case for dotted parser
  test "parse NACE class with zero group digit" do
    assert Isic.parse("11.01", :nace) == {:ok, Code.class("C", 11, 0, 1)}
    assert Isic.parse("11.07", :nace) == {:ok, Code.class("C", 11, 0, 7)}
    assert Isic.parse("12.00", :nace) == {:ok, Code.class("C", 12, 0, 0)}
    assert Isic.parse("31.00", :nace) == {:ok, Code.class("C", 31, 0, 0)}
    assert Isic.parse("36.00", :nace) == {:ok, Code.class("E", 36, 0, 0)}
  end

  test "parse DB subclass with zero group digit" do
    assert Isic.parse("12.00.00", :db) == {:ok, Code.subclass("C", 12, 0, 0, 0)}
  end

  # -- parse! tests --

  test "parse! returns code on success" do
    assert Isic.parse!("01.11", :nace) == Code.class("A", 1, 1, 1)
  end

  test "parse! raises on invalid format" do
    assert_raise ArgumentError, ~r/invalid/, fn ->
      Isic.parse!("not-a-code", :isic)
    end
  end

  test "parse! raises on unknown division" do
    assert_raise ArgumentError, ~r/unknown division/, fn ->
      Isic.parse!("44", :isic)
    end
  end

  test "parse! raises for NACE subclass" do
    assert_raise ArgumentError, ~r/invalid/, fn ->
      Isic.parse!("01.11.00", :nace)
    end
  end

  # -- Lookup tests --

  test "lookup ISIC section" do
    isic_rev5 = Isic.isic_rev5()
    assert {:ok, entry} = Isic.lookup(isic_rev5, Code.section("A"))
    assert entry.title == "Agriculture, forestry and fishing"
  end

  test "lookup ISIC class" do
    isic_rev5 = Isic.isic_rev5()
    assert {:ok, entry} = Isic.lookup(isic_rev5, Code.class("A", 1, 1, 1))

    assert entry.title ==
             "Growing of cereals (except rice), leguminous crops and oil seeds"
  end

  test "lookup NACE class" do
    nace = Isic.nace21()
    assert {:ok, entry} = Isic.lookup(nace, Code.class("A", 1, 1, 1))

    assert entry.title ==
             "Growing of cereals, other than rice, leguminous crops and oil seeds"
  end

  test "lookup DB25 subclass" do
    db = Isic.db25()
    assert {:ok, entry} = Isic.lookup(db, Code.subclass("A", 1, 1, 1, 0))

    assert entry.title ==
             "Dyrkning af korn (undtagen ris), bælgfrugter og olieholdige frø"
  end

  test "lookup not found" do
    isic_rev5 = Isic.isic_rev5()
    assert :error = Isic.lookup(isic_rev5, Code.subclass("A", 1, 1, 1, 0))
  end

  # -- Hierarchy tests --

  test "parent of subclass" do
    assert Isic.parent(Code.subclass("A", 1, 1, 1, 0)) ==
             {:ok, Code.class("A", 1, 1, 1)}
  end

  test "parent of class" do
    assert Isic.parent(Code.class("A", 1, 1, 1)) ==
             {:ok, Code.group("A", 1, 1)}
  end

  test "parent of group" do
    assert Isic.parent(Code.group("A", 1, 1)) ==
             {:ok, Code.division("A", 1)}
  end

  test "parent of division" do
    assert Isic.parent(Code.division("A", 1)) ==
             {:ok, Code.section("A")}
  end

  test "parent of section" do
    assert Isic.parent(Code.section("A")) == :error
  end

  test "ancestors" do
    assert Isic.ancestors(Code.class("A", 1, 1, 1)) == [
             Code.group("A", 1, 1),
             Code.division("A", 1),
             Code.section("A")
           ]
  end

  test "ancestors of section is empty" do
    assert Isic.ancestors(Code.section("A")) == []
  end

  test "children of section" do
    isic_rev5 = Isic.isic_rev5()
    kids = Isic.children(isic_rev5, Code.section("A"))
    assert length(kids) == 3
    assert Code.division("A", 1) in kids
    assert Code.division("A", 2) in kids
    assert Code.division("A", 3) in kids
  end

  test "children of division" do
    isic_rev5 = Isic.isic_rev5()
    kids = Isic.children(isic_rev5, Code.division("A", 1))
    assert length(kids) == 7
    assert Code.group("A", 1, 1) in kids
  end

  test "descendants of section" do
    isic_rev5 = Isic.isic_rev5()
    descs = Isic.descendants(isic_rev5, Code.section("A"))
    # Should include divisions, groups, and classes under section A
    assert length(descs) > 3
    assert Code.division("A", 1) in descs
    assert Code.group("A", 1, 1) in descs
    assert Code.class("A", 1, 1, 1) in descs
  end

  test "descendants returns depth-first order" do
    isic_rev5 = Isic.isic_rev5()
    # Division 99 has one group (99.0), one class (99.00)
    descs = Isic.descendants(isic_rev5, Code.division("V", 99))
    assert descs == [Code.group("V", 99, 0), Code.class("V", 99, 0, 0)]
  end

  # -- Classification accessors --

  test "entries returns all entries" do
    isic_rev5 = Isic.isic_rev5()
    entries = Isic.entries(isic_rev5)
    assert length(entries) == 830
  end

  test "name returns classification name" do
    assert Isic.name(Isic.isic_rev5()) == "ISIC Rev. 5"
    assert Isic.name(Isic.nace21()) == "NACE Rev. 2.1"
    assert Isic.name(Isic.db25()) == "DB25 (Danish Industrial Classification 2025)"
  end

  # -- Formatting tests --

  test "to_isic_string section" do
    assert Isic.to_isic_string(Code.section("A")) == "A"
  end

  test "to_isic_string division" do
    assert Isic.to_isic_string(Code.division("A", 1)) == "01"
  end

  test "to_isic_string group" do
    assert Isic.to_isic_string(Code.group("A", 1, 1)) == "011"
  end

  test "to_isic_string class" do
    assert Isic.to_isic_string(Code.class("A", 1, 1, 1)) == "0111"
  end

  test "to_isic_string raises on subclass" do
    assert_raise ArgumentError, ~r/ISIC has no subclass/, fn ->
      Isic.to_isic_string(Code.subclass("A", 1, 1, 1, 0))
    end
  end

  test "to_isic_string high division" do
    assert Isic.to_isic_string(Code.division("V", 99)) == "99"
  end

  test "to_nace_string group" do
    assert Isic.to_nace_string(Code.group("A", 1, 1)) == "01.1"
  end

  test "to_nace_string class" do
    assert Isic.to_nace_string(Code.class("A", 1, 1, 1)) == "01.11"
  end

  test "to_nace_string raises on subclass" do
    assert_raise ArgumentError, ~r/NACE has no subclass/, fn ->
      Isic.to_nace_string(Code.subclass("A", 1, 1, 1, 0))
    end
  end

  test "to_db_string subclass" do
    assert Isic.to_db_string(Code.subclass("A", 1, 1, 1, 0)) == "01.11.00"
  end

  test "to_db_string subclass nonzero" do
    assert Isic.to_db_string(Code.subclass("C", 10, 7, 1, 10)) == "10.71.10"
  end

  # -- Level tests --

  test "level section" do
    assert Isic.level(Code.section("A")) == :section
  end

  test "level subclass" do
    assert Isic.level(Code.subclass("A", 1, 1, 1, 0)) == :subclass
  end

  # -- Level extraction tests --

  test "to_group from class" do
    assert Code.to_group(Code.class("A", 1, 2, 3)) ==
             {:ok, Code.group("A", 1, 2)}
  end

  test "to_group from subclass" do
    assert Code.to_group(Code.subclass("A", 1, 2, 3, 4)) ==
             {:ok, Code.group("A", 1, 2)}
  end

  test "to_group from group" do
    group = Code.group("A", 1, 2)
    assert Code.to_group(group) == {:ok, group}
  end

  test "to_group from division error" do
    assert Code.to_group(Code.division("A", 1)) == :error
  end

  test "to_group from section error" do
    assert Code.to_group(Code.section("A")) == :error
  end

  test "to_division from class" do
    assert Code.to_division(Code.class("A", 1, 2, 3)) ==
             {:ok, Code.division("A", 1)}
  end

  test "to_division from group" do
    assert Code.to_division(Code.group("A", 1, 2)) ==
             {:ok, Code.division("A", 1)}
  end

  test "to_division from subclass" do
    assert Code.to_division(Code.subclass("A", 1, 2, 3, 4)) ==
             {:ok, Code.division("A", 1)}
  end

  test "to_division from division" do
    division = Code.division("A", 1)
    assert Code.to_division(division) == {:ok, division}
  end

  test "to_division from section error" do
    assert Code.to_division(Code.section("A")) == :error
  end

  test "to_division via facade" do
    assert Isic.to_division(Code.class("A", 1, 2, 3)) ==
             {:ok, Code.division("A", 1)}
  end

  test "to_class from subclass" do
    assert Code.to_class(Code.subclass("A", 1, 2, 3, 4)) ==
             {:ok, Code.class("A", 1, 2, 3)}
  end

  test "to_class from class" do
    class = Code.class("A", 1, 2, 3)
    assert Code.to_class(class) == {:ok, class}
  end

  test "to_class from group error" do
    assert Code.to_class(Code.group("A", 1, 2)) == :error
  end

  test "to_class from division error" do
    assert Code.to_class(Code.division("A", 1)) == :error
  end

  test "to_class from section error" do
    assert Code.to_class(Code.section("A")) == :error
  end

  test "to_section from class" do
    assert Code.to_section(Code.class("A", 1, 2, 3)) == Code.section("A")
  end

  test "to_section from subclass" do
    assert Code.to_section(Code.subclass("K", 61, 1, 0, 5)) == Code.section("K")
  end

  test "to_section from section" do
    assert Code.to_section(Code.section("C")) == Code.section("C")
  end

  test "to_section via facade" do
    assert Isic.to_section(Code.class("A", 1, 2, 3)) == Code.section("A")
  end

  test "get_section" do
    assert Code.get_section(Code.class("K", 61, 2, 3)) == "K"
    assert Code.get_section(Code.section("A")) == "A"
    assert Code.get_section(Code.subclass("C", 10, 7, 1, 10)) == "C"
    assert Code.get_section(Code.division("V", 99)) == "V"
  end

  test "get_group from class" do
    assert Code.get_group(Code.class("A", 1, 2, 3)) == {:ok, 2}
  end

  test "get_group from group" do
    assert Code.get_group(Code.group("A", 1, 7)) == {:ok, 7}
  end

  test "get_group from subclass" do
    assert Code.get_group(Code.subclass("A", 1, 5, 3, 4)) == {:ok, 5}
  end

  test "get_group from division error" do
    assert Code.get_group(Code.division("A", 1)) == :error
  end

  test "get_group from section error" do
    assert Code.get_group(Code.section("A")) == :error
  end

  test "get_division from class" do
    assert Code.get_division(Code.class("K", 61, 2, 3)) == {:ok, 61}
  end

  test "get_division from division" do
    assert Code.get_division(Code.division("C", 10)) == {:ok, 10}
  end

  test "get_division from group" do
    assert Code.get_division(Code.group("A", 3, 1)) == {:ok, 3}
  end

  test "get_division from subclass" do
    assert Code.get_division(Code.subclass("A", 2, 5, 3, 4)) == {:ok, 2}
  end

  test "get_division from section error" do
    assert Code.get_division(Code.section("A")) == :error
  end

  test "get_class from class" do
    assert Code.get_class(Code.class("A", 1, 2, 9)) == {:ok, 9}
  end

  test "get_class from subclass" do
    assert Code.get_class(Code.subclass("A", 1, 2, 7, 4)) == {:ok, 7}
  end

  test "get_class from group error" do
    assert Code.get_class(Code.group("A", 1, 2)) == :error
  end

  test "get_class from division error" do
    assert Code.get_class(Code.division("A", 1)) == :error
  end

  test "get_class from section error" do
    assert Code.get_class(Code.section("A")) == :error
  end

  test "get_subclass from subclass" do
    assert Code.get_subclass(Code.subclass("A", 1, 2, 3, 42)) == {:ok, 42}
  end

  test "get_subclass from class error" do
    assert Code.get_subclass(Code.class("A", 1, 2, 3)) == :error
  end

  test "get_subclass from group error" do
    assert Code.get_subclass(Code.group("A", 1, 2)) == :error
  end

  test "get_subclass from division error" do
    assert Code.get_subclass(Code.division("A", 1)) == :error
  end

  test "get_subclass from section error" do
    assert Code.get_subclass(Code.section("A")) == :error
  end

  test "extraction chain" do
    subclass = Code.subclass("C", 10, 7, 1, 10)

    assert Code.get_division(subclass) == {:ok, 10}
    assert Code.get_group(subclass) == {:ok, 7}
    assert Code.get_class(subclass) == {:ok, 1}
    assert Code.get_subclass(subclass) == {:ok, 10}

    assert Code.to_class(subclass) == {:ok, Code.class("C", 10, 7, 1)}
    assert Code.to_group(subclass) == {:ok, Code.group("C", 10, 7)}
    assert Code.to_division(subclass) == {:ok, Code.division("C", 10)}
    assert Code.to_section(subclass) == Code.section("C")
  end

  # -- Description / explanatory notes tests --

  test "ISIC description has notes" do
    isic_rev5 = Isic.isic_rev5()
    {:ok, entry} = Isic.lookup(isic_rev5, Code.class("A", 1, 1, 1))
    assert entry.description =~ "growing of cereals"
  end

  test "NACE description has notes" do
    nace = Isic.nace21()
    {:ok, entry} = Isic.lookup(nace, Code.class("A", 1, 1, 1))
    assert entry.description =~ "growing of cereals"
  end

  # -- Round-trip tests --

  test "roundtrip ISIC" do
    {:ok, c} = Isic.parse("0111", :isic)
    assert Isic.to_isic_string(c) == "0111"
  end

  test "roundtrip NACE" do
    {:ok, c} = Isic.parse("01.11", :nace)
    assert Isic.to_nace_string(c) == "01.11"
  end

  test "roundtrip DB" do
    {:ok, c} = Isic.parse("01.11.00", :db)
    assert Isic.to_db_string(c) == "01.11.00"
  end

  # Roundtrip tests for zero-group codes (the critical parsing bug case)
  test "roundtrip NACE with zero group digit" do
    for code_str <- ["11.01", "11.07", "12.00", "31.00", "36.00", "80.01", "92.00"] do
      {:ok, c} = Isic.parse(code_str, :nace)
      assert Isic.to_nace_string(c) == code_str, "failed roundtrip for #{code_str}"
    end
  end

  test "roundtrip DB with zero group digit" do
    for code_str <- ["12.00.00", "31.00.10", "36.00.00"] do
      {:ok, c} = Isic.parse(code_str, :db)
      assert Isic.to_db_string(c) == code_str, "failed roundtrip for #{code_str}"
    end
  end

  # Exhaustive roundtrip: every entry in every classification should survive format→parse→format
  test "exhaustive NACE roundtrip" do
    nace = Isic.nace21()

    for entry <- Isic.entries(nace) do
      code_str = Isic.to_nace_string(entry.code)
      {:ok, parsed} = Isic.parse(code_str, :nace)
      assert parsed == entry.code, "NACE roundtrip failed for #{code_str}"
    end
  end

  test "exhaustive ISIC roundtrip" do
    isic_rev5 = Isic.isic_rev5()

    for entry <- Isic.entries(isic_rev5) do
      code_str = Isic.to_isic_string(entry.code)
      {:ok, parsed} = Isic.parse(code_str, :isic)
      assert parsed == entry.code, "ISIC roundtrip failed for #{code_str}"
    end
  end

  test "exhaustive DB roundtrip" do
    db = Isic.db25()

    for entry <- Isic.entries(db) do
      code_str = Isic.to_db_string(entry.code)
      {:ok, parsed} = Isic.parse(code_str, :db)
      assert parsed == entry.code, "DB roundtrip failed for #{code_str}"
    end
  end

  # -- Inspect tests --

  test "inspect does not display parts as charlist" do
    # Division 99 has parts [99] which is in printable ASCII range
    inspected = inspect(Code.division("V", 99))
    assert inspected =~ "parts: [99]"
    refute inspected =~ "~c"
  end

  # -- Cross-system lookup via shared division level --

  test "lookup same division code in different classifications" do
    db = Isic.db25()
    nace = Isic.nace21()
    isic_rev5 = Isic.isic_rev5()

    div = Code.division("A", 1)

    {:ok, db_entry} = Isic.lookup(db, div)
    assert db_entry.title =~ "Plante- og husdyravl"

    {:ok, nace_entry} = Isic.lookup(nace, div)
    assert nace_entry.title =~ "Crop and animal production"

    {:ok, isic_entry} = Isic.lookup(isic_rev5, div)
    assert isic_entry.title =~ "Crop and animal production"
  end
end
