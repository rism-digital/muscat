require "rails_helper"

RSpec.describe Users::PasswordsController, type: :controller do
  render_views

  let(:user) { create(:user, workgroups: []) }
  let(:token) { user.send(:set_reset_password_token) }

  before do
    @request.env["devise.mapping"] = Devise.mappings[:user]
  end

  def page
    Nokogiri::HTML(response.body)
  end

  it "identifies the account and both new-password fields for password managers" do
    get :edit, params: { reset_password_token: token }

    expect(response).to have_http_status(:ok)
    account = page.at_css('input[autocomplete="username"]')
    expect(account["value"]).to eq(user.username)
    expect(account["type"]).to eq("hidden")
    expect(page.at_css(".password-reset-account").text).to include(user.username)
    %w[password password_confirmation].each do |field|
      input = page.at_css("input[name='user[#{field}]']")
      expect(input["type"]).to eq("password")
      expect(input["autocomplete"]).to eq("new-password")
      expect(input["minlength"]).to eq(Devise.password_length.min.to_s)
    end
    expect(page.at_css('input[name="user[reset_password_token]"]')["value"]).to eq(token)
  end

  it "does not reveal an account for an invalid token" do
    get :edit, params: { reset_password_token: "invalid-token", username: "untrusted" }

    expect(page.at_css('input[autocomplete="username"]')).to be_nil
    expect(response.body).not_to include("untrusted")
  end

  it "accepts username or email in a text input on the reset-link request form" do
    get :new

    expect(response).to have_http_status(:ok)
    input = page.at_css('input[name="user[login]"]')
    expect(input["type"]).to eq("text")
    expect(input["autocomplete"]).to eq("username")
    expect(page.text).to include("Username or email")
  end

  it "sends a reset link for a username or email, ignoring case and surrounding spaces" do
    user
    [" FRED ", " FRED@EXAMPLE.COM "].each do |login|
      expect {
        post :create, params: { user: { login: login } }
      }.to change { ActionMailer::Base.deliveries.size }.by(1)
      expect(ActionMailer::Base.deliveries.last.to).to eq([user.email])
      expect(response).to have_http_status(:redirect)
    end
  end

  it "supports submissions from the previous email-only request form" do
    user
    expect {
      post :create, params: { user: { email: user.email } }
    }.to change { ActionMailer::Base.deliveries.size }.by(1)
    expect(ActionMailer::Base.deliveries.last.to).to eq([user.email])
  end

  it "does not send mail for an unknown or blank account identifier" do
    ["nobody", " "].each do |login|
      expect {
        post :create, params: { user: { login: login } }
      }.not_to change { ActionMailer::Base.deliveries.size }
      # Preserve Devise's paranoid response: do not disclose account existence.
      expect(response).to have_http_status(:redirect)
    end
  end

  it "does not reveal an account or change its password for an expired token" do
    raw_token = token
    user.update_column(:reset_password_sent_at, (Devise.reset_password_within + 1.minute).ago)
    get :edit, params: { reset_password_token: raw_token }
    expect(page.at_css('input[autocomplete="username"]')).to be_nil

    put :update, params: { user: { reset_password_token: raw_token, password: "NewPassword123", password_confirmation: "NewPassword123" } }
    expect(user.reload.valid_password?("NewPassword123")).to be(false)
    expect(page.at_css('input[autocomplete="username"]')).to be_nil
  end

  it "keeps the account hint after a validation error and ignores submitted usernames" do
    put :update, params: { user: { reset_password_token: token, username: "untrusted", password: "NewPassword123", password_confirmation: "Mismatch123" } }

    expect(page.at_css('input[autocomplete="username"]')["value"]).to eq(user.username)
    expect(page.css('input[autocomplete="new-password"]').size).to eq(2)
    expect(user.reload.valid_password?("NewPassword123")).to be(false)
  end

  it "resets the password normally and invalidates the used token" do
    raw_token = token
    put :update, params: { user: { reset_password_token: raw_token, username: "untrusted", password: "NewPassword123", password_confirmation: "NewPassword123" } }

    expect(response).to have_http_status(:redirect)
    expect(user.reload.valid_password?("NewPassword123")).to be(true)
    expect(user.username).to eq("fred")
    expect(user.reset_password_token).to be_nil
    expect(User.with_reset_password_token(raw_token)).to be_nil
  end
end
