# Testplan i tenant: fjerne gjester

Planen dekker det de automatiske testene ikke kan svare på: om fjerningen virker i SharePoint, Azure og Entra ID. Del 1–4 og 6 må bestå før endringen slås sammen med `dev`. Del 5 må bestå før noen slår på sletting av kontoer.

**Bruk bare en testtenant.** Testene fjerner tilgang og sletter gjestekontoer.

Bakgrunn: [designet](../specs/2026-12-22-fjerne-gjester-design.md), [konfigurasjon](../../../Configuration-guide.md#merknad-fjerning-av-gjester) og [vilkårene for å slette en konto](../../../App-teknisk-referanse.md#når-kontoen-kan-slettes).

## Forbered testen

### Personer

| Navn i planen | Rolle |
|--|--|
| Eier 1 | Vanlig ansatt. Eier område A og B. Kan bestille i Bestillingsportalen. |
| Eier 2 | Vanlig ansatt. Eier bare område C. Kan bestille i Bestillingsportalen. |
| Administrator | Kan kjøre `deploy.ps1`, endre `Provisioning Request Settings`, se Logic Apps og gjenopprette brukere i Entra ID. |

Eier 1 og Eier 2 kan ikke være tjenestekontoen eller administrator av Bestillingsportalen. Da tester dere ikke det vanlige brukere møter.

### Områder

| Område | Oppsett |
|--|--|
| A | Område med Microsoft 365-gruppe og team. Webdelen Gjesteinvitasjon på en side. To egne SharePoint-grupper: `Test Les` og `Test Rediger`. |
| B | Kommunikasjonsområde uten Microsoft 365-gruppe. Webdelen på en side. |
| C | Som A, men med Eier 2 som eneste eier. |

Sett `guestEntraGroup` til en vanlig gruppe med tildelte medlemmer. Finnes det en dynamisk gruppe med alle gjester i testtenanten, blir ingen kontoer slettet. Ta den bort før del 5, eller bruk en annen tenant.

### Gjester

Bruk ekte e-postadresser utenfor tenanten som dere kan lese. Ikke inviter gjestene på forhånd, unntatt G1 og G5.

| Gjest | Bruk | Forberedelse |
|--|--|--|
| G1 | Delingslenker | Ikke medlem av gruppen til område A. Eier 1 deler to filer med «Personer du velger». G1 åpner lenken til fil 1, men ikke til fil 2. |
| G2 | Grupper og område | Ingen |
| G3 | To områder med hver sin eier | Ingen |
| G4 | Sletting av konto | Ingen |
| G5 | Fantes fra før | Administrator inviterer G5 direkte i Entra ID, minst en dag før testen. |
| G6 | Bare lagt til i Teams | Eier 1 legger G6 til i teamet til område A. G6 åpner ikke SharePoint-området ennå. |
| G7 | Sletting som blir avvist | Ingen |

## Slik fører dere resultatet

Skriv `OK`, `Feil` eller `Ikke testet` i kolonnen Resultat. Noter ved feil:

- tidspunkt og ID på elementet i `Guest Removals`
- teksten i `ResultMessage`
- kjøringen av `ProcessGuestRemoval` og utdata fra jobben `RemoveGuestFromSite`

Repoet er offentlig. Ikke legg tenantnavn, adresser, ID-er eller skjermbilder fra testen i PR-en.

En fjerning tar vanligvis noen minutter. Vent til raden i webdelen ikke lenger viser «Fjernes …».

## Del 1: Installasjon og oppgradering

Ta utgangspunkt i en tenant med forrige versjon.

| Nr. | Gjør dette | Forventet | Resultat |
|--|--|--|--|
| 1.1 | Kjør `./deploy.ps1 -Upgrade`. Svar `y` på spørsmålet om å anvende malen. | Ingen feil. Linjene `Logic App: ProcessGuestRemoval` og `Guest Removals: users add items but do not change them` er i orden. | |
| 1.2 | Kjør den samme kommandoen en gang til. | Ingen feil. Tillatelsene på `Guest Removals` er uendret. | |
| 1.3 | Kjør `Test-Installation.ps1`. | `ProcessGuestRemoval`, `RemoveGuestFromSite` og `SharePoint: Guest Removals permissions` står som `OK`. | |
| 1.4 | Se på de to innstillingene i `Provisioning Request Settings`. | `EnableGuestRemoval` og `EnableGuestAccountDeletion` er `false`. | |
| 1.5 | Åpne webdelen på område A som Eier 1. | Webdelen ser ut som før. «Gjester med tilgang» vises ikke. | |
| 1.6 | Åpne **Listeinnstillinger** > **Indekserte kolonner** på begge listene. | `Guest Requests`: `Title`, `Site URL` og `Guest Id`. `Guest Removals`: `Title`, `Guest User Id`, `Site URL` og `Removal Scope`. `Title` heter det samme som før. | |

## Del 2: Vanlig invitasjon virker som før

Endringen berører `ProcessGuestRequest` og `AddGuestToSite`. Test derfor invitasjon mens fjerning er slått av.

| Nr. | Gjør dette | Forventet | Resultat |
|--|--|--|--|
| 2.1 | Eier 1 inviterer G2 til område A med gruppen `Test Les`. Inviter så G2 en gang til med gruppen `Test Rediger`. | Begge får `Invited`. G2 får e-post, kan åpne området og er i begge gruppene. | |
| 2.2 | Se på det første elementet for G2 i `Guest Requests`. | `GuestId` er objekt-ID-en i Entra ID, og `InviteRedeemUrl` har en verdi. | |
| 2.3 | Eier 1 inviterer G5 til område A. | `Invited`. `InviteRedeemUrl` er tom, fordi kontoen fantes fra før. | |
| 2.4 | Eier 1 inviterer G3, G4 og G7 til område A. Vent til de er ferdige. Eier 1 inviterer så G4 til område B, og Eier 2 inviterer G3 og G7 til område C. | Alle får `Invited`. Alle gjestene er i den felles gjestegruppen. | |
| 2.5 | Eier 1 legger et element rett i `Guest Requests` for område C, som Eier 1 ikke eier. | `Failed` med årsaken i `ErrorMessage`. Elementet blir ikke stående som `Pending`. | |
| 2.6 | Endre adressen i `Send_guest_invitation_email` i Logic Appen `ProcessGuestRequest`, så e-posten feiler. Inviter en ny gjest til område A. Rett Logic Appen med `./deploy.ps1 -Upgrade`. | `Failed`, men `GuestId` er objekt-ID-en til gjesten, og gjesten har tilgang til området. | |

## Del 3: Delingslenker

Dette er den viktigste åpne prøven. Kjør den fra `Source/Diagnostics` etter `Connect-AzAccount` mot testtenanten.

| Nr. | Gjør dette | Forventet | Resultat |
|--|--|--|--|
| 3.1 | Kjør `Test-GuestRemoval.ps1` for G1 uten `Remove`. | Skriptet viser G1, gruppene for delingslenker (`SharingLinks.*`) og ingen advarsel om Microsoft 365-gruppen. | |
| 3.2 | Se på listen over gjester som mangler i brukerlisten. | G6 står i listen. | |
| 3.3 | Kjør skriptet for G1 med `Remove = $true`. | Etterpå står ikke G1 i brukerlisten. | |
| 3.4 | G1 åpner lenken til fil 1 i et privat nettleservindu. | G1 får ikke tilgang. | |
| 3.5 | G1 åpner lenken til fil 2, som ikke er åpnet før. | G1 får ikke tilgang. | |

```powershell
.\Invoke-DiagnosticRunbook.ps1 -ScriptPath .\Test-GuestRemoval.ps1 -Parameters @{
    SiteUrl = 'https://contoso.sharepoint.com/sites/omrade-a'
    GuestUpn = 'g1_fabrikam.com#EXT#@contoso.onmicrosoft.com' }
```

Legg til `Remove = $true` i `-Parameters` for 3.3.

**Virker en lenke fortsatt i 3.4 eller 3.5?** Stopp ikke testen, men noter hvilken lenke det gjelder. Ta så stilling til om runbooken må slette lenkene, eller om advarselen i dialogen er nok.

## Del 4: Fjern fra gruppe og område

Administrator setter `EnableGuestRemoval` til `true` og lar `EnableGuestAccountDeletion` være `false`. Last siden på nytt.

| Nr. | Gjør dette | Forventet | Resultat |
|--|--|--|--|
| 4.1 | Åpne webdelen på område A som Eier 1. | «Gjester med tilgang» viser gjestene med «Invitert» og «Invitert av». Valget **Fra hele virksomheten** finnes ikke. | |
| 4.2 | Åpne den samme siden som et vanlig medlem av område A. | Listen vises ikke. | |
| 4.3 | Fjern G2 fra gruppen `Test Les`. | «Fjernet». G2 er ute av `Test Les`, men fortsatt i `Test Rediger`. Resultatet nevner tilgangen som er igjen. | |
| 4.4 | Del en fil direkte med G2, og fjern G2 med **Fra hele området**. | «Fjernet». G2 er ute av alle grupper, brukerlisten og den felles gjestegruppen. Kontoen finnes fortsatt. | |
| 4.5 | G2 åpner området og filen i et privat nettleservindu. | Ingen tilgang. | |
| 4.6 | Inviter G2 til område A på nytt. | G2 får tilgang igjen og vises i listen. | |
| 4.7 | Eier 1 fjerner G3 fra hele område A. | «Fjernet». G3 har fortsatt tilgang til område C og er fortsatt i den felles gjestegruppen. Resultatet sier hvorfor, uten å nevne navnet på område C. | |
| 4.8 | Eier 2 fjerner G3 fra hele område C. | «Fjernet». G3 er også ute av den felles gjestegruppen. | |
| 4.9 | La G6 åpne område A. Last siden på nytt, og fjern G6 fra hele området. | G6 vises først når G6 har åpnet området. Etterpå er G6 ute av teamet. | |
| 4.10 | Åpne **Fjernede gjester**. | Alle fjerningene på området vises med hvem, når og resultat. | |
| 4.11 | Slå av «Vis gjester med tilgang» i webdelens egenskaper på område A. | Listen forsvinner på område A, men vises fortsatt på område B. Slå den på igjen etterpå. | |

## Del 5: Slett kontoen

Administrator setter også `EnableGuestAccountDeletion` til `true`. Kontroller hver konto i Entra ID etter fjerningen.

| Nr. | Gjør dette | Forventet | Resultat |
|--|--|--|--|
| 5.1 | Eier 1 åpner **Fjern** på G7 på område A, og velger **Fra hele virksomheten**. | Dialogen krever at du krysser av for «Jeg forstår at kontoen slettes». | |
| 5.2 | Fullfør fjerningen av G7. G7 har fortsatt tilgang til område C, som Eier 1 ikke eier. | «Delvis fjernet» med «Kontakt administrator.». G7 er ute av område A, men beholder område C. **Kontoen finnes fortsatt.** | |
| 5.3 | Eier 1 fjerner G5 fra hele virksomheten. | «Delvis fjernet». **Kontoen finnes fortsatt**, fordi Bestillingsportalen ikke opprettet den. | |
| 5.4 | Eier 1 åpner dialogen for G4 på område A og velger **Fra hele virksomheten**. | Dialogen viser område B. | |
| 5.5 | Fullfør fjerningen av G4. | «Fjernet». G4 er ute av A og B. Kontoen ligger under slettede brukere i Entra ID. Listen på område B viser ikke G4 lenger. | |
| 5.6 | Administrator gjenoppretter G4 i Entra ID. | Kontoen finnes igjen. Noter hvilken tilgang som følger med. | |

## Del 6: Misbruk blir avvist

Logg inn som en vanlig bestiller, ikke som administrator. Legg elementene rett i listen `Guest Removals`, slik en bruker kan gjøre utenom webdelen:

```powershell
Connect-PnPOnline -Url 'https://contoso.sharepoint.com/sites/bestillingsportalen' -Interactive -ClientId '<ClientId>'
Add-PnPListItem -List 'Guest Removals' -Values @{
    Title = 'g2@fabrikam.com'; GuestUserId = '<objekt-ID til G2>'
    SiteUrl = 'https://contoso.sharepoint.com/sites/omrade-a'; RemovalScope = 'Site' }
```

G2 må ha tilgang til område A, se 4.6. I 6.1–6.4 skal elementet få status `Failed`, og ingen skal miste tilgang.

| Nr. | Gjør dette | Forventet | Resultat |
|--|--|--|--|
| 6.1 | Eier 2 ber om å fjerne G2 fra område A. | `ResultMessage` har `Only owners of the site can remove guests from it`. | |
| 6.2 | Eier 1 ber om å fjerne en intern medarbeider fra område A. | `ResultMessage` har `is not a guest`. | |
| 6.3 | Eier 1 bruker adressen til G2 i `Title`, men ID-en til G7 i `GuestUserId`. | `ResultMessage` har `does not match the guest account`. | |
| 6.4 | Sett `EnableGuestRemoval` til `false`. Eier 1 ber om å fjerne G2 fra område A. | `ResultMessage` har `Guest removal is not turned on`. Webdelen viser ikke listen. Sett verdien tilbake til `true`. | |
| 6.5 | Eier 1 prøver å endre og slette et eget element i `Guest Removals`. | Begge deler blir nektet. | |
| 6.6 | Eier 2 legger inn et element for område A med `Status = 'Removed'`. Eier 1 åpner **Fjernede gjester** på område A. | Elementet vises ikke i historikken. | |

## Del 7: Feil og samtidighet

| Nr. | Gjør dette | Forventet | Resultat |
|--|--|--|--|
| 7.1 | Endre adressen i handlingen `Get_guest_groups` i Logic Appen `ProcessGuestRemoval`, så oppslaget feiler. Fjern G2 fra gruppen `Test Les` eller fra hele området. | Kjøringen ender som `Succeeded`, og `Catch` kjører ikke. Fjerningen får riktig resultat. | |
| 7.2 | Rett Logic Appen med `./deploy.ps1 -Upgrade`. | Den opprinnelige adressen er tilbake. | |
| 7.3 | Inviter G2 til område A. Be om fjerning fra hele området mens invitasjonen er `Pending`. | Resultatet sier at en invitasjon er under behandling, eller at gjesten har fått en ny invitasjon. G2 er fortsatt i den felles gjestegruppen. | |
| 7.4 | Stopp Logic Appen `ProcessGuestRemoval`. Fjern en gjest, og vent en time. | Webdelen viser «Fjerningen mislyktes» og **Prøv igjen**. Start Logic Appen igjen. Den kan da behandle det gamle elementet, så bruk en gjest dere er ferdige med. | |

7.1 avgjør den åpne tråden i PR-en om feil i gruppeoppslaget.

## Når er testen godkjent?

| Resultat | Følge |
|--|--|
| En konto blir slettet i 5.2 eller 5.3 | Stopp. Gjenopprett kontoen. Endringen kan ikke slås sammen. |
| Noen mister tilgang i 6.1–6.4 | Stopp. Endringen kan ikke slås sammen. |
| Feil i del 1 eller 2 | Må rettes først. Dette rammer alle som oppgraderer, også uten fjerning. |
| Feil i del 4 eller 6 | Må rettes før sammenslåing. |
| En delingslenke virker i del 3 | Krever en beslutning, se del 3. |
| Annen feil i del 5 | Må rettes før noen slår på `EnableGuestAccountDeletion`. |
| Feil i del 7 | Vurder hver feil for seg. |

## Rydd opp og meld resultatet

1. Sett begge innstillingene tilbake til `false`.
2. Slett testgjestene i Entra ID og de tre områdene.
3. Skriv svarene fra del 3 i designet, under «Må prøves i en tenant før bygging».
4. Bekreftet del 3 at lenkene stopper, rett forbeholdet i dokumentasjonen og i dialogen.
5. Kryss av i sjekklisten i PR-en, og gjør den klar for review.
