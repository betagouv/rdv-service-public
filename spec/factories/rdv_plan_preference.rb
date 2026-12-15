FactoryBot.define do
  factory :rdv_plan_preference do
    agent { create(:agent) }
    oauth_application { create(:oauth_application) }
  end
end
