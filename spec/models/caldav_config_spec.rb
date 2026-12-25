RSpec.describe CaldavConfig do
  it "is valid without a caldav_calendar_color" do
    expect(build(:caldav_config, caldav_calendar_color: nil)).to be_valid
  end

  it "invalid without #RRGGBB format's caldav_calendar_color" do
    expect(build(:caldav_config, caldav_calendar_color: "bleu")).to be_invalid
    expect(build(:caldav_config, caldav_calendar_color: "003399")).to be_invalid
    expect(build(:caldav_config, caldav_calendar_color: "#003399")).to be_valid
  end

  describe ".access_denied?" do
    def request_error(status)
      Calendav::RequestError.new(instance_double(HTTP::Response, status: HTTP::Response::Status.new(status)))
    end

    it "reconnaît les réponses 401 et 403" do
      expect(described_class.access_denied?(request_error(401))).to be(true)
      expect(described_class.access_denied?(request_error(403))).to be(true)
    end

    it "ignore les autres erreurs" do
      expect(described_class.access_denied?(request_error(500))).to be(false)
      expect(described_class.access_denied?(StandardError.new)).to be(false)
    end
  end

  describe "#flag_as_broken!" do
    let(:caldav_config) { create(:caldav_config) }

    it "enregistre la raison et prévient l’agent" do
      expect { caldav_config.flag_as_broken!(:unauthorized) }.to have_enqueued_mail(Agents::CaldavSyncMailer, :config_broken)
      expect(caldav_config.reload).to be_remote_access_unauthorized
    end

    it "ne prévient l’agent qu’une fois" do
      caldav_config.flag_as_broken!(:unauthorized)
      expect { caldav_config.flag_as_broken!(:unauthorized) }.not_to have_enqueued_mail
    end

    it "passe de unauthorized à forbidden, mais pas l’inverse" do
      caldav_config.flag_as_broken!(:unauthorized)
      expect { caldav_config.flag_as_broken!(:forbidden) }.to have_enqueued_mail(Agents::CaldavSyncMailer, :config_broken)
      expect { caldav_config.flag_as_broken!(:unauthorized) }.not_to have_enqueued_mail
      expect(caldav_config.reload).to be_remote_access_forbidden
    end
  end
end
