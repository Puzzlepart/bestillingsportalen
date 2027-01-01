# Gjesteliste-UX Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Ryddigere gjestelister med personkort og kolonnevalg.

**Architecture:** `guestPerson.ts` (ren logikk) og `GuestPersona` deles av begge listene. Kolonnevalgene går fra webdelens egenskaper gjennom `InviteGuestsContext`. Layouten styres av SCSS med container queries.

**Tech Stack:** SPFx 1.23.2, React 17, Fluent UI v9, Jest via Heft.

**Spec:** `docs/superpowers/specs/2026-12-29-gjesteliste-ux-design.md`

## Global Constraints

- Nye egenskaper er på når de mangler verdi, så lagrede sider beholder kolonnene. Unntaket er `showGuestColumnCompany`, som er av.
- Ingen nye pakker og ingen nye tillatelser.
- Tekster finnes på norsk og engelsk.

## Review Focus

- Navnet er tomt, lik e-posten eller lik delen før `@`: personikon, ikke initialer.
- Gjest uten e-post: kortet viser bare navnet.
- «Sendt» er skjult: listen står fortsatt nyeste først (tjenesten sorterer).
- Trykk på berøringsskjerm: kortet åpnes og lukkes ikke igjen med en gang.
- Alle kolonner er skjult: Gjest og «Fjern» står igjen.

## Oppgaver

- [x] **1. Personvisning.** `InviteGuests/GuestPersona/guestPerson.ts`: `getGuestPerson({ name?, email?, company? }): { label, initialsName?, email?, company?, description }` med test. `GuestPersona.tsx` bruker den.
- [x] **2. Layout.** `GuestTable.tsx`, `StatusGrid.tsx`, `useColumns.tsx` og SCSS.
- [x] **3. Kolonnevalg.** `showGuestColumnCompany`, `showGuestColumnAccess`, `showGuestColumnInvited`, `showGuestColumnInvitedBy`, `showColumnRequestedBy`, `showColumnCreated` i webdel, manifest, typer, kontekst og tekster. Test kolonnene i `useColumns.test.tsx`.
- [x] **4. Dokumentasjon.** Endringslogg, brukerveiledning og teknisk referanse.
- [x] **5. Kontroll.** Tester, lint, prettier, bygg og visuell kontroll i ulike bredder.
