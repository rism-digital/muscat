require "rails_helper"

Rails.application.reload_routes!

RSpec.describe Admin::SourcesController, type: :controller do
  before do
    sign_in create(:admin, workgroups: [])
    allow(ExceptionNotifier).to receive(:notify_exception).and_return(true)
  end

  it "reports an invalid browser search once and redirects to the list with a banner" do
    get :index, params: { q: { title_cont: ["Mass"] } }

    expect(response).to redirect_to(admin_sources_path(clear_filters: true))
    expect(flash[:error]).to eq(I18n.t("search.invalid_parameters"))
    expect(ExceptionNotifier).to have_received(:notify_exception)
      .with(instance_of(Muscat::SearchValidation::InvalidSearch), env: request.env).once
  end

  it "clears the failed resource's saved search without removing another resource's filters" do
    cookies["tab-id"] = "test-tab"
    session[:select] = "sources"
    stored = {
      "last_search_filter" => {
        "sources" => { "record_type_with_integer" => ["invalid"] },
        "people" => { "full_name_cont" => "Bach" }
      },
      "last_search_page" => { "sources" => "4" },
      "last_per_page" => { "sources" => "30" },
      "last_order_page" => { "sources" => "id_desc" },
      "last_scope" => { "sources" => "all" }
    }
    allow(controller).to receive(:get_saved_filters_for).and_return(stored)

    get :index

    expect(response).to redirect_to(admin_sources_path(clear_filters: true))
    stored.each_value { |storage| expect(storage).not_to have_key("sources") }
    expect(stored["last_search_filter"]["people"]).to eq("full_name_cont" => "Bach")
    expect(ExceptionNotifier).to have_received(:notify_exception).once
  end

  it "keeps JSON errors as HTTP 400 responses and reports them" do
    # Sources currently allows HTML only. Exercise the shared handler's JSON
    # branch without changing ActiveAdmin's format restrictions in the app.
    allow(controller).to receive(:restrict_format_access!)
    get :index, params: { q: { title_cont: ["Mass"] } }, format: :json

    expect(response).to have_http_status(:bad_request)
    expect(response.parsed_body).to eq("error" => I18n.t("search.invalid_parameters"))
    expect(ExceptionNotifier).to have_received(:notify_exception).once
  end

  it "still redirects with a banner if the notifier fails" do
    allow(ExceptionNotifier).to receive(:notify_exception).and_raise(IOError, "SMTP unavailable")

    get :index, params: { q: { title_cont: ["Mass"] } }

    expect(response).to redirect_to(admin_sources_path(clear_filters: true))
    expect(flash[:error]).to be_present
  end

  it "does not catch unrelated bad requests" do
    allow(Source).to receive(:search_as_ransack).and_raise(ActionController::BadRequest, "Unrelated failure")

    expect { get :index }.to raise_error(ActionController::BadRequest, "Unrelated failure")
    expect(ExceptionNotifier).not_to have_received(:notify_exception)
  end
end
