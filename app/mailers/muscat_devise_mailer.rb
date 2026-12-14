class MuscatDeviseMailer < Devise::Mailer
  around_action :force_english_locale

  def invitation_instructions(record, token, opts = {})
    sigla = record.workgroups.includes(:institutions)
      .flat_map { |workgroup| workgroup.institutions.map(&:siglum) }
      .compact_blank.uniq.sort
    @invitation_sigla = sigla.first(20)
    @invitation_sigla_remaining = [sigla.size - 20, 0].max

    attachments.inline["rism-logo.png"] = File.binread(
      Rails.root.join("public", "images", "logo-large-zr.png")
    )

    super
  end

  private

  def force_english_locale(&block)
    I18n.with_locale(:en, &block)
  end
end
