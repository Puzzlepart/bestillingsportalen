# Design: ryddigere gjestelister

Status: **godkjent 29.12.2026.** Gjelder webdelen Gjesteinvitasjon.

## Hensikt

Eieren skal raskt se hvem gjestene er, uten rotete kolonner og gjentatte e-postadresser. Hver side skal kunne velge hvilke kolonner som vises.

## Det vi bygger

- **Gjesten:** «Gjester med tilgang» og «Invitasjoner» viser personikon og navn på én linje. Mangler navnet, vises e-postadressen én gang. Lang tekst forkortes.
- **Personkort:** Navn, e-post og selskap når det finnes. Åpnes med mus, tastatur og trykk. Ingen nye tillatelser og ingen oppslag.
- **Størrelse:** Kolonnene deler plassen etter innhold, uten vannrett rullefelt. Når webdelen er smal, blir hver rad et kort.
- **Justering:** Første kolonne står på linje med overskriften. Tekst i tomme lister er venstrestilt.
- **Kolonnevalg:** Nye brytere for Selskap, Tilgang via, Invitert og Invitert av i «Gjester med tilgang», og for Invitert av og Sendt i «Invitasjoner». Alle unntatt Selskap er på som standard, også på sider som er lagret fra før.
- **Samarbeidsparter:** Parter vises med ikon og kortnavn, og parttypen i et verktøytips. Fjerningen bruker fortsatt hele gruppenavnet.
- **Like seksjoner:** «Invitasjoner» og «Gjester med tilgang» vises på samme måte. Overskriften åpner og lukker listen og viser antallet. Hjelpeteksten ligger bak et informasjonsikon, og merker viser det som krever oppmerksomhet. Listene er lukket fra start, men `displayMode` kan holde «Invitasjoner» åpen.
- **Samme tabell:** Begge bruker `list.module.scss`, og handlingene står på raden. Invitasjonene kan i tillegg søkes i, sorteres og oppdateres.
- **Fast innhold:** Gjest, Status og «Fjern» kan ikke skjules.

## Ikke med

- Microsofts profilkort og profilbilder.
- Ikon eller kort for den som inviterte.
- Valg av kolonnerekkefølge.
- «Fjernede gjester» beholder navnet som tekst.

## Tilnærminger

1. **Eget kort med Fluent Popover (valgt).** Bruker data listene alt har.
2. **Microsofts profilkort.** Har mer innhold, men viser lite om gjester, og krever en intern komponent.
3. **Bare ikon uten navn.** Forkastet: eieren kan ikke skille gjestene før de trykker «Fjern».

For statuslisten erstatter fleksible kolonner dem brukeren kunne dra i bredden. Faste bredder var årsaken til rullefeltet.
