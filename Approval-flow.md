# Godkjenningsflyt

Bestillingsportalen godkjenner bestillinger med Azure Logic Appen **`ProcessApprovalRequest`**. Den deployes av `deploy.ps1` sammen med de øvrige Logic Appene. Fra versjon 1.2.0 erstatter den Power Automate-flyten `Provisioning Request Approval`, som ble brukt i tidligere versjoner. Se [Upgrade.md](/Upgrade.md#oppgradere-til-120-godkjenningsflyten-erstattes) for migrering.

> [!IMPORTANT]
> Logic Appen er bygd på nytt fra standardflyten. Har dere tilpasset Power Automate-flyten selv, er ingen av tilpasningene med i Logic Appen. Se [Upgrade.md](/Upgrade.md#oppgradere-til-120-godkjenningsflyten-erstattes) før dere oppgraderer.

Godkjenningen kan konfigureres på tre måter:

- **Godkjennings-e-post**: En e-post med Approve/Reject-knapper sendes til godkjenner(ne) via Office 365 Outlook-connectoren.
- **Teams adaptivt kort**: Et adaptivt kort postes i en Teams-kanal. En områdetype kan ha sin egen kanal. Se [Egen kanal per områdetype](#egen-kanal-per-områdetype).
- **Av**: Med `EnableAutoApproval` godkjenner `ProcessApprovalRequest` alle bestillinger automatisk, og de går rett til provisjonering. Se [Slå av godkjenningen](#slå-av-godkjenningen).

Logic Appen kjører når statusen på en bestilling i **`Provisioning Requests`**-listen endres til **`Submitted`**, det vil si når brukeren sender inn bestillingen i webdelen eller Teams-appen.

Bare `ProcessApprovalRequest` og eierne av området kan godkjenne en bestilling. Det er ikke nok å sette status til `Approved`: bestillingen må også være godkjent i listen (innholdsgodkjenning). Se [Innholdsgodkjenning](#innholdsgodkjenning-bare-godkjente-bestillinger-provisjoneres).

Når du installerer løsningen, sørg for å følge «Steg 1: Konfigurere godkjenningsprosess» i [Konfigurasjonsveiledningen](/Configuration-guide.md) for å sette opp godkjenning. Hvis du vil endre godkjenningsmetoden, for eksempel bytte fra godkjennings-e-post til Teams adaptive cards, følger du samme steg i veiledningen.

## Egen kanal per områdetype

Går godkjenningen som Teams-kort, kan hver type i `Provisioning Types` ha sin egen kanal. Da kan for eksempel prosjektområder godkjennes i én kanal og team i en annen.

| | Kanal | Team |
| --- | --- | --- |
| Typen har egen kanal | `Teams Channel ID` på typen | `Teams Team ID` på typen, ellers `TeamsTeamID` i `Provisioning Request Settings` |
| Typen har ikke egen kanal | `TeamsChannelID` i `Provisioning Request Settings` | `TeamsTeamID` i `Provisioning Request Settings` |

- `PostToTeams` må være `true`. Er den `false`, går alle godkjenninger som e-post, også for typer med egen kanal.
- `Teams Team ID` uten `Teams Channel ID` brukes ikke. `Test-Installation.ps1` varsler om det.
- Typen slås opp når bestillingen sendes til godkjenning. Både `Space Type` og den skjulte `Space Type Internal` på bestillingen må stemme med én og samme type. Ellers kunne en bestiller endret typen og selv valgt godkjennere.
- Har noen av typene egen kanal, og bestillingen ikke stemmer med noen type, sendes ingen godkjenning. Bestillingen får status `Not Submitted`. Det skjer også når typen har fått ny tittel etter at bestillingen ble sendt inn.
- Kan ikke listen leses, sendes ingen godkjenning. Bestillingen får status `Not Submitted` med årsaken i `Comments`. Se [Når godkjenningen ikke kan sendes](#når-godkjenningen-ikke-kan-sendes).

Se [Konfigurasjonsveiledningen](./Configuration-guide.md#egen-teams-kanal-per-områdetype) for oppsettet.

## Påminnelser om godkjenning

Hvis godkjenningsprosessen er konfigurert til å bruke godkjennings-e-post, kan påminnelses-e-poster sendes til godkjenner(ne). Disse konfigureres i `Provisioning Request Settings`-listen.

![Approval reminder settings screenshot](/Images/ApprovalReminderSettings.png)

Rediger listeelementene og endre verdien etter behov:

- **`EnableApprovalReminderEmails`** – Aktiver eller deaktiver påminnelses-e-poster til godkjennerne (`true`/`false`).
- **`ApprovalReminderInterval`** – Intervall (i dager) mellom hver påminnelses-e-post til godkjennerne. Påminnelsene sendes til noen svarer.

## Varsel når området er opprettet

Når `ProcessProvisionRequest` har opprettet og konfigurert området, sender den et «Område opprettet»-varsel som Teams-kort (`Post_space_created_adaptive_card`) og e-post (`Send_space_created_email`). Mottakeren er den bestillingen ble registrert på vegne av (`RequestedBy`), ellers bestilleren (`Author`). Se [Teams-kortene](#teams-kortene).

Feiler e-posten, prøver Logic Appen opptil fem ganger til, med ett til fem minutter mellom forsøkene. Feiler den fortsatt, står feilen i steget `Space_created_email_failed`, og kjøringen fullføres uten e-post. Området er opprettet uansett.

- **`NotifyApproverOnSpaceCreated`** – Når `true`, sendes samme kort og e-post også til godkjenneren av bestillingen (`Approver`). Nyttig når godkjenneren skal sette opp området etterpå, for eksempel med Prosjektportalens oppsettveiviser. Varselet hoppes over når godkjenneren er den samme som bestilleren, og når bestillingen ble automatisk godkjent og derfor ikke har noen godkjenner. Standardverdien er `false`.

## Klassifisering i godkjenningen

Har bestilleren valgt en klasse, vises den på godkjenningskortet i Teams og i godkjennings-e-posten, og i e-posten til bestilleren om at bestillingen er sendt til godkjenning. Klassen vises ikke når bestillingen ikke har noen klasse.

- **`HideSiteClassifications`** – Når `true`, skjules klassen i alle tre. Standardverdien er `false`.

Se [Klassifisering i bestillingsskjemaet](./Configuration-guide.md#merknad-klassifisering-i-bestillingsskjemaet).

## Prosess

På et overordnet nivå fungerer `ProcessApprovalRequest` slik:

1. Henter innstillinger fra `Provisioning Request Settings`-listen. Ved godkjenning per e-post er godkjennerne adressene i `ApproverEmail`.
2. Godkjenner bestillingen automatisk og stopper hvis `EnableAutoApproval` er på. Status blir `Approved`, og bestillingen blir godkjent i listen.
3. Sender en bekreftelses-e-post til bestilleren og oppdaterer statusen på bestillingen til `Pending Approval`, eller godkjenner automatisk når `EnablePublicSpaceApprovalOnly` gjelder.
4. Sender enten en godkjennings-e-post med Approve/Reject-knapper til godkjenner(ne) ELLER poster et Teams adaptive card i kanalen til områdetypen, eller i standardkanalen når typen ikke har egen kanal. Kan godkjenningen ikke sendes, får bestillingen status `Not Submitted` med årsaken i `Comments`. Se [Når godkjenningen ikke kan sendes](#når-godkjenningen-ikke-kan-sendes).
5. Venter på svar i inntil 60 dager og sender påminnelses-e-poster til godkjenner(ne) etter påminnelsesinnstillingene, så lenge bestillingen har status `Pending Approval`. Kommer det ikke svar innen fristen, setter `Handle_approval_timeout` eller `Handle_card_timeout` statusen tilbake til `Submitted`, og en ny godkjenningsrunde starter. Har bestillingen fått en annen status i mellomtiden, blir den ikke endret. Ingen annen handling endrer statusen da.
6. Sjekker at bestillingen fortsatt har status `Pending Approval`. Har statusen endret seg, for eksempel fordi en eier har godkjent bestillingen i listen, blir svaret ikke brukt. Ingenting skrives til bestillingen, og den som svarte, får en e-post om det. Se [Godkjenne en bestilling i listen](#godkjenne-en-bestilling-i-listen).
7. Sjekker at bestillingen ikke er endret mens den ventet på godkjenning. Er den endret, settes statusen tilbake til `Submitted`, og en ny godkjenningsrunde starter. Et avslag gjennomføres som før.
8. Skriver den som svarte i `Approver`-kolonnen, og oppdaterer deretter statusen til `Approved` eller `Rejected`, med godkjenner og svardato i `Comments`.
9. Godkjenner bestillingen i listen (innholdsgodkjenning) når svaret er `Approve`. Dette er det siste som skrives til bestillingen.
10. Sender e-post og adaptive card i Teams til bestilleren for å varsle om utfallet.

`ProcessProvisionRequest` provisjonerer bestillinger som har status `Approved` og er godkjent i listen.

Avviste bestillinger kan redigeres av brukere i webdel eller Teams app og sendes inn på nytt.

Du kan redigere Logic Appen i Azure-portalen, men endringene overskrives neste gang `deploy.ps1` kjøres, både full installasjon og `-Upgrade`. Varige tilpasninger gjøres i `Source/ARMTemplates/LogicApps/processapprovalrequest.json`.

### Forskjeller mellom de to metodene

- **Godkjennings-e-post**: Godkjenneren svarer med Approve/Reject-knappene direkte i e-posten (actionable message i Outlook). Når flere godkjennere er konfigurert, avgjør første svar utfallet. E-posten har ikke kommentarfelt. Trenger dere begrunnelse fra godkjenneren, bruk Teams-metoden. Hvem som svarte registreres i `Approver`-kolonnen når svaret kommer via knappene i e-posten. Svar via reservelenken, som blant annet mottakere utenfor tenanten får, registreres uten identitet.
- **Teams adaptivt kort**: Kortet postes i den konfigurerte kanalen, og alle med tilgang til kanalen kan svare. Godkjenneren kan legge inn en kommentar ved godkjenning og må skrive en begrunnelse ved avvisning. Navnet på den som svarte registreres i `Comments` og `Approver`-kolonnen. Private kanaler støttes ikke av Teams-connectoren. Se [Teams-kortene](#teams-kortene).

## Når godkjenningen ikke kan sendes

Kan godkjennings-e-posten eller Teams-kortet ikke sendes, setter `ProcessApprovalRequest` bestillingen til `Not Submitted`. Årsaken står i `Comments`, og kjøringen ender som `Failed` i kjørehistorikken. Bestillingen er ikke avvist, og ingen godkjenner har sett den.

Vanlige årsaker:

- `ApproverEmail` er tom. Outlook-connectoren avviser da e-posten med «Parameter 'To' cannot be null or empty».
- `PostToTeams` er `true`, men `TeamsTeamID` eller `TeamsChannelID` er tom. Godkjenningen går da som e-post, og e-posten trenger en mottaker.
- Teams-kortet kan ikke postes, for eksempel fordi kanalen er privat eller tjenestekontoen ikke er medlem av teamet.
- `Provisioning Types` kan ikke leses, så Logic Appen vet ikke hvilken kanal godkjenningen skal til. Gjelder bare når `PostToTeams` er `true`.
- Områdetypen på bestillingen stemmer ikke med noen type i `Provisioning Types`, og minst én type har egen kanal.
- API-tilkoblingen til Outlook eller Teams er ikke autorisert. Se `Authorize-ApiConnections.ps1`.

`Handle_approval_send_error` (e-post), `Handle_card_send_error` (Teams) og `Handle_type_lookup_error` (oppslaget av områdetypen) gjør dette:

1. Setter status `Not Submitted` og skriver årsaken i `Comments`, for eksempel: «Godkjenningen kunne ikke sendes: ingen mottaker. ApproverEmail er tom. Sjekk ApproverEmail, PostToTeams, TeamsTeamID og TeamsChannelID i Provisioning Request Settings. Sett Status til Submitted når feilen er rettet, så starter godkjenningen på nytt.»
2. Sender bestilleren en e-post om at forespørselen ikke ble sendt til godkjenning, med årsaken nederst.
3. Avslutter kjøringen med status `Failed` og feilkoden `ApprovalNotSent`. Den feilede handlingen, `Send_approval_email`, `Post_approval_adaptive_card` eller `Get_provisioning_types`, viser feilen fra connectoren.

Statusen blir `Not Submitted` fordi utløseren starter `ProcessApprovalRequest` hver gang en bestilling med status `Submitted` endres. Med `Submitted` ville en ny kjøring startet innen ett minutt og feilet på samme måte, i en løkke. `Not Submitted` starter ingen Logic App.

Slik sender du bestillingen til godkjenning på nytt:

1. Les årsaken i `Comments` på bestillingen.
2. Rett innstillingen i `Provisioning Request Settings`.
3. Kjør `Test-Installation.ps1`, og kontroller at punktet `SharePoint: approver` er `OK`.
4. Sett `Status` på bestillingen til `Submitted`.

`ProcessApprovalRequest` starter innen ett minutt og sender godkjenningen. Bestilleren kan også slette bestillingen i webdelen og bestille på nytt.

## Innholdsgodkjenning: bare godkjente bestillinger provisjoneres

Status er et felt som bestilleren kan redigere. Fra 1.3.0 er det derfor ikke nok at status er `Approved` (sikkerhetsmeldingen GHSA-hqv3-3828-74v5). `Provisioning Requests` har innholdsgodkjenning (content approval), og `ProcessProvisionRequest` provisjonerer en bestilling bare når alt dette gjelder:

- Innholdsgodkjenning er slått på for listen.
- Bestillingen er godkjent i listen. Godkjenningsstatusen er **Godkjent** (`_ModerationStatus` er `0`).
- Status er `Approved`.
- Bestillingen er ikke endret etter at triggeren leste den. Resten av provisjoneringen bruker verdiene fra triggeren, så de må være den godkjente versjonen.

Sjekken er det første steget i `ProcessProvisionRequest` (`Verify_approval`). Den leser bestillingen på nytt med SharePoint REST, før noe blir skrevet eller opprettet. Er bestillingen ikke godkjent, stopper kjøringen med status `Cancelled`, og ingenting skrives til bestillingen. Er innholdsgodkjenning slått av, får bestillingen status `Space Creation Failed` og en forklaring i `StatusReason`.

### Hvem kan godkjenne

Bare brukere med tillatelsen **Godkjenne elementer** (Approve Items) kan godkjenne en bestilling i listen. Det er eierne av området (Full kontroll) og områdesamlingsadministratorene. Tjenestekontoen er områdesamlingsadministrator, og `ProcessApprovalRequest` godkjenner som tjenestekontoen. Sluttbrukere har **Bidra** på listen og kan ikke godkjenne. De kan bare redigere og slette bestillinger de har opprettet selv. Se [Konfigurasjonsveiledningen, Steg 2](./Configuration-guide.md#steg-2-dele-sharepoint-området).

### Godkjenningen må skrives sist

Alle endringer av et element i en liste med innholdsgodkjenning setter godkjenningsstatusen tilbake til **Venter**. Det gjelder også endringer som tjenestekontoen gjør med SharePoint-connectoren, selv om den er områdesamlingsadministrator. Bare selve godkjenningen gir status **Godkjent**. Det får disse følgene:

- `ProcessApprovalRequest` skriver godkjenner, status og kommentarer først og godkjenner bestillingen til slutt. Godkjenningen skjer med SharePoint REST (`ValidateUpdateListItem` med `_ModerationStatus` satt til `0`) gjennom SharePoint-connectoren.
- Godkjenningen gir en ny versjon av elementet. Den trigger `ProcessProvisionRequest`. Har en tidligere endring alt trigget en kjøring, stopper den kjøringen med `Cancelled`, fordi bestillingen er endret etter at triggeren leste den. Kjøringen som godkjenningen trigget, provisjonerer bestillingen.
- Når `ProcessProvisionRequest` setter status `Space Creation`, og senere `Space Created` eller `Space Creation Failed`, går godkjenningsstatusen tilbake til **Venter**. Det er riktig: status er ikke lenger `Approved`, og ingen ny kjøring provisjonerer noe.
- Endrer bestilleren bestillingen etter godkjenningen, for eksempel ved å sette status til `Approved` igjen, går godkjenningsstatusen til **Venter**. Bestillingen provisjoneres ikke på nytt.

### Endringer mens bestillingen venter på godkjenning

Godkjenneren godkjenner bestillingen slik den så ut da den ble sendt til godkjenning. Når svaret kommer, sammenligner `ProcessApprovalRequest` tidspunktet for siste endring (`Modified`) med tidspunktet da status ble satt til `Pending Approval`. Er bestillingen endret i mellomtiden, godkjennes den ikke. Status settes tilbake til `Submitted` med en forklaring i `Comments`, og en ny godkjenningsrunde starter. Rett før godkjenningen sjekker Logic Appen det samme en gang til: er bestillingen endret etter Logic Appens egen siste endring, godkjennes den ikke.

> [!NOTE]
> Mellom den første sjekken og godkjenningen går det noen sekunder. En endring i nettopp det tidsrommet oppdages ikke av den første sjekken. Bestilleren må da endre bestillingen i det samme øyeblikket som godkjenneren svarer.

### Godkjenne en bestilling i listen

En eier kan godkjenne en bestilling direkte i listen: Merk bestillingen, velg **Godkjenn/avvis** og velg **Godkjent**. Status må være `Approved` før du godkjenner, ellers provisjoneres ingenting. Slik prøver du for eksempel en bestilling på nytt etter `Space Creation Failed`: Sett status til `Approved`, og godkjenn bestillingen i listen.

Har bestillingen allerede fått et godkjenningskort i Teams eller en godkjennings-e-post, venter `ProcessApprovalRequest` fortsatt på svar. Et svar som kommer etter at status er endret, blir ikke brukt. Den som svarte, får en e-post om at svaret ikke er brukt, og bestillingen endres ikke. Kortet i Teams viser likevel «Svaret er sendt.» Det samme gjelder når status er satt til `Rejected` eller bestillingen er sendt til godkjenning på nytt. Påminnelser sendes ikke for slike bestillinger.

> [!WARNING]
> Se på versjonshistorikken før du godkjenner en bestilling som har status `Approved`, men venter på godkjenning i listen. Bestilleren kan selv ha satt status `Approved`. Er bestillingen ikke godkjent av en godkjenner, setter du status til `Submitted` i stedet. Da starter en ny godkjenningsrunde. `Test-Installation.ps1` lister slike bestillinger.

## Slå av godkjenningen

Sett **`EnableAutoApproval`** til `true` i `Provisioning Request Settings` for å slå av godkjenningen. Da godkjennes alle bestillinger automatisk:

- Webdelen og Teams-appen oppretter bestillingen med status `Submitted`, som ellers. Bestillinger som legges rett i listen, skal også ha status `Submitted`.
- `ProcessApprovalRequest` godkjenner bestillingen automatisk: Status blir `Approved`, og bestillingen blir godkjent i listen. Deretter går den rett til provisjonering. Bestilleren får ikke e-posten om at bestillingen er sendt til godkjenning, og `Comments` får teksten «Godkjent automatisk - godkjenning er slått av (EnableAutoApproval).».

Før 1.3.0 opprettet webdelen bestillingen med status `Approved` når `EnableAutoApproval` var på. Det gjør den ikke lenger: en bestilling med status `Approved` som ikke er godkjent i listen, blir ikke provisjonert. Se [Innholdsgodkjenning](#innholdsgodkjenning-bare-godkjente-bestillinger-provisjoneres).

Alt annet enn tom verdi og `false` slår innstillingen på. Automatisk godkjente bestillinger har ingen godkjenner, så `NotifyApproverOnSpaceCreated` har ingen effekt for dem.

## Godkjenning kun av `Public`-områder

Bestillingsportalen kan konfigureres til kun å kreve godkjenning for `Public`-områder. Hvis konfigurert, vil bestillinger satt til `Private` automatisk godkjennes av godkjenningsprosessen.

En innstilling i `Provisioning Request Settings` aktiverer/deaktiverer funksjonaliteten.

Oppdater verdien på innstillingen **`EnablePublicSpaceApprovalOnly`** til `true` eller `false`.

Dette er designet for organisasjoner der `Private`-områder anses å ha lavere risiko enn `Public`-områder.

En bestilling som godkjennes automatisk fordi den er `Private`, godkjennes også i listen. Er synligheten endret til `Public` før godkjenningen, godkjennes den ikke. Da settes den tilbake til `Submitted`, og en ny godkjenningsrunde starter.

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
