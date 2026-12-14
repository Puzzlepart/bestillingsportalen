// Lager utfylte eksempler av Teams-kortene (Adaptive Cards) som Logic Appene
// poster, til bruk i Adaptive Cards Designer.
//
// Kortene ligger som strenger med Logic App-uttrykk (@{...}) i ARM-malene i
// Source/ARMTemplates/LogicApps. Det er der kortene endres. Skriptet henter
// strengene ut, evaluerer uttrykkene mot eksempeldataene nedenfor og skriver
// ett ferdig kort per fil til Source/AdaptiveCards/. Filene kan limes rett inn
// i designeren (https://adaptivecards.microsoft.com/designer).
//
// Skriptet er også en enkel kontroll av kortene: det stopper med feil hvis et
// uttrykk ikke kan tolkes, bruker en funksjon skriptet ikke kjenner, eller hvis
// kortet ikke er gyldig JSON etter at uttrykkene er fylt inn.
//
//   node Source/Scripts/export-teams-card-samples.mjs            skriver filene
//   node Source/Scripts/export-teams-card-samples.mjs --check    sjekker at filene er oppdatert
//
// Uttrykkene evalueres med en forenklet utgave av språket i Logic Apps. Den
// dekker funksjonene kortene bruker, ikke hele språket.
import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const here = path.dirname(fileURLToPath(import.meta.url))
const repo = path.resolve(here, '..', '..')
const templateDir = path.join(repo, 'Source', 'ARMTemplates', 'LogicApps')
const outDir = path.join(repo, 'Source', 'AdaptiveCards')
const check = process.argv.includes('--check')

// ---------------------------------------------------------------------------
// Eksempeldata
// ---------------------------------------------------------------------------

// Bestillingen slik SharePoint-triggeren leverer den. Begrunnelsen har
// anførselstegn og linjeskift med vilje, for å vise at teksten escapes.
const request = {
  ID: 42,
  Title: 'Prosjekt Nordlys',
  SpaceDisplayName: 'Prosjekt Nordlys',
  SpaceType: { Value: 'Microsoft Teams Team' },
  SpaceTypeInternal: 'Microsoft Teams Team',
  Visibility: { Value: 'Private' },
  Author: { DisplayName: 'Kari Nordmann', Email: 'kari.nordmann@contoso.com' },
  Created: '2026-12-10T10:52:14Z',
  Description: 'Felles område for prosjektgruppen i Nordlys. Her samler vi dokumenter, møtenotater og planer.',
  BusinessJustification: 'Prosjektet starter i januar og trenger et sted å dele dokumenter med "Team Vest".\nGruppen har 14 deltakere.',
  ConfidentialData: false,
  Classification: 'Intern',
  ExternalSharingRequired: true,
  ExternalSharingJustification: 'Rådgivere fra Contoso Consulting skal lese og kommentere prosjektplanen.',
  Teamify: false,
  '{Link}': 'https://contoso.sharepoint.com/sites/bestillingsportalen/Lists/ProvisioningRequests/DispForm.aspx?ID=42'
}

const provisionVariables = {
  TeamURL: 'https://teams.microsoft.com/l/team/19%3aexample%40thread.tacv2/conversations?groupId=00000000-0000-0000-0000-000000000000',
  VivaEngageURL: 'https://engage.cloud.microsoft/main/groups/example',
  EffectiveSiteURL: 'https://contoso.sharepoint.com/sites/prosjekt-nordlys',
  // Fra innstillingen DefaultExternalSharingSetting: Anyone, NewExistingGuests eller ExistingGuests.
  DefaultExternalSharingSetting: 'NewExistingGuests'
}

// ApprovalComments slik Logic Appen bygger verdien før den settes inn i
// svarkortene (Set_ApprovalComments_variable_-_*).
const approvedComments = 'Godkjenner: Ola Hansen, Svardato: 10.12.2026, Kommentar: Ser bra ut. Husk å legge til prosjekteier som eier.'
const rejectedComments = 'Godkjenner: Ola Hansen, Svardato: 10.12.2026, Kommentar: Vi har allerede et område for Nordlys. Bruk det i stedet.'

// ---------------------------------------------------------------------------
// Kortene
// ---------------------------------------------------------------------------

const CARDS = [
  {
    out: 'approval-request.json',
    description: 'Godkjenningskortet i kanalen (Post_approval_adaptive_card)',
    template: 'processapprovalrequest.json',
    action: 'Post_approval_adaptive_card',
    read: a => a.inputs.body.body.messageBody,
    // ShowClassification: SiteClassifications har verdier, og HideSiteClassifications er av.
    context: { triggerBody: request, variables: { ShowClassification: true } }
  },
  {
    out: 'approval-approved.json',
    description: 'Svar til bestilleren: godkjent (variabelen ApprovedCard)',
    template: 'processapprovalrequest.json',
    action: 'Initialize_ApprovedAdaptiveCard_variable',
    read: a => a.inputs.variables[0].value,
    context: { triggerBody: request },
    // Send_approved_adaptive_card: replace(variables('ApprovedCard'),'{ApprovalComments}',variables('ApprovalComments'))
    after: s => s.split('{ApprovalComments}').join(approvedComments)
  },
  {
    out: 'approval-rejected.json',
    description: 'Svar til bestilleren: avvist (variabelen RejectedCard)',
    template: 'processapprovalrequest.json',
    action: 'Initialize_RejectedAdaptiveCard_variable',
    read: a => a.inputs.variables[0].value,
    context: { triggerBody: request },
    after: s => s.split('{ApprovalComments}').join(rejectedComments)
  },
  {
    out: 'space-exists.json',
    description: 'Området finnes allerede (Post_space_exists_adaptive_card_to_user)',
    template: 'processprovisionrequest.json',
    action: 'Post_space_exists_adaptive_card_to_user',
    read: a => a.inputs.body.messageBody,
    context: { triggerBody: request }
  },
  {
    out: 'space-created.json',
    description: 'Området er opprettet, uten ekstern deling (Post_space_created_adaptive_card og Post_space_created_adaptive_card_to_approver)',
    template: 'processprovisionrequest.json',
    action: 'Post_space_created_adaptive_card',
    read: a => a.inputs.body.messageBody,
    context: { triggerBody: { ...request, ExternalSharingRequired: false }, variables: provisionVariables }
  },
  {
    out: 'space-created-teamify.json',
    description: 'Området er opprettet, SharePoint-område som også har fått et team (Teamify)',
    template: 'processprovisionrequest.json',
    action: 'Post_space_created_adaptive_card',
    read: a => a.inputs.body.messageBody,
    context: {
      triggerBody: { ...request, SpaceType: { Value: 'SharePoint Team Site' }, SpaceTypeInternal: 'SharePoint Team Site', Teamify: true },
      variables: provisionVariables
    }
  }
]

// Kortet til godkjenneren skal være det samme som kortet til bestilleren.
const IDENTICAL = [
  ['processprovisionrequest.json', 'Post_space_created_adaptive_card', 'Post_space_created_adaptive_card_to_approver']
]

// ---------------------------------------------------------------------------
// Uttrykk i Logic Apps (forenklet)
// ---------------------------------------------------------------------------

function tokenize (src) {
  const tokens = []
  let i = 0
  while (i < src.length) {
    const c = src[i]
    if (/\s/.test(c)) { i++; continue }
    if (c === "'") {
      let s = ''
      i++
      for (;;) {
        if (i >= src.length) throw new Error(`Uavsluttet streng i uttrykket: ${src}`)
        if (src[i] === "'") {
          if (src[i + 1] === "'") { s += "'"; i += 2; continue }
          i++
          break
        }
        s += src[i++]
      }
      tokens.push({ t: 'str', v: s })
      continue
    }
    if (/[0-9]/.test(c) || (c === '-' && /[0-9]/.test(src[i + 1]))) {
      let j = i + 1
      while (j < src.length && /[0-9.]/.test(src[j])) j++
      tokens.push({ t: 'num', v: Number(src.slice(i, j)) })
      i = j
      continue
    }
    if (/[A-Za-z_]/.test(c)) {
      let j = i + 1
      while (j < src.length && /[A-Za-z0-9_]/.test(src[j])) j++
      tokens.push({ t: 'id', v: src.slice(i, j) })
      i = j
      continue
    }
    if ('()[],.?'.includes(c)) { tokens.push({ t: c }); i++; continue }
    throw new Error(`Ukjent tegn «${c}» i uttrykket: ${src}`)
  }
  return tokens
}

function parse (src) {
  const tokens = tokenize(src)
  let p = 0
  const peek = () => tokens[p]
  const take = (t) => {
    const tok = tokens[p]
    if (!tok || (t && tok.t !== t)) throw new Error(`Forventet «${t}» i uttrykket: ${src}`)
    p++
    return tok
  }
  function expr () {
    let node
    const tok = take()
    if (tok.t === 'str') node = { k: 'lit', v: tok.v }
    else if (tok.t === 'num') node = { k: 'lit', v: tok.v }
    else if (tok.t === 'id' && ['true', 'false', 'null'].includes(tok.v) && peek()?.t !== '(') {
      node = { k: 'lit', v: tok.v === 'null' ? null : tok.v === 'true' }
    } else if (tok.t === 'id') {
      take('(')
      const args = []
      if (peek()?.t !== ')') {
        for (;;) {
          args.push(expr())
          if (peek()?.t === ',') { take(','); continue }
          break
        }
      }
      take(')')
      node = { k: 'call', name: tok.v, args }
    } else throw new Error(`Uventet «${tok.t}» i uttrykket: ${src}`)
    for (;;) {
      const n = peek()
      if (!n) break
      if (n.t === '?' && tokens[p + 1]?.t === '[') { p += 2; node = { k: 'idx', obj: node, key: expr(), safe: true }; take(']'); continue }
      if (n.t === '[') { p++; node = { k: 'idx', obj: node, key: expr(), safe: false }; take(']'); continue }
      if (n.t === '?' && tokens[p + 1]?.t === '.') { p += 2; node = { k: 'idx', obj: node, key: { k: 'lit', v: take('id').v }, safe: true }; continue }
      if (n.t === '.') { p++; node = { k: 'idx', obj: node, key: { k: 'lit', v: take('id').v }, safe: false }; continue }
      break
    }
    return node
  }
  const node = expr()
  if (p !== tokens.length) throw new Error(`Uventet tekst etter uttrykket: ${src}`)
  return node
}

// Windows-tidssoner til IANA. Utvid ved behov.
const TIME_ZONES = { 'W. Europe Standard Time': 'Europe/Oslo', UTC: 'UTC' }

function formatDate (date, timeZone, format) {
  const parts = Object.fromEntries(new Intl.DateTimeFormat('en-GB', {
    timeZone, year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit', second: '2-digit', hourCycle: 'h23'
  }).formatToParts(date).map(x => [x.type, x.value]))
  const map = { yyyy: parts.year, MM: parts.month, dd: parts.day, HH: parts.hour, mm: parts.minute, ss: parts.second }
  return format.replace(/yyyy|MM|dd|HH|mm|ss/g, m => map[m])
}

// Slik Logic Apps gjør om en verdi til tekst i @{...}.
function toText (v) {
  if (v === null || v === undefined) return ''
  if (typeof v === 'boolean') return v ? 'True' : 'False'
  if (typeof v === 'object') return JSON.stringify(v)
  return String(v)
}

function evaluate (node, ctx) {
  if (node.k === 'lit') return node.v
  if (node.k === 'idx') {
    const obj = evaluate(node.obj, ctx)
    const key = evaluate(node.key, ctx)
    if (obj === null || obj === undefined) {
      if (node.safe) return null
      throw new Error(`Kan ikke lese «${key}» fra null`)
    }
    return obj[key] === undefined ? null : obj[key]
  }
  const a = node.args.map(x => () => evaluate(x, ctx))
  const isEmpty = v => v === null || v === undefined || v === '' || (Array.isArray(v) && v.length === 0) || (typeof v === 'object' && !Array.isArray(v) && Object.keys(v).length === 0)
  switch (node.name) {
    case 'triggerBody': return ctx.triggerBody
    case 'variables': {
      const name = a[0]()
      if (!ctx.variables || !(name in ctx.variables)) throw new Error(`Eksempeldataene mangler variabelen «${name}»`)
      return ctx.variables[name]
    }
    case 'outputs': {
      const name = a[0]()
      if (!ctx.outputs || !(name in ctx.outputs)) throw new Error(`Eksempeldataene mangler outputs('${name}')`)
      return ctx.outputs[name]
    }
    case 'if': return a[0]() ? a[1]() : a[2]()
    case 'equals': {
      const x = a[0](); const y = a[1]()
      if (typeof x === 'string' && typeof y === 'string') return x.toLowerCase() === y.toLowerCase()
      return JSON.stringify(x) === JSON.stringify(y)
    }
    case 'not': return !a[0]()
    case 'and': return a.every(f => f())
    case 'or': return a.some(f => f())
    case 'empty': return isEmpty(a[0]())
    case 'coalesce': {
      for (const f of a) { const v = f(); if (v !== null && v !== undefined) return v }
      return null
    }
    case 'string': return toText(a[0]())
    case 'concat': return a.map(f => toText(f())).join('')
    case 'toLower': return toText(a[0]()).toLowerCase()
    case 'replace': return toText(a[0]()).split(toText(a[1]())).join(toText(a[2]()))
    case 'decodeUriComponent': return decodeURIComponent(a[0]())
    case 'uriComponent': return encodeURIComponent(a[0]())
    case 'utcNow': return new Date().toISOString()
    case 'convertFromUtc': {
      const tz = TIME_ZONES[a[1]()]
      if (!tz) throw new Error(`Ukjent tidssone «${a[1]()}»`)
      return formatDate(new Date(a[0]()), tz, node.args[2] ? a[2]() : "yyyy-MM-dd'T'HH:mm:ss")
    }
    case 'formatDateTime': return formatDate(new Date(a[0]()), 'UTC', a[1]())
    default: throw new Error(`Funksjonen ${node.name}() er ikke støttet av skriptet`)
  }
}

// Finner @{...} i en streng. Klammeparenteser inni '...' teller ikke, så
// triggerBody()?['{Link}'] går bra.
function interpolate (text, ctx) {
  let out = ''
  let i = 0
  for (;;) {
    const start = text.indexOf('@{', i)
    if (start < 0) { out += text.slice(i); break }
    out += text.slice(i, start)
    let j = start + 2
    let inString = false
    for (; j < text.length; j++) {
      const c = text[j]
      if (c === "'") inString = !inString
      else if (c === '}' && !inString) break
    }
    if (j >= text.length) throw new Error(`Uavsluttet @{ i kortet ved tegn ${start}`)
    const src = text.slice(start + 2, j)
    out += toText(evaluate(parse(src), ctx))
    i = j + 1
  }
  return out
}

// ---------------------------------------------------------------------------

function findAction (actions, name) {
  for (const [key, action] of Object.entries(actions || {})) {
    if (key === name) return action
    const nested = [action.actions, action.else?.actions, action.default?.actions,
      ...Object.values(action.cases || {}).map(c => c.actions)]
    for (const n of nested) {
      const found = n && findAction(n, name)
      if (found) return found
    }
  }
  return null
}

const definitions = {}
function definition (file) {
  if (!definitions[file]) {
    const arm = JSON.parse(fs.readFileSync(path.join(templateDir, file), 'utf8'))
    definitions[file] = arm.resources.find(r => r.type === 'Microsoft.Logic/workflows').properties.definition
  }
  return definitions[file]
}

function action (file, name) {
  const found = findAction(definition(file).actions, name)
  if (!found) throw new Error(`Fant ikke steget ${name} i ${file}`)
  return found
}

let failed = false
fs.mkdirSync(outDir, { recursive: true })

for (const [file, a, b] of IDENTICAL) {
  if (action(file, a).inputs.body.messageBody !== action(file, b).inputs.body.messageBody) {
    console.error(`✗ ${a} og ${b} i ${file} har ulike kort. De skal være like.`)
    failed = true
  }
}

for (const card of CARDS) {
  const ctx = { ...card.context }
  if (card.template === 'processprovisionrequest.json') {
    // Compose-steget som legger til knappen «Gå til teamet». Evalueres først
    // når kortet bruker det.
    const compose = action(card.template, 'Go_to_team_button').inputs
    ctx.outputs = {}
    Object.defineProperty(ctx.outputs, 'Go_to_team_button', { enumerable: true, get: () => interpolate(compose, ctx) })
  }
  let text
  try {
    text = interpolate(card.read(action(card.template, card.action)), ctx)
    if (card.after) text = card.after(text)
  } catch (e) {
    console.error(`✗ ${card.out}: ${e.message}`)
    failed = true
    continue
  }
  let json
  try {
    json = JSON.parse(text)
  } catch (e) {
    console.error(`✗ ${card.out}: kortet er ikke gyldig JSON etter at uttrykkene er fylt inn (${e.message})`)
    failed = true
    continue
  }
  const content = JSON.stringify(json, null, 2) + '\n'
  const target = path.join(outDir, card.out)
  if (check) {
    const current = fs.existsSync(target) ? fs.readFileSync(target, 'utf8') : ''
    if (current !== content) {
      console.error(`✗ ${path.relative(repo, target)} er ikke oppdatert. Kjør skriptet uten --check.`)
      failed = true
    } else {
      console.log(`✓ ${card.out}`)
    }
  } else {
    fs.writeFileSync(target, content)
    console.log(`✓ ${path.relative(repo, target)}: ${card.description}`)
  }
}

process.exit(failed ? 1 : 0)
