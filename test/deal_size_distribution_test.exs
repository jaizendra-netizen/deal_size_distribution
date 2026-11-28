defmodule DealSizeDistributionTest do
  use ExUnit.Case

  @edges [5000, 20000, 50000]

  test "labels for the default edges" do
    assert DealSizeDistribution.labels(@edges) ==
             ["under 5,000", "5,000 to 19,999", "20,000 to 49,999", "50,000 and over"]
  end

  test "an amount on an edge goes into the band that starts there" do
    assert DealSizeDistribution.band_index(4999, @edges) == 0
    assert DealSizeDistribution.band_index(5000, @edges) == 1
    assert DealSizeDistribution.band_index(19999, @edges) == 1
    assert DealSizeDistribution.band_index(20000, @edges) == 2
    assert DealSizeDistribution.band_index(50000, @edges) == 3
  end

  test "sample.csv numbers shown in the README, hand-checked" do
    {:ok, deals} = DealSizeDistribution.parse(File.read!("sample.csv"))
    assert length(deals) == 12
    [b1, b2, b3, b4] = DealSizeDistribution.bands(deals, @edges)

    # under 5,000: d01 won 3000, d02 lost, d03 won 2000 -> 3 deals, 2 won, 2/3, revenue 5000
    assert {b1.deals, b1.won, b1.won_revenue} == {3, 2, 5000}
    assert_in_delta b1.win_rate, 66.6667, 1.0e-3
    # 5,000 to 19,999: d04 won 5000, d05 won 10000, d06 lost, d07 lost -> 4, 2, 50%, 15000
    assert {b2.deals, b2.won, b2.won_revenue, b2.win_rate} == {4, 2, 15000, 50.0}
    # 20,000 to 49,999: d08 won 20000, d09 won 25000, d10 lost -> 3, 2, 2/3, 45000
    assert {b3.deals, b3.won, b3.won_revenue} == {3, 2, 45000}
    # 50,000 and over: d11 won 50000, d12 lost -> 2, 1, 50%, 50000
    assert {b4.deals, b4.won, b4.won_revenue, b4.win_rate} == {2, 1, 50000, 50.0}

    # total won revenue = 5000 + 15000 + 45000 + 50000 = 115000
    assert_in_delta b1.share, 5000 / 115_000 * 100, 1.0e-9
    assert_in_delta b1.share, 4.3478, 1.0e-3
    assert_in_delta b2.share, 13.0435, 1.0e-3
    assert_in_delta b3.share, 39.1304, 1.0e-3
    assert_in_delta b4.share, 43.4783, 1.0e-3

    # won amounts sorted: 2000 3000 5000 10000 20000 25000 50000 -> median 10000
    assert DealSizeDistribution.median_won(deals) == 10000
  end

  test "even count median and decimals" do
    deals = [%{deal: "a", amount: 10, won: true}, %{deal: "b", amount: 15.5, won: true}, %{deal: "c", amount: 99, won: false}]
    assert DealSizeDistribution.median_won(deals) == 12.75
  end

  test "custom bands change the labels and counts" do
    {:ok, deals} = DealSizeDistribution.parse(File.read!("sample.csv"))
    {:ok, edges} = DealSizeDistribution.parse_edges("10000")
    [low, high] = DealSizeDistribution.bands(deals, edges)
    assert low.label == "under 10,000" and high.label == "10,000 and over"
    # under 10,000: d01 d02 d03 d04 -> 4 deals; d05 (10000) starts the upper band -> 8 deals
    assert {low.deals, high.deals} == {4, 8}
    assert low.won == 3 and high.won == 4
  end

  test "no won deals gives nil median and nil shares" do
    deals = [%{deal: "a", amount: 100, won: false}]
    assert DealSizeDistribution.median_won(deals) == nil
    assert [%{share: nil, win_rate: +0.0}, %{deals: 0, win_rate: nil}] = DealSizeDistribution.bands(deals, [5000])
    assert DealSizeDistribution.render(DealSizeDistribution.bands(deals, [5000]), nil) =~ "n/a (no won deals)"
  end

  test "render output" do
    {:ok, deals} = DealSizeDistribution.parse(File.read!("sample.csv"))
    out = DealSizeDistribution.render(DealSizeDistribution.bands(deals, @edges), DealSizeDistribution.median_won(deals))
    assert out =~ "under 5,000"
    assert out =~ "66.7%"
    assert out =~ "43.5%"
    assert out =~ "median won deal size: 10,000"
  end

  test "non-numeric and negative amounts are errors" do
    assert {:error, m1} = DealSizeDistribution.parse("deal,amount,outcome\na,abc,won\n")
    assert m1 =~ "line 2" and m1 =~ "must be a number"
    assert {:error, m2} = DealSizeDistribution.parse("deal,amount,outcome\na,-5,won\n")
    assert m2 =~ "must not be negative"
    assert {:error, _} = DealSizeDistribution.parse("deal,amount,outcome\na,1e3,won\n")
    assert {:error, _} = DealSizeDistribution.parse("deal,amount,outcome\na,,won\n")
  end

  test "bad outcome, columns, empty input" do
    assert {:error, "line 2: outcome" <> _} = DealSizeDistribution.parse("deal,amount,outcome\na,10,open\n")
    assert {:error, "columns needed" <> _} = DealSizeDistribution.parse("deal,amount\na,10\n")
    assert {:error, "empty input"} = DealSizeDistribution.parse("")
  end

  test "band edges validation" do
    assert {:ok, [1, 2, 3]} = DealSizeDistribution.parse_edges("1, 2,3")
    assert {:error, _} = DealSizeDistribution.parse_edges("5,3")
    assert {:error, _} = DealSizeDistribution.parse_edges("5,5")
    assert {:error, _} = DealSizeDistribution.parse_edges("a,5")
    assert {:error, _} = DealSizeDistribution.parse_edges("-1,5")
  end
end
