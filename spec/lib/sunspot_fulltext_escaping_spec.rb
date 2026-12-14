require "rails_helper"

RSpec.describe "Sunspot nested fulltext escaping" do
  def nested_keywords(value)
    Sunspot::Query::Dismax.new(value).to_subquery.fetch(:q)
  end

  it "escapes a trailing backslash before the closing query quote" do
    query = nested_keywords("Querelle Capricieuse\\")

    expect(query).to eq('_query_:"{!edismax }Querelle Capricieuse' + ('\\' * 2) + '"')
  end

  it "preserves escaped quotes and backslashes through the outer query layer" do
    ['"Querelle Capricieuse"', 'Querelle\\" Capricieuse', 'a\\\\b', "Silva, Óscar", "d'India"].each do |value|
      query = nested_keywords(value)
      payload = query.delete_prefix('_query_:"').delete_suffix('"')
      decoded = payload.gsub(/\\(.)/m) { Regexp.last_match(1) }

      expect(decoded).to eq("{!edismax }#{value}")
    end
  end

  it "keeps the title and composer as separate clauses in a combined search" do
    search = Sunspot.new_search(Source) do
      fulltext "Querelle Capricieuse\\", fields: [:title]
      fulltext "Silva, Óscar", fields: [:composer]
    end

    expect(search.query.to_params[:q]).to include("Querelle Capricieuse" + ('\\' * 2) + '"')
    expect(search.query.to_params[:q]).to include("composer_texts", "Silva, Óscar")
  end
end
