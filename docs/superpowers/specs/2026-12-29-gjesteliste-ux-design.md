# Design: ryddigere gjestelister

Status: **godkjent 29.12.2026.** Gjelder webdelen Gjesteinvitasjon.

## Hensikt

Eieren skal raskt se hvem gjestene er, uten rotete kolonner og gjentatte e-postadresser. Hver side skal kunne velge hvilke kolonner som vises.

## Det vi bygger

- **Gjesten:** «Gjester med tilgang» og Invitasjonsstatus viser personikon og navn på én linje. Mangler navnet, vises e-postadressen én gang. Lang tekst forkortes.
- **Personkort:** Navn, e-post og selskap når det finnes. Åpnes med mus, tastatur og trykk. Ingen nye tillatelser og ingen oppslag.
- **Størrelse:** Kolonnene deler plassen etter innhold, uten vannrett rullefelt. Når webdelen eller dialogen er smal, blir hver rad et kort.
- **Justering:** Første kolonne står på linje med overskriften. Tekst i tomme lister er venstrestilt.
- **Kolonnevalg:** Nye brytere for Selskap, Tilgang via, Invitert og Invitert av i «Gjester med tilgang», og for Forespurt av og Sendt i Invitasjonsstatus. Alle unntatt Selskap er på som standard, også på sider som er lagret fra før.
- **Samarbeidsparter:** Parter vises med ikon og kortnavn, og parttypen i et verktøytips. Fjerningen bruker fortsatt hele gruppenavnet.
- **Toppen:** Statusknappen og tellerne står på samme linje som «Inviter gjester» i kompakt visning. Hjelpeteksten til «Gjester med tilgang» ligger bak et informasjonsikon.
- **Åpne og lukke:** «Gjester med tilgang» er lukket fra start. Overskriften er knappen, og den viser antall gjester. Et rødt merke viser antall mislykkede fjerninger.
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
