module ActiveAdmin
  module Views
    module Head
      def build_active_admin_head
        within super do
          text_node javascript_include_tag("edtf_subfield", defer: true)
          if Rails.configuration.x.bulk_marc_editor_enabled
            text_node javascript_include_tag("bulk_marc_editor", defer: true)
          end
          text_node javascript_include_tag("active_admin_mention_input", defer: true)
          text_node javascript_include_tag("diva_viewer", defer: true)
        end
      end
    end
  end
end

ActiveAdmin::Views::Pages::Base.send :prepend, ActiveAdmin::Views::Head
