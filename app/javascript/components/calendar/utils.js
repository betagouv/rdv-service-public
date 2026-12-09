import frLocale from 'fullcalendar/locales/fr';
import { getConsumer, destroyConsumer } from "../../cable/consumer";
import { JsonRequestError } from "fullcalendar";
import classicTheme from 'fullcalendar/themes/classic';
import 'fullcalendar/skeleton.css';
import 'fullcalendar/themes/classic/theme.css';
import 'fullcalendar/themes/classic/palette.css';
import { rdvTheme } from './fullcalendar-theme';

export const headerToolbarLayout = { left: "today,prev,next,title", center: "dayGridMonth,timeGridWeek,timeGridOneDay,listWeek", right: "preferencesModalToggle" };

export const weekTitleFormat = { month: "long", year: "numeric" };

export const preferencesModalToggle = {
  text: "Préférences d’affichage",
  click: () => { window.dsfr(document.getElementById("agenda-preferences-modal")).modal.disclose(); },
};

const CUSTOM_HEADER_FORMATS = {
  timeGridWeek: { weekday: "short", day: "numeric" },
  timeGridOneDay: { weekday: "short", day: "numeric" },
  dayGridMonth: { weekday: "long" },
  resourceTimeGridWeek: { weekday: "short", day: "numeric" },
};
export const dayHeaderContent = ({ date, view }) => {
  const customFormat = CUSTOM_HEADER_FORMATS[view.type];
  if (customFormat) {
    return new Intl.DateTimeFormat('fr-FR', { timeZone: "Europe/Paris", ...customFormat }, ).format(date);
  }
  return true; // v6 : retourner true pour afficher le contenu par défaut
};

// On empêche de sélectionner plusieurs jours car ce n'est pas actuellement
// pertinent ni pour les RDV ni pour les plages d'ouverture.
const canSelectOnlyOneDay = (selectInfo) => {

  // vue mensuelle (dayGridMonth)
  if (selectInfo.allDay) {
    // Quand on clique sur un seul jour, FullCalendar nous fournit un interval d'exactement 24h.
    return selectInfo.end - selectInfo.start === 24 * 60 * 60 * 1000;
  }

  // vue hebdo / quotidienne (timeGrid___)
  else {
    const startDate = selectInfo.startStr.slice(0, 10);
    const endDate = selectInfo.endStr.slice(0, 10);
    return startDate === endDate;
  }

};

export const hiddenDays = ({ displaySaturdays, displaySundays }) => {
  const hiddenDays = []
  if (displaySaturdays !== "true") {
    hiddenDays.push(6);
  }
  if (displaySundays !== "true") {
    hiddenDays.push(0);
  }
  return hiddenDays;
};

// En v7, buttonHints est remplacé par hint dans ButtonInput (option buttons)
// Le 2e argument est l'unité en anglais normalisé ("day", "week", "month")
const buttonHintsButtons = {
  prev: {
    hint: (_, unit) => {
      const labels = { day: "Jour précédent", week: "Semaine précédente", month: "Mois précédent" };
      return labels[unit] || "Précédent";
    },
  },
  next: {
    hint: (_, unit) => {
      const labels = { day: "Jour suivant", week: "Semaine suivante", month: "Mois suivant" };
      return labels[unit] || "Suivant";
    },
  },
};

const defaultFullCalendarConfig = () => ({
  ...rdvTheme,
  locale: frLocale,
  buttons: buttonHintsButtons,
  allDaySlot: false,
  // Le libellé "Toute la journée" est masqué visuellement mais conservé pour les lecteurs d'écran
  allDayHeaderContent: ({ text }) => ({ html: `<span class="fr-sr-only">${text}</span>` }),
  height: "auto",
  selectable: true,
  nowIndicator: true,
  businessHours: {
    // days of week. an array of zero-based day of week integers (0=Sunday)
    daysOfWeek: [1, 2, 3, 4, 5, 6, 0],
      startTime: '07:00',
      endTime: '20:00',
  },
  eventTimeFormat: { hour: "numeric", minute: "2-digit", omitZeroMinute: true },
  displayEventEnd: false,
  selectAllow: canSelectOnlyOneDay,
  eventClass: eventClassNames,
  eventMouseLeave: () => hideEventTooltip(), // extra security

  // Avec la valeur par défaut (15), les RDVs de 10 minutes sont affichés côte-à-côte, car :
  //   1. FullCalendar estime que c'est plus lisible de "gonfler" un peu l'affichage d'un événement très court (augmenter sa hauteur).
  //   2. FullCalendar affiche côte-à-côte des événements qui se chevauchent.
  //   3. Les événements de 10 minutes se chevauchent une fois gonflés.
  // Nous disons donc ici à FullCalendar de ne pas gonfler les événements courts, afin qu'ils
  // soient affichés les uns en dessous des autres, pour une meilleure lisibilité.
  // Nous gardons malgré tout une hauteur minimale de 8px car c'est la limite à laquelle on ne voit même plus le texte.
  eventMinHeight: 8,

  // This is a hack to make sure that the events will be shown at the proper time in the calendar.
  // If this is removed, there is a bug that causes the events in the calendar to be show at the wrong
  // time for agents that are not in the Paris timezone.
  // The proper fix for this would be to make sure we store all rdvs with the right timezone, but that's a much bigger project.
  // The timezone is forced to paris on the server side, so if we make sure that we also force it to the same timezone here,
  // we always have a consistent result.
  // We're always assuming that people are interested in their local time.
  //
  // There is one case for which this fix would fail: if the local time of the user and the agent is not the same (for example the agent is
  // in the métropole and the user is at la réunion), they will not see the same time
  // for the rdv. This seems unlikely for now.
  timeZone: "Europe/Paris",
});

function eventClassNames(info) {
  let extendedProps = info.event.extendedProps;
  const customCssClasses = ["rdv-fc-event"];

  // La nomenclature visuelle pour l'affichage des RDVs selon le statut est la suivante :
  // - RDV à renseigner / futur (unknown)   -> aucun effet
  // - RDV honoré (seen)                    -> transparent
  // - RDV non excusé, aka lapin (noshow)   -> barré
  // - RDV annulé par l'usager (excused)    -> transparent + barré
  // - RDV annulé par le service (revoked)  -> transparent + barré
  if(extendedProps.status === "seen") {
    customCssClasses.push("rdv-fc-event-transparent");
  }
  else if (extendedProps.status === "noshow") {
    customCssClasses.push("rdv-fc-event-barre");
  }
  else if (extendedProps.status === "excused" || extendedProps.status === "revoked") {
    customCssClasses.push("rdv-fc-event-transparent");
    customCssClasses.push("rdv-fc-event-barre");
  }

  if (extendedProps.unauthorizedRdvExplanation) {
    customCssClasses.push("rdv-fc-unauthorized-rdv");
  }

  if (extendedProps.userInWaitingRoom == true) {
    customCssClasses.push("rdv-fc-event-waiting");
  }

  return customCssClasses.join(' ');
}

// Tooltip pour les événements du calendrier (RDV, plages d'ouverture, etc.), avec un style
// visuel inspiré du DSFR.
// Le composant Infobulle DSFR suppose une paire déclarative fixe trigger/tooltip dans
// le DOM, ce qui ne correspond de toute façon pas à nos événements créés/détruits dynamiquement
// par centaines. On garde `role="tooltip"` + `aria-describedby` (sémantique ARIA standard, sans
// effet de bord JS) mais avec nos propres classes. Un unique nœud de tooltip est réutilisé pour
// tous les événements.
const EVENT_TOOLTIP_ID = "rdv-calendar-event-tooltip";

function getOrCreateEventTooltipElement() {
  let tooltip = document.getElementById(EVENT_TOOLTIP_ID);
  if (!tooltip) {
    tooltip = document.createElement("span");
    tooltip.id = EVENT_TOOLTIP_ID;
    tooltip.setAttribute("role", "tooltip");
    tooltip.className = "rdv-calendar-tooltip";
    document.body.appendChild(tooltip);
  }
  return tooltip;
}

function showEventTooltip(triggerEl, html) {
  const tooltip = getOrCreateEventTooltipElement();
  tooltip.innerHTML = html;
  tooltip.classList.add("rdv-calendar-tooltip--shown");

  const triggerRect = triggerEl.getBoundingClientRect();
  const tooltipRect = tooltip.getBoundingClientRect();

  const placedAbove = triggerRect.top >= tooltipRect.height + 8;
  tooltip.classList.toggle("rdv-calendar-tooltip--top", placedAbove);
  tooltip.classList.toggle("rdv-calendar-tooltip--bottom", !placedAbove);

  const top = placedAbove ? triggerRect.top - tooltipRect.height - 8 : triggerRect.bottom + 8;
  const left = Math.min(
    Math.max(8, triggerRect.left + triggerRect.width / 2 - tooltipRect.width / 2),
    window.innerWidth - tooltipRect.width - 8
  );

  tooltip.style.position = "fixed";
  tooltip.style.top = `${top}px`;
  tooltip.style.left = `${left}px`;
}

function hideEventTooltip() {
  document.getElementById(EVENT_TOOLTIP_ID)?.classList.remove("rdv-calendar-tooltip--shown");
}

function eventRenderer(selectedEventId) {
  // On renvoie une fonction qui aura le bon selectedEventId
  return (info) => {
    // On capture la référence à l'élément tout de suite : FullCalendar réutilise/mute
    // l'objet `info` en interne, donc lire `info.el` plus tard (au survol) renverrait
    // systématiquement le dernier élément monté plutôt que celui réellement survolé.
    const el = info.el;
    let $el = $(el);
    let extendedProps = info.event.extendedProps;

    if (selectedEventId && info.event.id == selectedEventId) {
      $el.addClass("rdv-shake");
    }

    if (extendedProps.jour_feries == true) {
      return
    }

    const start = Intl.DateTimeFormat("fr", { timeZone: 'Europe/Paris', hour: 'numeric', minute: 'numeric' }).format(info.event.start);
    const end = Intl.DateTimeFormat("fr", { timeZone: 'Europe/Paris', hour: 'numeric', minute: 'numeric' }).format(info.event.end);

    let title = ``;

    if (info.event.allDay) {
      title += `Toute la journée`;
    } else if (info.isStart && info.isEnd) {
      title += `${start} - ${end}`;
    } else if (info.isStart) {
      title += `À partir de ${start}`;
    } else if (info.isEnd) {
      title += `Jusqu'à ${end}`;
    } else {
      title += `Toute la journée`;
    }

    if (info.event.display == 'background') {
      if (extendedProps.organisationName) {
        title += `<br>${extendedProps.organisationName}`;
      }
      title += `<br><strong>${info.event.title}</strong>`;
      if (extendedProps.lieu) {
        title += `<br> <small>Lieu : ${extendedProps.lieu}</small>`;
      }
    } else {
      if (extendedProps.duration) {
        title += ` <small>(${extendedProps.duration} min)</small>`;
        title += ` <br>${extendedProps.motif}`;
      }

      title += `<br><strong>${info.event.title}</strong>`;

      if (extendedProps.organisationName) {
        title += `<br>${extendedProps.organisationName}`;
      }
      if (extendedProps.lieu) {
        title += `<br><strong>Lieu:</strong> ${extendedProps.lieu}`;
      }
      if (extendedProps.readableStatus) {
        title += `<br><strong>Statut:</strong> ${extendedProps.readableStatus}`;
      }
      if (extendedProps.unauthorizedRdvExplanation) {
        title += `<br>${extendedProps.unauthorizedRdvExplanation}`;
      }
    }

    $el.attr("aria-describedby", EVENT_TOOLTIP_ID);
    $el.on("mouseenter focus", () => showEventTooltip(el, title));
    $el.on("mouseleave focusout", hideEventTooltip);
  }
}

const setupRealtimeRefresh = (fullCalendarInstance, agentIds) => {

  const messageReceivedCallback = (message) => {
    const source = fullCalendarInstance.getEventSourceById(message.model);

    if (Array.isArray(message.refresh_periods) && message.refresh_periods.length > 0) {
      const beginningOfView = fullCalendarInstance.view.activeStart.toISOString();
      const endOfView = fullCalendarInstance.view.activeEnd.toISOString();
      const intersectsFunction = ([periodStart, periodEnd]) => (periodEnd > beginningOfView && periodStart < endOfView);
      if (message.refresh_periods.some(intersectsFunction)) {
        source.refetch();
      }
    } else {
      source.refetch();
    }
  };

  const connectCallback = ({ reconnected }) => {
    // `reconnected` nous indique que cette connexion fait suite à une
    // préalable déconnexion. C'est bien ce qui nous intéresse puisque
    // nous ne voulons pas recharger les events lors de la connexion initiale.
    if (reconnected) {
      fullCalendarInstance.refetchEvents();
    }
  };

  agentIds.forEach(agentId => {
    getConsumer().subscriptions.create({channel: "AgendaChannel", agent_id: agentId}, {
      received: messageReceivedCallback,
      connected: connectCallback,
    });
  });

  const refreshDisconnectedWarning = () => {
    const alertElement = document.querySelector("#js-agenda-disconnected-warning");
    const connexionIsStale = getConsumer().connection.monitor.connectionIsStale();
    alertElement.hidden = !connexionIsStale;
  };
  setInterval(refreshDisconnectedWarning, 500);
};

const setupAllDaySlotToggle = (fullCalendarInstance) => {
  const refreshAllDaySlot = () => {
    const { activeStart, activeEnd } = fullCalendarInstance.view;
    const hasAllDayEvents = fullCalendarInstance.getEvents().some(event =>
      event.allDay && event.start < activeEnd && (event.end || event.start) > activeStart
    );
    if (fullCalendarInstance.getOption("allDaySlot") !== hasAllDayEvents) {
      fullCalendarInstance.setOption("allDaySlot", hasAllDayEvents);
    }
  };

  fullCalendarInstance.on("eventsSet", refreshAllDaySlot);
  fullCalendarInstance.on("datesSet", refreshAllDaySlot);
};

const handleAjaxError = (error) => {
  if (window.ajaxErrorHandledAt) {
    const secondsSinceLast = (Date.now() - window.ajaxErrorHandledAt) / 1000;
    if (secondsSinceLast < 60) return
  }
  window.ajaxErrorHandledAt = Date.now()

  if(error instanceof JsonRequestError) {
    const status = error.response.status;
    if(status === 401 || status === 403) {
      // l'agent est déconnecté ou n'a pas / plus les droits requis.
      window.location.reload(); // Recharger la page déclenche normalement une redirection vers le login ou vers la page précédente avec un message d'erreur.
    }
    else if(error.response.ok) {
      // FullCalendar lève un JsonRequestError avec un statut 2xx (typiquement 200) quand le corps de la réponse n'est pas du JSON
      alert(`Le chargement du calendrier a échoué car le serveur a renvoyé une réponse inattendue.\nRechargez la page, et si ce problème persiste, contactez-nous à support@rdv-service-public.fr`);
    }
    else if(status === 500) {
      alert(`Le chargement du calendrier a échoué; un rapport d’erreur a été transmis à l’équipe.\nRechargez la page, et si ce problème persiste, contactez-nous à support@rdv-service-public.fr`);
    }
    else {
      alert(`Le chargement du calendrier a échoué avec une erreur ${status}\nRechargez la page, et si ce problème persiste, contactez-nous à support@rdv-service-public.fr`)
    }
  }
  else {
    // Quand l'utilisateur clique sur un lien vers une autre page pendant que les données FullCalendar
    // chargent, nous tombons dans ce cas (la requête est annulée et donc nous n'avons pas de réponse).
    // Nous ne voulons alors pas afficher de message d'alerte. Le setTimeout de 5 secondes sert donc à celà.
    setTimeout(() => {
      alert(`Le chargement du calendrier a échoué, probablement car votre connexion internet a été coupée.\nRechargez la page, et si ce problème persiste, contactez-nous à support@rdv-service-public.fr`);
    }, 5000);
  }
};

export const calendarTimeRange = ({ displayExtendedHours }) => {
  if (displayExtendedHours === "true") {
    return { slotMinTime: '00:00:00', slotMaxTime: '24:00:00', scrollTime: '07:00:00', height: 700 };
  }
  return { slotMinTime: '07:00:00', slotMaxTime: '20:00:00' };
};

export { classicTheme, buttonHintsButtons, defaultFullCalendarConfig, eventRenderer, setupRealtimeRefresh, setupAllDaySlotToggle, handleAjaxError }
