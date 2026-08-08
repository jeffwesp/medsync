# MedSync

Community health records app for ASHA workers — works fully offline and syncs to Firebase when connected.

## Architecture

- **Local DB**: Drift (SQLite) with tables for Patients, Users, Visits, Vitals, Documents, SyncQueue, ConflictLog
- **Cloud**: Firebase Auth + Firestore + Storage
- **State**: Riverpod v3 (Notifier / StreamProvider)
- **Routing**: GoRouter with auth-gated redirects

## Firebase Setup

1. Run `flutterfire configure` from the project root to connect to the `medai-mvp` Firebase project.
2. Enable **Authentication → Email/Password** in the Firebase console.
3. Create Firestore in **test mode** (collections: `patients`, `visits`, `vitals`, `documents`).
4. Enable **Storage** with default rules.
5. Create a demo user via **Authentication → Add user** with email `asha@demo.com` / password `demo123`.

## Sync

- Sync is triggered automatically on app resume and every 2 minutes while the app is foregrounded.
- A **Sync Now** button on the home dashboard triggers an immediate pass.
- Each CRUD operation enqueues a row in `SyncQueue`; the worker drains it in FIFO order.
- Entries that fail ≥ 5 times are surfaced as **Sync Issues** on the dashboard rather than retried forever.

## Conflict Resolution

> **⚠️ Known simplification**: Conflict resolution in this MVP is **last-write-wins by `updatedAt` timestamp**. When the Firestore document's `updatedAt` is newer than the local payload's `updatedAt`, the remote version wins and the local write is skipped. Every conflict (win or loss) is recorded in the local `ConflictLog` table for auditability.
>
> A field-level clinical-escalation conflict model is planned for the production version and is **NOT implemented here**.

## AI Assistant

The "AI Assistant" section on every patient profile screen generates **rule-based, templated outputs** using local Drift queries — no LLM API call, no network request. These are clinical decision aids, not diagnoses.

## Smart Search

The patient list recognises natural-language patterns before falling back to plain name/phone search:

| Query pattern | Behaviour |
|---|---|
| `diabetic patients` | LIKE match on `existingConditions` containing "diabetes" |
| `diabetic patients with bp above 140` | Diabetic filter + most-recent BP systolic > threshold |
| `hypertensive patients` | `existingConditions` contains "hypertension" OR latest systolic ≥ 140 |
| Anything else | Name / phone LIKE search |
