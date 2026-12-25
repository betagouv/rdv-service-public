RSpec.describe CaldavConfig do
  it "is valid without a caldav_calendar_color" do
    expect(build(:caldav_config, caldav_calendar_color: nil)).to be_valid
  end

  it "invalid without #RRGGBB format's caldav_calendar_color" do
    expect(build(:caldav_config, caldav_calendar_color: "bleu")).to be_invalid
    expect(build(:caldav_config, caldav_calendar_color: "003399")).to be_invalid
    expect(build(:caldav_config, caldav_calendar_color: "#003399")).to be_valid
  end

  describe "#flag_as_broken_if_access_denied!" do
    let(:caldav_config) { create(:caldav_config) }

    def request_error(status)
      Calendav::RequestError.new(instance_double(HTTP::Response, status: HTTP::Response::Status.new(status)))
    end

    { 401 => "unauthorized", 403 => "forbidden" }.each do |status, broken_reason|
      it "marque la config comme #{broken_reason} en cas de réponse #{status}" do
        expect(caldav_config.flag_as_broken_if_access_denied!(request_error(status))).to be_present
        expect(caldav_config.reload.broken_reason).to eq(broken_reason)
      end
    end

    it "ignore les autres erreurs" do
      expect(caldav_config.flag_as_broken_if_access_denied!(request_error(500))).to be_nil
      expect(caldav_config.flag_as_broken_if_access_denied!(StandardError.new)).to be_nil
      expect(caldav_config.reload).not_to be_broken
    end
  end

  describe "#flag_as_broken!" do
    let(:caldav_config) { create(:caldav_config) }

    it "enregistre la raison et prévient l’agent" do
      expect { caldav_config.flag_as_broken!(:unauthorized) }.to have_enqueued_mail(Agents::CaldavSyncMailer, :config_broken)
      expect(caldav_config.reload).to be_broken_unauthorized
    end

    it "ne prévient l’agent qu’une fois" do
      caldav_config.flag_as_broken!(:unauthorized)
      expect { caldav_config.flag_as_broken!(:unauthorized) }.not_to have_enqueued_mail
    end

    it "passe de unauthorized à forbidden, mais pas l’inverse" do
      caldav_config.flag_as_broken!(:unauthorized)
      expect { caldav_config.flag_as_broken!(:forbidden) }.to have_enqueued_mail(Agents::CaldavSyncMailer, :config_broken)
      expect { caldav_config.flag_as_broken!(:unauthorized) }.not_to have_enqueued_mail
      expect(caldav_config.reload).to be_broken_forbidden
    end
  end
end
