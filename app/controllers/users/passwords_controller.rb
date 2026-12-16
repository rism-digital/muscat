module Users
  class PasswordsController < ActiveAdmin::Devise::PasswordsController
    before_action :normalize_reset_login, only: :create
    before_action :set_password_manager_username, only: [:edit, :update]

    private

    # Accept the old email-only form as well as the username/email input.
    def normalize_reset_login
      attributes = resource_params
      login = attributes[:login] || attributes[:email]
      return if login.nil?
      raise ActionController::BadRequest, "Invalid account identifier" unless login.is_a?(String)

      params[resource_name][:login] = login.strip
    end

    # Devise's edit action builds an empty resource. Resolve the reset token
    # separately so password managers know which account to update, including
    # when validation redisplays the form. Never trust a submitted username.
    def set_password_manager_username
      token = action_name == "edit" ? params[:reset_password_token] : resource_params[:reset_password_token]
      return unless token.is_a?(String) && token.present?

      account = resource_class.with_reset_password_token(token)
      @reset_password_username = account.username if account&.reset_password_period_valid?
    end
  end
end
