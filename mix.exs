defmodule DealSizeDistribution.MixProject do
  use Mix.Project

  def project do
    [
      app: :deal_size_distribution,
      version: "1.0.0",
      elixir: "~> 1.14",
      start_permanent: false,
      deps: [{:ex_doc, "~> 0.34", only: :dev, runtime: false}],
      docs: [main: "readme", extras: ["README.md"], source_url: "https://github.com/jaizendra-netizen/deal_size_distribution", homepage_url: "https://www.onegtmlab.dev/glossary/ideal-customer-profile"],
      description: "Elixir library and Mix task that groups deals into size bands and shows deals, wins, win rate and share of won revenue per band, plus the median won deal size.",
      package: [
        licenses: ["MIT"],
        files: ~w(lib test mix.exs README.md LICENSE),
        links: %{
          "GitHub" => "https://github.com/jaizendra-netizen/deal_size_distribution",
          "Website" => "https://www.onegtmlab.dev/glossary/ideal-customer-profile"
        }
      ]
    ]
  end

  def application, do: [extra_applications: [:logger]]
end
