# Godkjenningsflyt

Bestillingsportalen godkjenner bestillinger med Azure Logic Appen **`ProcessApprovalRequest`**. Den deployes av `deploy.ps1` sammen med de øvrige Logic Appene. Fra versjon 1.2.0 erstatter den Power Automate-flyten `Provisioning Request Approval`, som ble brukt i tidligere versjoner. Se [Upgrade.md](/Upgrade.md#oppgradere-til-120-godkjenningsflyten-erstattes) for migrering.

> [!IMPORTANT]
> Logic Appen er bygd på nytt fra standardflyten. Har dere tilpasset Power Automate-flyten selv, er ingen av tilpasningene med i Logic Appen. Se [Upgrade.md](/Upgrade.md#oppgradere-til-120-godkjenningsflyten-erstattes) før dere oppgraderer.

Godkjenningen kan konfigureres på tre måter:

- **Godkjennings-e-post**: En e-post med Approve/Reject-knapper sendes til godkjenner(ne) via Office 365 Outlook-connectoren.
- **Teams adaptivt kort**: Et adaptivt kort postes i en Teams-kanal.
- **Av**: Med `EnableAutoApproval` godkjennes alle bestillinger automatisk og går rett til provisjonering. Se [Slå av godkjenningen](#slå-av-godkjenningen).

Logic Appen kjører når statusen på en bestilling i **`Provisioning Requests`**-listen endres til **`Submitted`**, det vil si når brukeren sender inn bestillingen i webdelen eller Teams-appen.

Når du installerer løsningen, sørg for å følge «Steg 1: Konfigurere godkjenningsprosess» i [Konfigurasjonsveiledningen](/Configuration-guide.md) for å sette opp godkjenning. Hvis du vil endre godkjenningsmetoden, for eksempel bytte fra godkjennings-e-post til Teams adaptive cards, følger du samme steg i veiledningen.

## Påminnelser om godkjenning

Hvis godkjenningsprosessen er konfigurert til å bruke godkjennings-e-post, kan påminnelses-e-poster sendes til godkjenner(ne). Disse konfigureres i `Provisioning Request Settings`-listen.

![Approval reminder settings screenshot](/Images/ApprovalReminderSettings.png)

Rediger listeelementene og endre verdien etter behov:

- **`EnableApprovalReminderEmails`** – Aktiver eller deaktiver påminnelses-e-poster til godkjennerne (`true`/`false`).
- **`ApprovalReminderInterval`** – Intervall (i dager) mellom hver påminnelses-e-post til godkjennerne. Påminnelsene sendes til noen svarer.
- **`DisableApprovalNotifications`** – *Utgått.* Innstillingen styrte de innebygde varslene fra Power Automate Approvals og har ingen effekt i Logic Appen. Den beholdes i listen for bakoverkompatibilitet.

## Varsel når området er opprettet

Når `ProcessProvisionRequest` har opprettet og konfigurert området, sender den et «Område opprettet»-varsel som Teams-kort (`Post_space_created_adaptive_card`) og e-post (`Send_space_created_email`). Mottakeren er den bestillingen ble registrert på vegne av (`RequestedBy`), ellers bestilleren (`Author`). Se [Teams-kortene](#teams-kortene).

- **`NotifyApproverOnSpaceCreated`** – Når `true`, sendes samme kort og e-post også til godkjenneren av bestillingen (`Approver`). Nyttig når godkjenneren skal sette opp området etterpå, for eksempel med Prosjektportalens oppsettveiviser. Varselet hoppes over når godkjenneren er den samme som bestilleren, og når bestillingen ble automatisk godkjent og derfor ikke har noen godkjenner. Standardverdien er `false`.

## Klassifisering i godkjenningen

Har bestilleren valgt en klasse, vises den på godkjenningskortet i Teams og i godkjennings-e-posten, og i e-posten til bestilleren om at bestillingen er sendt til godkjenning. Klassen vises ikke når bestillingen ikke har noen klasse.

- **`HideSiteClassifications`** – Når `true`, skjules klassen i alle tre. Standardverdien er `false`.

Se [Klassifisering i bestillingsskjemaet](./Configuration-guide.md#merknad-klassifisering-i-bestillingsskjemaet).

## Prosess

På et overordnet nivå fungerer `ProcessApprovalRequest` slik:

1. Henter innstillinger fra `Provisioning Request Settings`-listen, og godkjennere fra `Business Units`-listen hvis forretningsenheter er aktivert.
2. Godkjenner bestillingen automatisk og stopper hvis `EnableAutoApproval` er på.
3. Sender en bekreftelses-e-post til bestilleren og oppdaterer statusen på bestillingen til `Pending Approval`, eller godkjenner automatisk når `EnablePublicSpaceApprovalOnly` gjelder.
4. Sender enten en godkjennings-e-post med Approve/Reject-knapper til godkjenner(ne) ELLER poster et Teams adaptive card i den konfigurerte kanalen. Kan godkjenningen ikke sendes, får bestillingen status `Not Submitted` med årsaken i `Comments`. Se [Når godkjenningen ikke kan sendes](#når-godkjenningen-ikke-kan-sendes).
5. Venter på svar i inntil 60 dager og sender påminnelses-e-poster til godkjenner(ne) etter påminnelsesinnstillingene. Kommer det ikke svar innen fristen, setter `Handle_approval_timeout` eller `Handle_card_timeout` statusen tilbake til `Submitted`, og en ny godkjenningsrunde starter. Ingen annen handling endrer statusen da.
6. Når en godkjenner har svart: skriver den som svarte i `Approver`-kolonnen, og oppdaterer deretter statusen til `Approved` eller `Rejected`, med godkjenner og svardato i `Comments`.
7. Sender e-post og adaptive card i Teams til bestilleren for å varsle om utfallet.

Bestillinger som blir `Approved` trigger provisjonering.

Avviste bestillinger kan redigeres av brukere i webdel eller Teams app og sendes inn på nytt.

Du kan redigere Logic Appen i Azure-portalen, men endringene overskrives neste gang `deploy.ps1` kjøres, både full installasjon og `-Upgrade`. Varige tilpasninger gjøres i `Source/ARMTemplates/LogicApps/processapprovalrequest.json`.

### Forskjeller mellom de to metodene

- **Godkjennings-e-post**: Godkjenneren svarer med Approve/Reject-knappene direkte i e-posten (actionable message i Outlook). Når flere godkjennere er konfigurert, avgjør første svar utfallet. E-posten har ikke kommentarfelt. Trenger dere begrunnelse fra godkjenneren, bruk Teams-metoden. Hvem som svarte registreres i `Approver`-kolonnen når svaret kommer via knappene i e-posten. Svar via reservelenken, som blant annet mottakere utenfor tenanten får, registreres uten identitet.
- **Teams adaptivt kort**: Kortet postes i den konfigurerte kanalen, og alle med tilgang til kanalen kan svare. Godkjenneren kan legge inn en kommentar ved godkjenning og må skrive en begrunnelse ved avvisning. Navnet på den som svarte registreres i `Comments` og `Approver`-kolonnen. Private kanaler støttes ikke av Teams-connectoren. Se [Teams-kortene](#teams-kortene).

## Når godkjenningen ikke kan sendes

Kan godkjennings-e-posten eller Teams-kortet ikke sendes, setter `ProcessApprovalRequest` bestillingen til `Not Submitted`. Årsaken står i `Comments`, og kjøringen ender som `Failed` i kjørehistorikken. Bestillingen er ikke avvist, og ingen godkjenner har sett den.

Vanlige årsaker:

- `ApproverEmail` er tom, og bestillingen har ingen forretningsenhet med godkjennere. Outlook-connectoren avviser da e-posten med «Parameter 'To' cannot be null or empty».
- `PostToTeams` er `true`, men `TeamsTeamID` eller `TeamsChannelID` er tom. Godkjenningen går da som e-post, og e-posten trenger en mottaker.
- Teams-kortet kan ikke postes, for eksempel fordi kanalen er privat eller tjenestekontoen ikke er medlem av teamet.
- API-tilkoblingen til Outlook eller Teams er ikke autorisert. Se `Authorize-ApiConnections.ps1`.

`Handle_approval_send_error` (e-post) og `Handle_card_send_error` (Teams) gjør dette:

1. Setter status `Not Submitted` og skriver årsaken i `Comments`, for eksempel: «Godkjenningen kunne ikke sendes: ingen mottaker. ApproverEmail er tom, og bestillingen har ingen forretningsenhet med godkjennere. Sjekk ApproverEmail, PostToTeams, TeamsTeamID og TeamsChannelID i Provisioning Request Settings og godkjennerne i Business Units. Sett Status til Submitted når feilen er rettet, så starter godkjenningen på nytt.»
2. Sender bestilleren en e-post om at forespørselen ikke ble sendt til godkjenning, med årsaken nederst.
3. Avslutter kjøringen med status `Failed` og feilkoden `ApprovalNotSent`. Den feilede handlingen, `Send_approval_email` eller `Post_approval_adaptive_card`, viser feilen fra connectoren.

Statusen blir `Not Submitted` fordi utløseren starter `ProcessApprovalRequest` hver gang en bestilling med status `Submitted` endres. Med `Submitted` ville en ny kjøring startet innen ett minutt og feilet på samme måte, i en løkke. `Not Submitted` starter ingen Logic App.

Slik sender du bestillingen til godkjenning på nytt:

1. Les årsaken i `Comments` på bestillingen.
2. Rett innstillingen i `Provisioning Request Settings`, eller legg til godkjennere i `Business Units`-listen.
3. Kjør `Test-Installation.ps1`, og kontroller at punktet `SharePoint: approver` er `OK`.
4. Sett `Status` på bestillingen til `Submitted`.

`ProcessApprovalRequest` starter innen ett minutt og sender godkjenningen. Bestilleren kan også slette bestillingen i webdelen og bestille på nytt.

## Slå av godkjenningen

Sett **`EnableAutoApproval`** til `true` i `Provisioning Request Settings` for å slå av godkjenningen. Da godkjennes alle bestillinger automatisk:

- Webdelen og Teams-appen oppretter bestillingen med status `Approved`, så den går rett til provisjonering.
- Kommer en bestilling inn som `Submitted` på en annen måte, for eksempel lagt rett i listen, godkjenner `ProcessApprovalRequest` den automatisk. Bestilleren får ikke e-posten om at bestillingen er sendt til godkjenning, og `Comments` får teksten «Auto approved - approval is turned off (EnableAutoApproval).».

Alt annet enn tom verdi og `false` slår innstillingen på, både i webdelen og i Logic Appen. Automatisk godkjente bestillinger har ingen godkjenner, så `NotifyApproverOnSpaceCreated` har ingen effekt for dem.

## Godkjenning kun av `Public`-områder

Bestillingsportalen kan konfigureres til kun å kreve godkjenning for `Public`-områder. Hvis konfigurert, vil bestillinger satt til `Private` automatisk godkjennes av godkjenningsprosessen.

En innstilling i `Provisioning Request Settings` aktiverer/deaktiverer funksjonaliteten.

Oppdater verdien på innstillingen **`EnablePublicSpaceApprovalOnly`** til `true` eller `false`.

Dette er designet for organisasjoner der `Private`-områder anses å ha lavere risiko enn `Public`-områder.

**Merk: Dette alternativet er kanskje ikke tilgjengelig i den installerte versjonen av Bestillingsportalen.** Kjør en [oppgradering](Upgrade.md) (eller re-appliser PnP-malen) — manglende standardinnstillinger, inkludert **`EnablePublicSpaceApprovalOnly`**, opprettes da automatisk med standardverdi uten at eksisterende innstillinger endres. Aktiver eller deaktiver deretter funksjonaliteten ved å sette `Value` på elementet til `true` eller `false` i `Provisioning Request Settings`-listen.

## Teams-kortene

Bestillingsportalen poster fem kort i Teams. Alle postes av Flow bot med Teams-tilkoblingen i Logic Appene.

| Kort | Steg i Logic Appen | Mottaker | Eksempel i `Source/AdaptiveCards/` |
| --- | --- | --- | --- |
| Ny områdeforespørsel | `Post_approval_adaptive_card` i `ProcessApprovalRequest` | Kanalen for godkjenning | `approval-request.json` |
| Forespørselen er godkjent | Variabelen `ApprovedCard` i `ProcessApprovalRequest` | Bestilleren | `approval-approved.json` |
| Forespørselen er avvist | Variabelen `RejectedCard` i `ProcessApprovalRequest` | Bestilleren | `approval-rejected.json` |
| Området finnes allerede | `Post_space_exists_adaptive_card_to_user` i `ProcessProvisionRequest` | Bestilleren | `space-exists.json` |
| Området er opprettet | `Post_space_created_adaptive_card` og `Post_space_created_adaptive_card_to_approver` i `ProcessProvisionRequest` | Bestilleren, og godkjenneren med `NotifyApproverOnSpaceCreated` | `space-created.json` (uten ekstern deling) og `space-created-teamify.json` (med) |

Skjermbildene er fra [Adaptive Cards Designer](https://adaptivecards.microsoft.com/designer), med lyst tema til venstre og mørkt til høyre.

![Teams-kortet for ny områdeforespørsel i lyst og mørkt tema](/Images/TeamsCard-ApprovalRequest.png)

![Avvisning uten begrunnelse stoppes av kortet](/Images/TeamsCard-ApprovalRequest-Reject.png)

![Svarkortet når forespørselen er godkjent](/Images/TeamsCard-Approved.png)

![Svarkortet når forespørselen er avvist](/Images/TeamsCard-Rejected.png)

![Kortet når området finnes allerede](/Images/TeamsCard-SpaceExists.png)

![Kortet når området er opprettet, her et SharePoint-område som også har fått et team](/Images/TeamsCard-SpaceCreated.png)

### Oppbygging

Alle kortene er bygd på samme måte:

- **Topptekst:** Et lite ikon og «Bestillingsportalen» i liten, dempet tekst. Under står tittelen. Et ikon foran tittelen viser utfallet: godkjent, avvist, finnes allerede eller opprettet.
- **Området:** Navnet på området, og merkelapper for type og synlighet.
- **Detaljer:** Korte felt står i en faktaliste. Lange felt, som Beskrivelse og Begrunnelse, står som egen tekst som brytes. Godkjenningskortet viser også om bestilleren ber om ekstern deling, og begrunnelsen for det. Har bestillingen en klasse, står den i faktalisten etter Konfidensielle data, se [Klassifisering i godkjenningen](#klassifisering-i-godkjenningen). «Området er opprettet» viser hvilken ekstern deling området har fått, se [Ekstern deling](#ekstern-deling).
- **Handlinger:** Godkjenningskortet har «Vis forespørselen» og «Chat med bestilleren» under detaljene, og «Godkjenn» og «Avvis» nederst. Svarkortene og «Området finnes allerede» lenker til forespørselen. «Området er opprettet» lenker til området, og til teamet når et SharePoint-område også har fått et team.

Kortene bruker bare fargene Teams definerer selv, som `accent`, `good`, `warning` og `attention`. Teams tilpasser dem til lyst, mørkt og høykontrast-tema. Kortene har ingen faste farger, bakgrunnsbilder eller innebygde bilder. Innstillingene `EmailAccentColor` og `LogoPath` brukes bare i e-postene. Et kort kan ikke gi tekst en vilkårlig farge, og bilder i et kort må ha en adresse Teams kan hente.

All tekst brytes, ingenting kuttes. Ikonene står alltid ved siden av en tekst som sier det samme, så ingenting formidles bare med ikon eller farge. Elementet `Icon` har ikke egen alternativ tekst. Tittelen er merket som overskrift (`style: heading`), og hvert kort har en `speak`-tekst for skjermlesere.

### Ekstern deling

Godkjenningskortet viser «Ber om ekstern deling: Ja» eller «Nei». Det er svaret bestilleren ga i bestillingen (`ExternalSharingRequired`). Området finnes ikke ennå når kortet postes, så kortet kan ikke vise den faktiske innstillingen. Når svaret er Ja, viser kortet også bestillerens begrunnelse (`ExternalSharingJustification`).

«Området er opprettet» viser «Ekstern deling» med nivået `ConfigureSpace` setter i steget `SetExternalSharing`. Nivået kommer fra innstillingen `DefaultExternalSharingSetting` i `Provisioning Request Settings`:

| Ber om ekstern deling | `DefaultExternalSharingSetting` | Kortet viser |
| --- | --- | --- |
| Ja | `Anyone` | Alle, også lenker uten pålogging |
| Ja | `NewExistingGuests` | Nye og eksisterende gjester |
| Ja | `ExistingGuests` | Bare eksisterende gjester |
| Ja | Tom eller annen verdi | Bedt om, følger organisasjonens standard |
| Nei | Alle verdier | Ikke bedt om |

Når bestilleren ikke har bedt om ekstern deling, eller innstillingen er tom, endrer ikke `ConfigureSpace` delingen. Området følger da standarden i tenanten, som kan tillate ekstern deling. Derfor står det «Ikke bedt om» og ikke «Av».

Kortet viser innstillingen som skal settes. Det leser ikke delingen fra området etterpå. Er delingen strengere i tenanten enn i innstillingen, eller har steget `SetExternalSharing` feilet, kan området ha en annen deling enn kortet viser.

### Dato og tid

«Sendt inn» vises i norsk format og norsk tid, for eksempel `10.12.2026 11:52`. Uttrykket er `convertFromUtc(triggerBody()?['Created'], 'W. Europe Standard Time', 'dd.MM.yyyy HH:mm')`, som også tar hensyn til sommertid. Innstillingen `DefaultTimeZone` brukes ikke, av to grunner. `ProcessApprovalRequest` leser den ikke, og verdien er et tidssonenummer fra SharePoint, som `convertFromUtc` ikke forstår. En organisasjon i en annen tidssone kan bytte navnet på tidssonen i uttrykket i `Post_approval_adaptive_card`.

### Svar fra godkjenningskortet

«Godkjenn» og «Avvis» åpner et skjema med et kommentarfelt. Kommentaren er valgfri ved godkjenning. Ved avvisning er begrunnelsen påkrevd (`isRequired`), og kortet sender ikke svaret før feltet er fylt ut. Logic Appen leser svaret som før:

- `submitActionId` er `Approve` eller `Reject`.
- Kommentaren ligger i `data.approveComment` eller `data.rejectComment`.

Når noen har svart, bytter Teams ut kortet med teksten «Svaret er sendt.».

### Tekst fra bestillingen

Navn, beskrivelse og begrunnelser settes inn med et uttrykk som escaper anførselstegn, bakstrek, linjeskift og tabulator. Uten escaping gjør ett anførselstegn kortet til ugyldig JSON, og kortet kan ikke postes. Tomme felt vises som «Ikke oppgitt».

Kommentarene i svarkortene er et unntak. Plassholderen `{ApprovalComments}` byttes ut av stegene `Send_approved_adaptive_card` og `Send_rejected_adaptive_card` med `replace()`, og der escapes ikke teksten. En kommentar med anførselstegn eller linjeskift kan derfor fortsatt hindre at svarkortet postes. Å rette det krever en endring i flyten. Det gjelder bare kortet. Statusen og e-posten til bestilleren oppdateres som vanlig.

### Elementer og skjemaversjon

Kortene bruker skjemaversjon 1.5. Teams støtter versjon 1.6 og eldre for kort som sendes av boter, også i mobilappen.

- **`Icon`** viser ikoner fra Fluent-biblioteket, og **`Badge`** viser merkelapper. Begge er Teams-elementer fra versjon 1.5. Begge har `fallback`: en klient som ikke kan vise dem, dropper ikonet og viser merkelappen som vanlig tekst.
- **`CompoundButton`** brukes ikke. Den kan ikke åpne et skjema, fordi `Action.ShowCard` ikke støttes som handling på den. Knappene her trenger skjema eller er vanlige lenker.
- **`Action.ShowCard`**, **`Action.Submit`** og **`Action.OpenUrl`** er de samme handlingene som før.

### Bunnteksten fra Teams

Teams viser en linje som «srv_teamsservice used Power Automate to send this notification» under meldinger som Flow bot poster for en bruker. Linjen er ikke en del av kortet og kan ikke endres i kortets JSON. Teams-connectoren har heller ingen innstilling for den. Om linjen forsvinner hvis meldingen postes som bruker i stedet for som Flow bot, er ikke testet. Det ville også være en endring i flyten.

### Endre kortene

1. Endre kortstrengen direkte i ARM-malen i `Source/ARMTemplates/LogicApps/`, ikke i designeren i Azure-portalen (se [CONTRIBUTING.md](/CONTRIBUTING.md)).
2. Kjør `node Source/Scripts/export-teams-card-samples.mjs`. Skriptet fyller uttrykkene i kortene med eksempeldata og oppdaterer eksemplene i `Source/AdaptiveCards/`. Det stopper med feil hvis et uttrykk ikke kan tolkes, eller hvis kortet ikke blir gyldig JSON. Med `--check` sjekker det bare at eksemplene er oppdatert.
3. Last inn eksemplet i [Adaptive Cards Designer](https://adaptivecards.microsoft.com/designer) med «Import». «Preview» viser kortet i alle bredder, og månen øverst til høyre bytter til mørkt tema.

Skriptet evaluerer en forenklet utgave av uttrykksspråket i Logic Apps. Det fanger skrivefeil og ugyldig JSON, men det erstatter ikke en test i en tenant.

### Hva som ikke er verifisert uten en tenant

Følgende er kontrollert i designeren og med skriptet, men ikke i Teams:

- **Visning i Teams:** Hvordan kortene vises i Teams på PC, i nettleser og på iOS og Android når Flow bot poster dem. Designeren bruker Teams-temaet fra Fluent, men den er ikke Teams-klienten.
- **Eldre operasjoner:** Svarkortene og «Området finnes allerede» postes med en eldre operasjon i Teams-connectoren, «Post your own adaptive card as the Flow bot to a user». Microsoft har merket den som utgått. Det er ikke testet at den godtar versjon 1.5 og viser `Icon` og `Badge`.
- **Knappestilene:** Teams-dokumentasjonen sier at `positive` og `destructive` ikke støttes. Dagens kort viser likevel «Godkjenn» som hovedknapp og «Avvis» i rødt. Uten støtte vises vanlige knapper med samme tekst.
- **Påkrevd begrunnelse:** Det er ikke testet at Teams stopper en avvisning uten begrunnelse i et kort som venter på svar.
- **Uttrykkene:** Det er ikke testet at Logic Apps godtar uttrykkene ved deploy og gir samme resultat som skriptet.
- **Ekstern deling på «Området er opprettet»:** Kortet viser nivået fra innstillingene, ikke delingen området faktisk har fått. Se [Ekstern deling](#ekstern-deling).
- **Svært smale visninger:** Ved den smaleste bredden i designeren (omtrent 210 piksler) kuttes teksten i merkelappene.

### Kilder

- Microsoft Learn: [Types of cards](https://learn.microsoft.com/en-us/microsoftteams/platform/task-modules-and-cards/cards/cards-reference). Om versjon 1.6 for kort fra boter og i mobilappen, og om knappestilene.
- Microsoft Learn: [Format cards in Teams](https://learn.microsoft.com/en-us/microsoftteams/platform/task-modules-and-cards/cards/cards-format). Om `Icon`, `CompoundButton`, linjeskift og overflytmeny.
- Microsoft Learn: [Cards](https://learn.microsoft.com/en-us/microsoftteams/platform/task-modules-and-cards/what-are-cards). Oversikt over Teams-elementene.
- Microsoft Learn: [Microsoft Teams connector](https://learn.microsoft.com/en-us/connectors/teams/). Kjente begrensninger: meldinger på opptil 28 KB, ikke private kanaler, krever Workflows-appen, og Flow bot finnes ikke i GCC.
- Microsoft Learn: [Create flows that post adaptive cards to Microsoft Teams](https://learn.microsoft.com/en-us/power-automate/create-adaptive-cards). Bilder skal ha en gyldig adresse, ikke være lagt inn i kortet.
- [Adaptive Cards Designer](https://adaptivecards.microsoft.com/designer). Elementene `Badge`, `Icon` og `CompoundButton` er registrert med versjon 1.5 og «Teams», og ikonnavnene i kortene finnes i ikonkatalogen.
- [Fluent 2 i Storybook](https://storybooks.fluentui.dev/react/). Badge: kort tekst, ikke bare farge, informasjonen skal også finnes andre steder. Button: én hovedhandling. Accessibility/Truncation: unngå at tekst kuttes.
