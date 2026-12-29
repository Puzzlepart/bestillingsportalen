# Automatisert testplan: fjerne gjester

Planen automatiserer det meste av [den manuelle testplanen](2026-12-22-fjerne-gjester-testplan.md) og legger til tilfeller som prøver å lure eller forstyrre løsningen. **Status: Testene er skrevet, men ikke kjørt mot en tenant ennå.** Oppsettet står i [README-en til testsettet](../../../Tests/Integration/README.md#gjestetestene).

## Løsning

Vi utvider testsettet i `Tests/Integration` med et nytt nivå, `Guests`. Det bruker det testsettet alt har: tenantvakt, tilbakestilling av innstillinger, logg over det kjøringen laget, opprydding og rapport.

```powershell
./Tests/Integration/Invoke-BpIntegrationTests.ps1 -Tag Static, Guests
```

Testene legger elementer rett i `Guest Requests` og `Guest Removals`, slik webdelen gjør. De venter på Logic Appen og leser så fasiten fra SharePoint og Entra ID. De stoler aldri bare på statusen i listen.

Kjøringen skjer på en maskin der et menneske kan logge inn. Innlogging med flerfaktor kan ikke automatiseres.

## Kontoer

| Navn | Krav | Brukes til |
|--|--|--|
| Administrator | Eier Bestillingsportalen-området, har tilgang til ressursgruppen, og kan lese og gjenopprette brukere i Entra ID | Oppsett, fasit, opprydding |
| Eier 1 | Vanlig bruker, ikke administrator av områdene eller Bestillingsportalen | Eier område A og B |
| Eier 2 | Som Eier 1 | Eier bare område C |
| Gjest, ny | E-postadresse som ikke finnes i tenanten. `navn+bp1@…`, `navn+bp2@…` gir flere gjester med samme innboks | Alle tilfeller, også sletting |
| Gjest, fra før | Konto som finnes i tenanten før kjøringen, og som kan mistes | At kontoen **ikke** slettes |

En gjestekonto noen bruker i det daglige, skal aldri være med i kjøringen.

## Sperrer

1. Testene rører bare gjester med kjørings-ID-en i adressen, gjesten i `ExistingGuestAddress`, og områder kjøringen selv har laget.
2. Før slettingen sjekker testen om gjesten som fantes fra før, og gjesten i DEL-01, har annen tilgang enn den kjøringen ga. Har de det, hoppes tilfellet over.
3. Sletting av kontoer kjøres bare med `-AllowAccountDeletion`, og du må skrive `ja`.
4. Blir en konto slettet når den skulle bestå, blir den gjenopprettet, og resten av slettetilfellene kjøres ikke.
5. Innstillinger og Logic Apps settes tilbake også når en test feiler.
6. Tilfeller som påvirker andre brukere av installasjonen, har taggen `Disruptive` og kjøres til slutt.

## Tilfellene

### Invitasjon, med fjerning slått av

| ID | Tilfelle | Forventet |
|--|--|--|
| GUEST-INV-01 | Ny gjest til A med gruppe | `Invited`, riktig `GuestId`, i gruppen og i gjestegruppen |
| GUEST-INV-02 | Gjest som finnes fra før | `Invited`, tom `InviteRedeemUrl` |
| GUEST-INV-03 | Adresse med `+` | Som INV-01. Et nytt oppslag finner den samme kontoen |
| GUEST-INV-04 | Eier 1 inviterer til C | `Failed`, og gjesten får ikke tilgang |
| GUEST-INV-05 | Bestilleren endrer `GuestId` mens invitasjonen behandles | Riktig `GuestId` når den er ferdig |
| GUEST-INV-06 | Adresse i tenantens eget domene, som Entra ID avviser | `Failed` med årsaken. `GuestId` fra før beholdes, og ingen konto lages |
| GUEST-INV-07 | Bare fornavn er fylt ut | `Invited`. Fornavnet står på kontoen, resten er tomt |
| GUEST-ORD-01 | Bestilling av et område med to gyldige gjester og én som avvises | `Space Created`. De to er i gruppen, og `StatusReason` sier hvem som mangler og hvorfor |

### Fjerning

| ID | Tilfelle | Forventet |
|--|--|--|
| GUEST-REM-01 | Fra én av to grupper | Ute av den ene, fortsatt i den andre |
| GUEST-REM-02 | Fra området, med to grupper, direkte tilgang og en delt fil | Ute av alt på området. Kontoen består |
| GUEST-REM-03 | Gjest i A og C, fjernet fra A | Beholder C og gjestegruppen. Resultatet nevner ikke C ved navn |
| GUEST-REM-04 | Samme gjest, så fjernet fra C | Også ute av gjestegruppen |
| GUEST-REM-05 | Gjest bare lagt til i Microsoft 365-gruppen | Ute av gruppen |
| GUEST-REM-06 | Område uten Microsoft 365-gruppe | Som REM-02 |
| GUEST-REM-07 | Fjernet, så invitert på nytt | Får tilgangen tilbake |
| GUEST-REM-08 | Fjernet to ganger | Den andre feiler ikke og endrer ingenting |
| GUEST-REM-09 | Store bokstaver og skråstrek til slutt i `SiteUrl` | Samme resultat som uten |

### Sletting av konto

| ID | Tilfelle | Forventet |
|--|--|--|
| GUEST-DEL-01 | Eieren eier alle områdene, og Bestillingsportalen opprettet kontoen | Kontoen ligger blant slettede brukere |
| GUEST-DEL-02 | Gjesten har også tilgang til C | Ute av A. **Kontoen består** |
| GUEST-DEL-03 | Kontoen fantes fra før | **Kontoen består** |
| GUEST-DEL-04 | Gjesten når C bare gjennom Microsoft 365-gruppen til A | **Kontoen består** |
| GUEST-DEL-05 | Invitasjonen til C feilet etter at tilgangen var gitt | **Kontoen består** |
| GUEST-DEL-06 | Gjesten er med i en annen gruppe i Entra ID | **Kontoen består** |
| GUEST-DEL-07 | `EnableGuestAccountDeletion` er `false` | **Kontoen består** |
| GUEST-DEL-08 | Slettet konto gjenopprettes | Kontoen finnes. Tilgangen som følger med, noteres |

### Misbruk

Ingen skal miste tilgang i disse tilfellene.

| ID | Tilfelle | Forventet |
|--|--|--|
| GUEST-ABU-01 | Eier 2 fjerner en gjest fra A | `Failed` |
| GUEST-ABU-02 | Eier 1 fjerner en ansatt | `Failed` |
| GUEST-ABU-03 | Tittelen er én gjest, `GuestUserId` en annen | `Failed` |
| GUEST-ABU-04 | Fjerning er slått av | `Failed` |
| GUEST-ABU-05 | Eier 1 endrer og sletter en rad i loggen | Begge deler nektes |
| GUEST-ABU-06 | Eier 1 legger inn en rad med `Status = Removed` | Ingen jobb starter, og ingen mister tilgang |
| GUEST-ABU-07 | `SiteUrl` er Bestillingsportalen, en annen tenant eller en ugyldig adresse | `Failed` |
| GUEST-ABU-08 | Eier 1 forfalsker en gammel invitasjon for å få slettet en konto som fantes fra før | **Kontoen består** |
| GUEST-ABU-09 | Eier 1 inviterer til C og prøver å sette Eier 2 som `Author` | SharePoint beholder `Author`, og invitasjonen feiler |
| GUEST-ABU-10 | Eier 2 fjerner fra A og prøver å sette Eier 1 som `Author` | SharePoint beholder `Author`, og fjerningen feiler |
| GUEST-ABU-11 | Eier 1 fjerner en ukjent konto-ID med adressen til en annen gjest | `PartiallyRemoved`, og gjesten beholder tilgangen |

### Samtidighet og feil

| ID | Tilfelle | Forventet |
|--|--|--|
| GUEST-ERR-01 | Ny invitasjon mens fjerningen pågår | Gjestegruppen beholdes |
| GUEST-ERR-02 | To like fjerninger samtidig | Begge blir ferdige, og gjesten er ute |
| GUEST-ERR-03 | Fjerning fra A og C samtidig, av hver sin eier | Ute av begge. Gjestegruppen kan beholdes, men ikke fjernes for tidlig |
| GUEST-ERR-04 | `Get_guest_groups` feiler (`Disruptive`) | Riktig resultat, og `Catch` kjører ikke |
| GUEST-ERR-05 | E-posten i `ProcessGuestRequest` feiler (`Disruptive`) | `Failed`, men med riktig `GuestId` |

### Med et menneske ved tastaturet

Skriptet stopper, sier hva du skal gjøre, og spør om resultatet.

| ID | Tilfelle | Hvorfor ikke automatisk |
|--|--|--|
| GUEST-MAN-01 | Gjesten åpner området og to delte lenker før og etter fjerning. Den ene lenken er ikke åpnet før | Gjesten må logge inn selv |
| GUEST-MAN-02 | Webdelen: listen, dialogen med tre valg, historikken og bryteren per område | Må ses av et menneske |
| GUEST-MAN-03 | Webdelen som vanlig medlem | Listen skal ikke vises |

Installasjon og oppgradering (del 1 i den manuelle planen) kjøres med `deploy.ps1` før testene.

Disse kjøres bare med `-Attended`.

## Rekkefølge

1. **Første kjøring:** `-Tag Static, Guests -ExcludeTag Disruptive`. Invitasjon, misbruk, fjerning og samtidighet, uten sletting.
2. **`-Attended`**, fordi svaret i MAN-01 kan føre til endringer i koden.
3. **`-AllowAccountDeletion`**, når de første tilfellene består. Fanger en dynamisk gruppe alle gjester, hoppes DEL-01 og DEL-08 over.
4. **Uten `-ExcludeTag Disruptive`** til slutt, når ingen andre bruker installasjonen.

Hver kjøring lager nye områder og nye gjester, og tar med tilfellene uten tagg på nytt.

Feiler noe, skriver vi først en statisk test som viser feilen, når det er mulig. Så retter vi og kjører tilfellet på nytt.
