# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Meeting agenda item update with a stale section",
               :skip_csrf,
               type: :rails_request do
  shared_let(:project) { create(:project, enabled_module_names: %w[meetings]) }
  shared_let(:editing_user) do
    create(:user, member_with_permissions: { project => %i[view_meetings manage_agendas] })
  end
  shared_let(:moving_user) do
    create(:user, member_with_permissions: { project => %i[view_meetings manage_agendas] })
  end

  shared_let(:meeting) { create(:meeting, project:) }
  shared_let(:section) { create(:meeting_section, meeting:, title: "Section") }
  shared_let(:other_section) { create(:meeting_section, meeting:, title: "Other section") }
  shared_let(:agenda_item) { create(:meeting_agenda_item, meeting:, meeting_section: section, title: "Agenda item") }

  let(:form_state) { { meeting_section_id: section.id, lock_version: agenda_item.lock_version } }

  before do
    # The other user moves the item away and deletes the section the form was rendered with
    MeetingAgendaItems::UpdateService
      .new(user: moving_user, model: agenda_item)
      .call(meeting_section_id: other_section.id, lock_version: agenda_item.lock_version)
    MeetingSections::DeleteService.new(user: moving_user, model: section).call

    login_as editing_user
  end

  it "reports a conflict instead of raising" do
    patch project_meeting_agenda_item_path(project, meeting, agenda_item),
          params: { meeting_agenda_item: form_state.merge(title: "Renamed") },
          headers: { "Accept" => "text/vnd.turbo-stream.html" }

    expect(response).to have_http_status(:ok)
    expect(response.body).to include(I18n.t("activerecord.errors.messages.error_conflict"))
    expect(agenda_item.reload.title).to eq("Agenda item")
    expect(agenda_item.meeting_section).to eq(other_section)
  end
end
