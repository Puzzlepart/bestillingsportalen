# Etter møtet: utfylt mal og oppfølgings-e-post

Resultatet er 2 dokumenter: malen utfylt for kunden, og et utkast til oppfølgings-e-post. **Kilden** er notatene, referatet eller transkripsjonen fra møtet. Hvert svar i den utfylte malen kan spores til kilden.

## Steg

1. **Les kilden.** Brukeren limer den inn eller peker på en fil. Peker brukeren på et møte i Claude Meetings, hent det med Meetings-verktøyene. Les også agendaen fra før møtet hvis den finnes. Ferdig når hele kilden er lest.
2. **Kopier malen.** Ta alt under streken (`---`) i `Oppstartsmote-mal.md` som utgangspunkt, og fyll ut «Om møtet». «Dette vet vi fra før» får opplysningene fra agendaen og det kilden sier om dagens løsninger. Ferdig når kopien har like mange punkter som malen.
3. **Fyll ut hvert punkt.**
   - **Svar:** det kilden sier. Når svaret avgjør en verdi, skriv verdien slik den skal inn, for eksempel `managedPath`: `teams`. Vis til tidspunktet i transkripsjonen eller avsnittet i notatene. Ble punktet ikke tatt opp, skriv `Ikke tatt opp`.
   - **Eier hos kunden:** personen kilden sier skal gjøre eller avgjøre punktet. Nevner kilden ingen, men sier hvem som har rollen punktet nevner, er den personen eier. Ellers skriv `Ikke avklart`. For punkter med `Avklart` er eier den som tok avgjørelsen.
   - **Status:** en av de 4 verdiene malen definerer under **Status**. Kjenner kunden svaret, men noen må gjøre noe først, er status `Tiltak`, og tiltaket står i **Svar**. Utelukker et annet svar punktet, er status `Gjelder ikke`. Et eksempel er 2.9 når skjemaet etter 5.4 bare skal ligge på bestillingsområdet.

   Ferdig når hvert punkt har status, og hvert punkt med `Avklart` eller `Tiltak` har et svar fra kilden.
4. **Samle resten.** Det som ble tatt opp og ikke passer under et punkt, går under «Andre punkter fra møtet». Datoer som ble avtalt, går under «Avtalt videre».
5. **Lag listen over blokkerende punkter.** Ta med hvert punkt der **Blokkerer** er `Installasjonen` eller `Åpning` og status er `Åpen` eller `Tiltak`. Står det «hvis» i **Blokkerer**, ta med punktet når betingelsen er oppfylt eller ukjent. Fyll ut kolonnene slik:
   - **Hva mangler:** svaret eller tiltaket som gjenstår.
   - **Ledetid:** **Ledetid** fra malen, forkortet til én setning. Behold varigheten hvis malen oppgir en, for eksempel «opptil et døgn». La feltet stå tomt når malen ikke har ledetid.
   - **Frist:** datoen kilden nevner. Ellers datoen for installasjonen eller åpningen fra «Avtalt videre», etter verdien i **Blokkerer**. Er datoen ikke avtalt, skriv «før installasjonen» eller «før åpning».

   Punktene som blokkerer installasjonen, står først. De andre punktene med `Åpen` eller `Tiltak` går i tabellen «Andre åpne punkter». Ferdig når hvert punkt med `Åpen` eller `Tiltak` står i nøyaktig én av de to tabellene.
6. **Skriv utkast til oppfølgings-e-post** i formatet under. Ferdig når hvert punkt fra «Blokkerende punkter» står i e-posten med eier og frist.
7. **Kontroller.**
   - Den utfylte malen har like mange punkter som malen.
   - Hvert punkt med `Åpen` eller `Tiltak` står i nøyaktig én av tabellene i «Oppsummering».
   - Hvert punkt fra «Blokkerende punkter» står i e-posten.
   - Hvert svar har grunnlag i kilden.

   Ferdig når alle 4 kontrollene holder.

## Format for oppfølgings-e-posten

Samme form som `Overlevering-e-postmal.md`: sjekkliste og fullstendige GitHub-lenker. Utkastet går til brukeren. Brukeren sender det selv.

```markdown
**Emne:** Bestillingsportalen: oppsummering av oppstartsmøtet <dato>

Hei <navn>,

Takk for møtet <dato>. Her er det vi ble enige om, og det vi trenger fra dere før installasjonen <dato>.

**Dette er avklart**

- <beslutning, én per linje>

**Dette trenger vi før installasjonen**

- [ ] **<punkt> <kort tittel>:** <hva som mangler>. Eier: <navn>. Ledetid: <ledetid>. Frist: <frist>.

**Dette må være på plass før løsningen åpnes for brukerne**

- [ ] **<punkt> <kort tittel>:** <hva som mangler>. Eier: <navn>. Ledetid: <ledetid>. Frist: <frist>.

**Åpne spørsmål**

- <spørsmål>. Eier: <navn>.

De øvrige spørsmålene i malen påvirker ikke installasjonen, og vi avklarer dem etterpå.

**Videre**

- Installasjon: <dato>
- Testbestilling: <dato>
- Åpning for brukerne: <dato>

Installasjonsveiledningen beskriver forutsetningene i detalj: https://github.com/Puzzlepart/bestillingsportalen/blob/main/Deployment-guide.md#forutsetninger

Hilsen
<navn>
```

Regler for innholdet:

- **Ledetid** og **Frist** er de samme som i tabellen «Blokkerende punkter». Har punktet ingen ledetid, stryk «Ledetid:».
- Er eieren `Ikke avklart`, skriv «Eier: hvem?».
- **Åpne spørsmål** er punktene som ble tatt opp i møtet, ikke blokkerer og har status `Åpen` eller `Tiltak`. Ta også med åpne saker fra «Andre punkter fra møtet».
- Linjen om de øvrige spørsmålene står bare når punkter med **Blokkerer** `Nei` ikke ble tatt opp.
- Stryk avsnitt som blir tomme.
