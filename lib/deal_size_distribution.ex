defmodule DealSizeDistribution do
  @moduledoc """
  Deal size bands from a CSV with the columns `deal,amount,outcome` (`outcome` is `won` or `lost`).

  Band edges default to `5000,20000,50000`, which gives four bands: under 5,000; 5,000 to 19,999;
  20,000 to 49,999; 50,000 and over. A deal whose amount equals an edge belongs to the band that
  starts at that edge. Amounts must be non-negative numbers.
  """

  @default_edges [5000, 20000, 50000]
  @type deal :: %{deal: String.t(), amount: number(), won: boolean()}
  @type band :: %{label: String.t(), deals: non_neg_integer(), won: non_neg_integer(), win_rate: float() | nil, won_revenue: number(), share: float() | nil}

  @doc "The default band edges."
  def default_edges, do: @default_edges

  @doc "Parse a comma separated edge list such as `5000,20000,50000` (strictly ascending whole numbers, at least one)."
  @spec parse_edges(String.t()) :: {:ok, [non_neg_integer()]} | {:error, String.t()}
  def parse_edges(text) do
    parsed =
      text
      |> String.split(",")
      |> Enum.map(fn s ->
        case Integer.parse(String.trim(s)) do
          {n, ""} when n >= 0 -> n
          _ -> :bad
        end
      end)

    cond do
      :bad in parsed -> {:error, "bands must be whole numbers, 0 or more, like 5000,20000,50000"}
      parsed != Enum.sort(Enum.uniq(parsed)) -> {:error, "bands must be in strictly ascending order"}
      true -> {:ok, parsed}
    end
  end

  @doc "Parse the CSV text into deals."
  @spec parse(String.t()) :: {:ok, [deal]} | {:error, String.t()}
  def parse(text) do
    case String.split(text, ~r/\r?\n/, trim: true) do
      [] ->
        {:error, "empty input"}

      [header | rows] ->
        cols = header |> split_row() |> Enum.map(&String.downcase/1)

        if Enum.all?(~w(deal amount outcome), &(&1 in cols)) do
          rows
          |> Enum.with_index(2)
          |> Enum.reduce_while({:ok, []}, fn {row, line}, {:ok, acc} ->
            case build(cols, split_row(row), line) do
              {:ok, d} -> {:cont, {:ok, [d | acc]}}
              err -> {:halt, err}
            end
          end)
          |> case do
            {:ok, deals} -> {:ok, Enum.reverse(deals)}
            err -> err
          end
        else
          {:error, "columns needed: deal, amount, outcome"}
        end
    end
  end

  defp build(cols, fields, line) do
    if length(fields) != length(cols) do
      {:error, "line #{line}: expected #{length(cols)} fields, found #{length(fields)}"}
    else
      m = Enum.zip(cols, fields) |> Map.new()

      with {:ok, amount} <- parse_amount(m["amount"], line),
           {:ok, won} <- parse_outcome(m["outcome"], line) do
        {:ok, %{deal: m["deal"], amount: amount, won: won}}
      end
    end
  end

  defp parse_amount(s, line) do
    cond do
      Regex.match?(~r/^\d+$/, s) -> {:ok, String.to_integer(s)}
      Regex.match?(~r/^\d+\.\d+$/, s) -> {:ok, String.to_float(s)}
      Regex.match?(~r/^-\d+(\.\d+)?$/, s) -> {:error, "line #{line}: amount must not be negative, got #{inspect(s)}"}
      true -> {:error, "line #{line}: amount must be a number, got #{inspect(s)}"}
    end
  end

  defp parse_outcome(s, line) do
    case String.downcase(s) do
      "won" -> {:ok, true}
      "lost" -> {:ok, false}
      _ -> {:error, "line #{line}: outcome must be won or lost, got #{inspect(s)}"}
    end
  end

  defp split_row(row) do
    row
    |> String.graphemes()
    |> Enum.reduce({[""], false}, fn
      "\"", {[cur | rest], q} -> {[cur | rest], not q}
      ",", {[cur | rest], false} -> {["", cur | rest], false}
      ch, {[cur | rest], q} -> {[cur <> ch | rest], q}
    end)
    |> elem(0)
    |> Enum.reverse()
    |> Enum.map(&String.trim/1)
  end

  @doc "Index of the band an amount falls in, for the given ascending edges."
  @spec band_index(number(), [non_neg_integer()]) :: non_neg_integer()
  def band_index(amount, edges), do: Enum.count(edges, &(amount >= &1))

  @doc "Band labels for the given edges."
  @spec labels([non_neg_integer()]) :: [String.t()]
  def labels([first | _] = edges) do
    middle = edges |> Enum.chunk_every(2, 1, :discard) |> Enum.map(fn [lo, hi] -> "#{commas(lo)} to #{commas(hi - 1)}" end)
    ["under #{commas(first)}"] ++ middle ++ ["#{commas(List.last(edges))} and over"]
  end

  @doc "Per-band deals, wins, win rate and share of won revenue."
  @spec bands([deal], [non_neg_integer()]) :: [band]
  def bands(deals, edges) do
    total_won = deals |> Enum.filter(& &1.won) |> Enum.map(& &1.amount) |> Enum.sum()
    grouped = Enum.group_by(deals, &band_index(&1.amount, edges))

    for {label, i} <- Enum.with_index(labels(edges)) do
      ds = Map.get(grouped, i, [])
      won = Enum.filter(ds, & &1.won)
      rev = won |> Enum.map(& &1.amount) |> Enum.sum()

      %{
        label: label,
        deals: length(ds),
        won: length(won),
        win_rate: if(ds == [], do: nil, else: length(won) / length(ds) * 100),
        won_revenue: rev,
        share: if(total_won == 0, do: nil, else: rev / total_won * 100)
      }
    end
  end

  @doc "Median won deal size, or nil when nothing was won."
  @spec median_won([deal]) :: number() | nil
  def median_won(deals) do
    case deals |> Enum.filter(& &1.won) |> Enum.map(& &1.amount) |> Enum.sort() do
      [] -> nil
      s ->
        n = length(s)
        if rem(n, 2) == 1, do: Enum.at(s, div(n, 2)), else: (Enum.at(s, div(n, 2) - 1) + Enum.at(s, div(n, 2))) / 2
    end
  end

  @doc "Printable table followed by the median won deal size."
  @spec render([band], number() | nil) :: String.t()
  def render(bands, median) do
    head = String.pad_trailing("band", 20) <> String.pad_leading("deals", 6) <> String.pad_leading("won", 5) <> String.pad_leading("win rate", 10) <> String.pad_leading("won revenue share", 19) <> "\n"

    body =
      Enum.map_join(bands, "", fn b ->
        String.pad_trailing(b.label, 20) <>
          String.pad_leading(Integer.to_string(b.deals), 6) <>
          String.pad_leading(Integer.to_string(b.won), 5) <>
          String.pad_leading(pct(b.win_rate), 10) <>
          String.pad_leading(pct(b.share), 19) <> "\n"
      end)

    head <> body <> "\nmedian won deal size: " <> if(median, do: money(median), else: "n/a (no won deals)") <> "\n"
  end

  defp pct(nil), do: "n/a"
  defp pct(v), do: :erlang.float_to_binary(v * 1.0, decimals: 1) <> "%"

  defp money(v) when is_integer(v), do: commas(v)

  defp money(v) do
    cents = round(v * 100)
    whole = div(cents, 100)

    case rem(cents, 100) do
      0 -> commas(whole)
      c -> commas(whole) <> "." <> String.pad_leading(Integer.to_string(c), 2, "0")
    end
  end

  defp commas(n) when is_integer(n) do
    n |> Integer.to_string() |> String.reverse() |> String.replace(~r/(\d{3})(?=\d)/, "\\1,") |> String.reverse()
  end
end
