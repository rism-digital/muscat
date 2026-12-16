require "rails_helper"

RSpec.describe MuscatDeviseMailer, type: :mailer do
  let(:user) { build(:user, name: "Invited <Cataloguer>", username: "invitee") }

  ["localhost:3000", "https://muscat-test.rism.info"].each do |configured_url|
    it "uses #{configured_url} for the password reset link" do
      stub_const("RISM::MUSCAT_URL", configured_url)
      mail = described_class.reset_password_instructions(user, "reset-test-token").message
      link = Nokogiri::HTML(mail.body.decoded).at_css('a[href*="reset_password_token"]')["href"]
      uri = URI.parse(link)
      expected = URI.parse(configured_url.start_with?("https://") ? configured_url : "http://#{configured_url}")

      expect([uri.scheme, uri.host, uri.port]).to eq([expected.scheme, expected.host, expected.port])
      expect(uri.query).to include("reset_password_token=reset-test-token")
    end
  end

  it "includes onboarding in both formats without listing sigla" do
    mail = I18n.with_locale(:de) { described_class.invitation_instructions(user, "test-token").message }

    [mail.html_part, mail.text_part].each do |part|
      body = part.body.decoded
      expect(body).to include("invitee", "Muscat Google Group", "test-token")
      expect(body).not_to include("sigla", "CH-000", "first 20 shown", "No sigla have been assigned")
      expect(body).to include("https://muscat.rism.info/", "https://rismcommunity.slack.com/")
      expect(body).to include("https://rism.info/community/muscat/tutorials.html", "Steffen.Voss@bsb-muenchen.de")
    end
    expect(mail.html_part.body.decoded).to include("Invited &lt;Cataloguer&gt;")
    expect(mail.html_part.body.decoded).to include('href="mailto:Steffen.Voss@bsb-muenchen.de"')
    expect(mail.text_part.body.decoded).to include("Invited <Cataloguer>")
  end

end
