require "rails_helper"

RSpec.describe IngestionPipeline::SceneExtractionService do
  subject(:service) { described_class.new }

  it "extracts multiple scenes across chunks instead of collapsing the whole document" do
    chunks = [
      {
        chunk_index: 1,
        page_start: 1,
        page_end: 1,
        text: <<~TEXT
          CHAPTER 1
          DRAGON'S REST
          Welcome to Dragon's Rest, a sanctuary for travelers and adventurers.
        TEXT
      },
      {
        chunk_index: 2,
        page_start: 2,
        page_end: 2,
        text: <<~TEXT
          DROWNED SAILORS
          Three drowned sailors crawl from the surf and attack the party.
          A1: PATH AND MONASTIC CELLS
          A long path leads to quiet monastic cells above the beach.
        TEXT
      },
      {
        chunk_index: 3,
        page_start: 3,
        page_end: 3,
        text: <<~TEXT
          CHAPTER 2
          SEAGROW CAVES
          Fungal caves twist under the island and hide dangerous drakes.
        TEXT
      }
    ]

    result = service.extract(chunks: chunks)
    scenes = result.fetch(:scenes)

    expect(scenes.length).to be >= 3
    expect(scenes.map { |scene| scene[:title] }).to include(a_string_matching(/CHAPTER 1/i))
    expect(scenes.map { |scene| [scene[:page_start], scene[:page_end]] }).to include([1, 1], [2, 2], [3, 3])
  end

  it "falls back to one scene per chunk when explicit headings are missing" do
    chunks = [
      { chunk_index: 1, page_start: 5, page_end: 5, text: "The party rows through cold fog toward a ruined lighthouse." },
      { chunk_index: 2, page_start: 6, page_end: 6, text: "A cracked shrine overlooks the black water and distant storms." }
    ]

    scenes = service.extract(chunks: chunks).fetch(:scenes)

    expect(scenes.length).to eq(2)
    expect(scenes.map { |scene| scene[:title] }).to all(be_present)
    expect(scenes.map { |scene| [scene[:page_start], scene[:page_end]] }).to contain_exactly([5, 5], [6, 6])
  end
end
