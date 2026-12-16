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

  def invitation_with_sigla(groups)
    workgroups = groups.map do |sigla|
      instance_double(Workgroup, institutions: sigla.map { |siglum| instance_double(Institution, siglum: siglum) })
    end
    allow(user.workgroups).to receive(:includes).with(:institutions).and_return(workgroups)
    described_class.invitation_instructions(user, "test-token").message
  end

  it "includes onboarding in both formats and shows 20 unique sorted sigla across workgroups" do
    sigla = 22.times.map { |index| format("CH-%03d", index) }
    mail = I18n.with_locale(:de) { invitation_with_sigla([sigla.reverse, [sigla.first, nil, ""]]) }

    [mail.html_part, mail.text_part].each do |part|
      body = part.body.decoded
      expect(body).to include("invitee", "CH-000", "CH-019", "2 more", "first 20 shown")
      expect(body).not_to include("CH-020", "CH-021", "translation missing")
      expect(body.index("CH-000")).to be < body.index("CH-019")
      expect(body).to include("https://muscat.rism.info/", "https://rismcommunity.slack.com/")
      expect(body).to include("https://rism.info/community/muscat/tutorials.html", "Steffen.Voss@bsb-muenchen.de")
      expect(body).to include("Muscat Google Group", "test-token")
    end
    expect(mail.html_part.body.decoded).to include("Invited &lt;Cataloguer&gt;")
    expect(mail.html_part.body.decoded).to include('href="mailto:Steffen.Voss@bsb-muenchen.de"')
    expect(mail.text_part.body.decoded).to include("Invited <Cataloguer>")
  end

  it "explains when no sigla are assigned" do
    mail = invitation_with_sigla([])

    [mail.html_part, mail.text_part].each do |part|
      expect(part.body.decoded).to include("No sigla have been assigned yet.")
      expect(part.body.decoded).not_to include("You have permissions to enter and edit")
    end
  end
end
