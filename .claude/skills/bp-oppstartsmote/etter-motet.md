# Etter møtet: utfylt mal og oppfølgings-e-post

Resultatet er 2 dokumenter: malen utfylt for kunden, og et utkast til oppfølgings-e-post. **Kilden** er notatene, referatet eller transkripsjonen fra møtet. Hvert svar i den utfylte malen kan spores til kilden.

## Steg

1. **Les kilden.** Brukeren limer den inn, peker på en fil eller på et møte i Claude Meetings. Bruk Meetings-verktøyene hvis de finnes. Les også agendaen fra før møtet hvis den finnes. Ferdig når hele kilden er lest.
2. **Kopier malen.** Ta alt under streken (`---`) i `Oppstartsmote-mal.md` som utgangspunkt, og fyll ut «Om møtet». Ferdig når kopien har like mange punkter som malen.
3. **Fyll ut hvert punkt.**
   - **Svar:** det kilden sier, kort. Når svaret avgjør en verdi, skriv verdien slik den skal inn, for eksempel `managedPath`: `teams`. Vis til tidspunktet i transkripsjonen eller avsnittet i notatene.
   - **Eier hos kunden:** navn eller rolle fra kilden. Står ingen eier i kilden, skriv `Ikke avklart`.
   - **Status:**
     - `Avklart`: kilden gir et svar som kan brukes i installasjonen.
     - `Åpen`: svaret mangler, er usikkert, eller noen skal komme tilbake med det.
     - `Gjelder ikke`: kilden sier at punktet er uaktuelt. Skriv grunnen i **Svar**.

   Ferdig når hvert punkt har status, og hvert punkt med `Avklart` har et svar fra kilden.
4. **Samle resten.** Det som ble tatt opp og ikke passer under et punkt, går under «Andre punkter fra møtet». Datoer som ble avtalt, går under «Avtalt videre».
5. **Lag listen over blokkerende punkter.** Ta med hvert punkt der **Blokkerer** er `Installasjonen` eller `Åpning` og status er `Åpen`. Skriv hva som mangler, eier, ledetiden fra malen og fristen hvis den ble nevnt. Punktene som blokkerer installasjonen, står først. Øvrige punkter med `Åpen` går i tabellen «Andre åpne punkter». Ferdig når hvert punkt med `Åpen` står i én av de to tabellene.
6. **Skriv utkast til oppfølgings-e-post** i formatet under. Ferdig når hvert blokkerende punkt står i e-posten med eier og ledetid.
7. **Kontroller.**
   - Den utfylte malen har like mange punkter som malen.
   - Hvert punkt med `Åpen` står i en av tabellene i «Oppsummering».
   - Hvert blokkerende punkt med `Åpen` står i e-posten.
   - Hvert svar har grunnlag i kilden.

   Ferdig når alle 4 kontrollene holder.

## Format for oppfølgings-e-posten

Samme form som `Overlevering-e-postmal.md`: kort, med sjekkliste og fullstendige GitHub-lenker. Utkastet går til brukeren. Brukeren sender det selv.

```markdown
**Emne:** Bestillingsportalen: oppsummering av oppstartsmøtet <dato>

Hei <navn>,

Takk for møtet <dato>. Her er det vi ble enige om, og det vi trenger fra dere før installasjonen <dato>.

**Dette er avklart**

- <beslutning, én per linje>

**Dette trenger vi før installasjonen**

- [ ] **<punkt> <kort tittel>:** <hva som mangler>. Eier: <navn>. Ledetid: <ledetid>. Frist: <dato>.

**Dette må være på plass før løsningen åpnes for brukerne**

- [ ] **<punkt> <kort tittel>:** <hva som mangler>. Eier: <navn>.

**Åpne spørsmål**

- <spørsmål>. Eier: <navn>.

**Videre**

- Installasjon: <dato>
- Testbestilling: <dato>
- Åpning for brukerne: <dato>

Installasjonsveiledningen beskriver forutsetningene i detalj: https://github.com/Puzzlepart/bestillingsportalen/blob/main/Deployment-guide.md#forutsetninger

Hilsen
<navn>
```

Stryk avsnitt som blir tomme. Ledetidene i e-posten er de som står i malen.
