class MuscatDeviseMailer < Devise::Mailer
  around_action :force_english_locale

  def default_url_options
    # Email has no request host. Use the configured public URL, including the
    # development port, rather than the environment's hardcoded mailer host.
    url = RISM::MUSCAT_URL
    uri = URI.parse(url.include?("://") ? url : "http://#{url}")
    super.merge(host: uri.host, port: uri.port, protocol: uri.scheme)
  end

  def invitation_instructions(record, token, opts = {})
    sigla = record.workgroups.includes(:institutions)
      .flat_map { |workgroup| workgroup.institutions.map(&:siglum) }
      .compact_blank.uniq.sort
    @invitation_sigla = sigla.first(20)
    @invitation_sigla_remaining = [sigla.size - 20, 0].max

    attach_rism_logo

    super
  end

  def reset_password_instructions(record, token, opts = {})
    attach_rism_logo

    super
  end

  private

  def force_english_locale(&block)
    I18n.with_locale(:en, &block)
  end

  def attach_rism_logo
    attachments.inline["rism-logo.png"] = File.binread(
      Rails.root.join("public", "images", "logo-large-zr.png")
    )
  end
end
