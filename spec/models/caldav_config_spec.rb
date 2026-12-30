RSpec.describe CaldavConfig do
  it "is valid without a caldav_calendar_color" do
    expect(build(:caldav_config, caldav_calendar_color: nil)).to be_valid
  end

  it "invalid without #RRGGBB format's caldav_calendar_color" do
    expect(build(:caldav_config, caldav_calendar_color: "bleu")).to be_invalid
    expect(build(:caldav_config, caldav_calendar_color: "003399")).to be_invalid
    expect(build(:caldav_config, caldav_calendar_color: "#003399")).to be_valid
  end

  describe ".unauthorized_error?" do
    def request_error(status)
      Calendav::RequestError.new(instance_double(HTTP::Response, status: HTTP::Response::Status.new(status)))
    end

    it "ne reconnaît que les réponses 401" do
      expect(described_class.unauthorized_error?(request_error(401))).to be(true)
      expect(described_class.unauthorized_error?(request_error(403))).to be(false)
      expect(described_class.unauthorized_error?(StandardError.new)).to be(false)
    end
  end

  describe "#flag_as_unauthorized!" do
    let(:caldav_config) { create(:caldav_config) }

    it "marque la config et prévient l’agent" do
      expect { caldav_config.flag_as_unauthorized! }.to have_enqueued_mail(Agents::CaldavSyncMailer, :password_rejected).once
      expect(caldav_config.reload).to be_unreachable
    end

    it "permet de relancer un import dès la réparation, même après une synchro très récente" do
      Caldav::ImportAbsencesFromCaldavJob.store_latest_run_timestamp(agent_id: caldav_config.agent_id)

      caldav_config.flag_as_unauthorized!
      caldav_config.update!(remote_access_status: "ok")

      expect { Caldav::ImportAbsencesFromCaldavJob.perform_later(caldav_config.agent_id) }
        .to have_enqueued_job(Caldav::ImportAbsencesFromCaldavJob)
    end

    it "ne prévient l’agent qu’une fois quand plusieurs jobs échouent" do
      other_job_config = described_class.find(caldav_config.id)

      expect do
        caldav_config.flag_as_unauthorized!
        other_job_config.flag_as_unauthorized!
      end.to have_enqueued_mail(Agents::CaldavSyncMailer, :password_rejected).once
    end

    it "ne fait rien si le mot de passe a été changé entre-temps" do
      described_class.find(caldav_config.id).update!(caldav_password: "nouveau_mot_de_passe")

      expect { caldav_config.flag_as_unauthorized! }.not_to have_enqueued_mail
      expect(caldav_config.reload).not_to be_unreachable
    end

    it "ne fait rien si la config est en cours de suppression" do
      caldav_config.update!(caldav_disconnect_started_at: Time.zone.now)

      expect { caldav_config.flag_as_unauthorized! }.not_to have_enqueued_mail
      expect(caldav_config.reload).not_to be_unreachable
    end
  end
end
