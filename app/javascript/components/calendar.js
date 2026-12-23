// FullCalendar v7 déclare `temporal-polyfill` en peerDependency : Yarn ne l'installe
// pas tout seul, d'où sa présence explicite dans package.json. Notre code n'importe
// pas `Temporal` : c'est FullCalendar qui importe `temporal-polyfill/fns/*` (API
// fonctionnelle, sans polyfill global), et esbuild l'inclut dans le bundle.
// Ne pas retirer cette dépendance.
import { Calendar } from 'fullcalendar';
import dayGridPlugin from 'fullcalendar/daygrid';
import timeGridPlugin from 'fullcalendar/timegrid';
import listPlugin from 'fullcalendar/list';
import interactionPlugin from 'fullcalendar/interaction';

import {
  classicTheme,
  buttonHintsButtons,
  defaultFullCalendarConfig,
  eventRenderer,
  setupRealtimeRefresh,
  setupAllDaySlotToggle,
  handleAjaxError,
  headerToolbarLayout,
  weekTitleFormat,
  dayHeaderContent,
  preferencesModalToggle,
  hiddenDays,
  calendarTimeRange,
} from './calendar/utils'

import Bowser from "bowser";
const browser = Bowser.getParser(window.navigator.userAgent);

export class AgendaMonoAgent {

  constructor() {
    this.calendarEl = document.getElementById('calendar');
    if (this.calendarEl == null || this.calendarEl.innerHTML !== "")
      return

    this.data = this.calendarEl.dataset
    this.fullCalendarInstance = this.initFullCalendar(this.calendarEl)
    setupAllDaySlotToggle(this.fullCalendarInstance);
    this.fullCalendarInstance.render();
    // Les icônes prev/next ont role="img" sans aria-label, ce qui pose un problème d'accessibilité.
    // Ces icônes sont purement décoratives, on peut donc retirer le rôle d'image pour qu'elles soient ignorées par les lecteurs d'écran.
    // On a placé des titles sur les boutons pour aider les personnes utilisant des lecteurs d’écrans. (voir buttonHints)
    this.calendarEl.querySelectorAll('.fc-icon[role="img"]').forEach(el => el.removeAttribute('role'));
    setupRealtimeRefresh(this.fullCalendarInstance, [this.data.agentId]);
  }

  initFullCalendar = () => {
    const options = {
      ...calendarTimeRange(this.data),
      plugins: [classicTheme, dayGridPlugin, timeGridPlugin, listPlugin, interactionPlugin],
      eventSources: JSON.parse(this.data.eventSourcesJson),
      eventSourceFailure: handleAjaxError,
      initialDate: this.getDefaultDate(),
      initialView: this.getDefaultView(),
      hiddenDays: hiddenDays(this.data),
      titleFormat: weekTitleFormat,
      dayHeaderContent: dayHeaderContent,
      select: this.selectEvent,
      headerToolbar: headerToolbarLayout,
      buttons: { ...buttonHintsButtons, preferencesModalToggle },
      views: {
        timeGridOneDay: {
          type: 'timeGrid',
          duration: { days: 1 },
          titleFormat: {
            month: 'long',
            year: 'numeric',
            day: 'numeric',
            weekday: 'long'
          },
        },
      },
      datesSet: this.datesSet,
      eventDidMount: eventRenderer(this.data.selectedEventId),
      backgroundEventDidMount: eventRenderer(this.data.selectedEventId),
    }
    return new Calendar(this.calendarEl, { ...defaultFullCalendarConfig(), ...options });
  }

  getDefaultView = () => {
    let defaultView = "timeGridOneDay";
    if (!browser.is("mobile")) {
      let viewFromLocalStorage = localStorage.getItem("calendarDefaultView");

      defaultView = ['dayGridMonth', 'timeGridWeek', 'timeGridOneDay', 'listWeek'].includes(viewFromLocalStorage) ? viewFromLocalStorage : "timeGridWeek";
    }
    return defaultView;
  }

  getDefaultDate = () => {
    return JSON.parse(this.data.defaultDateJson || sessionStorage.getItem('calendarStartDate'))
  }

  selectEvent = (info) => {
    const urlSearchParams = new URLSearchParams({
      starts_at: info.startStr,
      "agent_ids[]": this.data.agentId,
    });
    window.location = `/admin/organisations/${this.data.organisationId}/rdv_wizard_step/new?${urlSearchParams.toString()}`;;
  }

  datesSet = (info) => {
    // On stocke la dernière vue utilisée, pour pouvoir la charger la prochaine fois.
    localStorage.setItem("calendarDefaultView", info.view.type);

    if (
      this.currentTodayVisible && !this.isTodayVisible(info.view) &&
      this.currentViewType &&
      (
        (this.currentViewType == 'dayGridMonth' && info.view.type == 'timeGridWeek') ||
        (['dayGridMonth', 'timeGridWeek'].indexOf(this.currentViewType) >= 0 && info.view.type == 'timeGridOneDay')
      )
    ) {
      this.fullCalendarInstance.gotoDate(new Date())
      return false // unfortunately this does not cancel the current rendering but it's fast
    }
    this.currentTodayVisible = this.isTodayVisible(info.view);
    this.currentViewType = info.view.type;

    sessionStorage.setItem("calendarStartDate", JSON.stringify(info.view.currentStart))
    const printLinkElt = document.querySelector(".js-link-print-rdvs")

    if (printLinkElt) {
      printLinkElt.classList.toggle("d-none", info.view.type != "timeGridOneDay")
      if (info.view.type != "timeGridOneDay") return

      const url = new URL(printLinkElt.href)
      printLinkElt.querySelector(".js-date").innerHTML = Intl.DateTimeFormat("fr", { timeZone: "Europe/Paris", day: "numeric", month: "numeric", year: "numeric" }).format(info.view.currentStart)
      // L’utilisation de "en-CA" permet d’avoir le format YYYY-MM-DD, qui est celui attendu par le controller pour la recherche des rendez-vous.
      const currentStart = Intl.DateTimeFormat("en-CA", { timeZone: "Europe/Paris", year: "numeric", month: "2-digit", day: "2-digit" }).format(info.view.currentStart)
      url.searchParams.set("start", currentStart)
      url.searchParams.set("end", currentStart)


      printLinkElt.href = url.toString()
    }
  }

  isTodayVisible = ({ activeStart, activeEnd }) => {
    const now = new Date()
    return now >= activeStart && now <= activeEnd;
  }
}
