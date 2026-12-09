# Før møtet: agenda

Agendaen er malen tilpasset én kunde og sortert slik at punktene som blokkerer, står først. Den går til kunden, så hvert punkt har spørsmålsteksten fra malen og hvem hos kunden som bør svare.

## Steg

1. **Samle det vi vet om kunden.** Bruk det brukeren skriver, filer brukeren peker på, og tidligere notater. Spør brukeren om resten. Finn:
   - eksisterende bestillingsløsning og hva den gjør
   - eldre Bestillingsportalen og versjonen av den
   - Prosjektportalen og versjonen av den
   - Azure: abonnement, hvem som har Owner, og om kunden bruker PIM
   - tjenestekonto: finnes den, og brukes den av andre løsninger
   - hvem som kommer på møtet, med rolle

   Ferdig når hvert punkt i listen har en verdi eller står som «ukjent».
2. **Vurder hvert punkt i malen.** Gi hvert punkt én av tre verdier:
   - `Spør`: vi vet ikke svaret.
   - `Bekreft`: vi tror vi vet svaret. Skriv det vi tror, så kunden kan bekrefte eller rette det.
   - `Gjelder ikke`: punktet er uaktuelt for kunden, også når et annet svar utelukker det. Skriv grunnen.

   Ferdig når hvert punkt i malen har en verdi. Del 1 Godkjenning er alltid med, også når kunden vil slå av godkjenningen.
3. **Tilpass etter kunden.**
   - **Prosjektportalen 1.14 eller eldre:** 4.3 blokkerer installasjonen og står først i agendaen.
   - **Eldre Bestillingsportalen:** 4.2 avgjør om vi installerer på nytt eller kjører `-Upgrade`. Før 1.0 gjelder `Upgrade-from-pre-1.0.md`. Før 1.2.0 må tilpasninger av godkjenningsflyten i Power Automate kartlegges.
   - **Bestillingsløsning som skal fases ut:** del 4.1 i underpunkter, ett per funksjon den gamle løsningen har.
   - **Ingen Teams-app:** 2.9 får `Gjelder ikke`. Del 8 gjelder fortsatt hvis minst én områdetype blir team.

   Ferdig når hver opplysning fra steg 1 har gitt utslag i minst ett punkt eller er notert under «Dette vet vi fra før».
4. **Sorter.** Først punktene med **Blokkerer: Installasjonen**, så **Åpning**, så **Nei**. Innenfor hver gruppe står punkter med ledetid først, deretter rekkefølgen i malen.
5. **Skriv agendaen** i formatet under. Ferdig når hvert punkt med `Spør` eller `Bekreft` står i agendaen, og hvert punkt med `Gjelder ikke` står under «Utelatt».

## Hvem svarer

Hvem svarer er rollen punktet selv nevner, for eksempel Global Administrator i 2.3 eller Teams-administrator i 2.9. Står ingen rolle i punktet, svarer systemeier. Rollene står under «Om møtet» i malen.

## Format

```markdown
# Agenda: oppstartsmøte for Bestillingsportalen

**Dato:** <dato> · **Versjon:** <fra VERSION> · **Varighet:** <forslag>

## Formål

Avklare det som må være på plass før installasjonen, og hvem hos dere som eier hvert punkt.

## Dette vet vi fra før

- <opplysning fra steg 1>

## Hvem bør være med

- <rolle>: <punkter>

## Fint om dere har klart før møtet

- <opplysning kunden kan finne på forhånd, for eksempel abonnements-ID, tjenestekontoens UPN, versjon av Prosjektportalen eller administrert bane>

## 1. Det som må være klart før installasjonen

| Punkt | Spørsmål | Hvem svarer | Ledetid |
|--|--|--|--|
| <nr> | <spørsmålet fra malen> (bekreft: <det vi tror>) | <rolle> | <fra malen> |

## 2. Det som må være klart før åpning for brukerne

<samme tabell>

## 3. Det som kan avklares senere

<samme tabell uten Ledetid>

## Utelatt

| Punkt | Grunn |
|--|--|
```

Sett av mest tid til del 1 og 2 i agendaen. Del 3 kan tas i et eget møte hvis tiden blir for kort.
