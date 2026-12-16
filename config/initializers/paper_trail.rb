require "paper_trail/events/base"

Rails.application.config.to_prepare do
  PaperTrail::Events::Base.prepend(RdvContextNotStoredInVersions)
end
