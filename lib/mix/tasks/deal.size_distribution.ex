defmodule Mix.Tasks.Deal.SizeDistribution do
  @shortdoc "Deal size bands with win rate and share of won revenue"
  @moduledoc """
  Usage: `mix deal.size_distribution deals.csv [--bands 5000,20000,50000]`

  CSV columns: deal, amount, outcome (won or lost). Background: https://www.onegtmlab.dev/glossary/ideal-customer-profile
  """
  use Mix.Task

  @impl true
  def run(args) do
    {opts, files, invalid} = OptionParser.parse(args, strict: [bands: :string])

    case {files, invalid} do
      {[file], []} ->
        edges =
          case opts[:bands] do
            nil -> DealSizeDistribution.default_edges()
            text -> parse_edges(text)
          end

        with {:ok, text} <- File.read(file),
             {:ok, deals} <- DealSizeDistribution.parse(text) do
          bands = DealSizeDistribution.bands(deals, edges)
          bands |> DealSizeDistribution.render(DealSizeDistribution.median_won(deals)) |> Mix.shell().info()
        else
          {:error, reason} -> Mix.raise("error: #{format(reason)}")
        end

      _ ->
        Mix.raise("usage: mix deal.size_distribution deals.csv [--bands 5000,20000,50000]")
    end
  end

  defp parse_edges(text) do
    case DealSizeDistribution.parse_edges(text) do
      {:ok, edges} -> edges
      {:error, reason} -> Mix.raise("error: #{reason}")
    end
  end

  defp format(reason) when is_binary(reason), do: reason
  defp format(reason), do: inspect(reason)
end
