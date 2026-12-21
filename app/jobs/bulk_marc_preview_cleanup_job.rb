class BulkMarcPreviewCleanupJob < ApplicationJob
  queue_as :default

  def perform
    return 0 unless Rails.configuration.x.bulk_marc_editor_enabled

    deleted = BulkMarcEditDraft.cleanup!
    Rails.logger.info("Bulk MARC preview cleanup: deleted #{deleted} drafts")
    deleted
  end
end
