class CreneauxSearch::Calculator
  def self.available_slots(date_range:, motif:, lieu: nil, agents: [], duration_in_min: nil)
    new(motif:, lieu:, date_range:, agents:, duration_in_min:).available_slots
  end

  def initialize(motif:, lieu:, date_range:, agents:, duration_in_min:)
    @motif = motif
    @lieu = lieu
    @date_range = date_range
    @agents = agents
    @duration_in_min = duration_in_min || motif.default_duration_in_min
  end

  def available_slots
    import_absences_from_caldav

    @datetime_range = CreneauxSearch::Range.ensure_date_range_with_time(@date_range)

    work_on_off_days = @motif.organisation.territory.work_on_sunday? # La colonne `work_on_sunday` indique aussi que les agents travaillent les jours fériés
    plage_ouvertures.map do |plage_ouverture|
      # Convention de nommage:
      #
      # - available/disponible : moments où l'agent déclare pouvoir assurer des rendez-vous
      #                          (via une plage d'ouverture, qui sera peut-être renommée en disponibilités)
      #                          mais il est possible que l'agent soit occupé par une absence, un rendez-vous ou autre chose
      # - busy/occupé : moment où l'agent est pris par un rendez-vous, une indispo, un congé, ou un évènement
      # - free/libre : moment où l'agent est effectivement libre: il est disponible et il n'est pas occupé
      #
      # pour résumer : "free times" = "available times" - "busy times"
      #
      free_times = FreeTimesFromPlageOuvertureAndBusyTimes.new(
        @datetime_range,
        plage_ouverture,
        work_on_off_days:
      ).perform

      minutes_after_rdvs = plage_ouverture.minutes_after_rdvs
      creneaux = SplitFreeTimeRangesIntoCreneaux.new(free_times, duration_in_min: @duration_in_min, minutes_after_rdvs:).perform(@datetime_range)
      creneaux.each do |creneau|
        creneau.motif = @motif
        creneau.agent = plage_ouverture.agent
        creneau.lieu_id = plage_ouverture.lieu_id
      end
    end.flatten
  end

  private

  def plage_ouvertures
    scope = PlageOuverture.not_expired
      .merge(@motif.plage_ouvertures)
      .in_range(@datetime_range)
      .joins(:agent)
      .includes(agent: :caldav_config)
      .merge(Agent.excluding_pending_invitation)

    scope = scope.where(agent: @agents) if @agents.present?
    scope = scope.where(lieu: @lieu) if @lieu.present?
    scope
  end

  def import_absences_from_caldav
    plage_ouvertures.map(&:agent).uniq.each do |agent|
      if agent.caldav_configured_and_ready_to_sync?
        Caldav::ImportAbsencesFromCaldavJob.perform_later(agent.id)
      end
    end
  end
end
