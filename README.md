# Bridge Inspection PoC — PowerSync + Supabase + React Native

5-day proof-of-concept to validate that PowerSync + Supabase can deliver reliable multi-day offline + multi-inspector sync with conflict merging before we commit to the full v1 build.

**Scope:** One bridge, one inspection, two inspectors (TL + ATL), Mode A (Topside/Underside work split), minimal data model.

**NOT building:** PDF parsing, voice-to-text, sketch markup, report generation, Safety Module, full RBAC, polished UX. See `POC_PLAN.md` in the parent folder for the hard scope boundary.

---

## Directory layout

```
poc/
├── README.md                  <- this file
├── .gitignore
├── .env.example               <- template; copy to .env.local and fill in
├── supabase/
│   ├── migrations/            <- SQL schema migrations (run via Supabase CLI)
│   │   ├── 20260419120000_initial_schema.sql
│   │   └── 20260419120100_rls_policies.sql
│   └── seed.sql               <- seed bridge + users + Mode A section assignments
├── powersync/
│   └── sync-rules.yaml        <- PowerSync sync scope (which rows sync to which users)
├── mobile/                    <- [Day 2+] Expo React Native app
└── docs/
    ├── DAY1.md                <- step-by-step Day 1 runbook
    ├── DAY2.md                <- [coming]
    ├── DAY3.md                <- [coming]
    ├── DAY4.md                <- [coming]
    ├── DAY5.md                <- [coming]
    └── POC_SUMMARY_TEMPLATE.md <- [coming] template for GO/NO-GO writeup
```

---

## Prerequisites

Before Day 1:

- Node 20+, pnpm 9+ (recommended) or npm
- Supabase CLI — `brew install supabase/tap/supabase` (macOS) or see https://supabase.com/docs/guides/cli
- Expo CLI — comes with `create-expo-app`; no global install needed
- Supabase project already created at https://ueknhdfqxkksyjsbtcfq.supabase.co
- PowerSync dev account
- Two iOS/Android devices OR two simulators

## Setup (Day 1 start)

```bash
# 1. Clone the repo
git clone git@github.com:strinteg/bridge-inspection-poc.git
cd bridge-inspection-poc/poc

# 2. Copy env template and fill in values from Supabase + PowerSync dashboards
cp .env.example .env.local
# Edit .env.local with your values

# 3. Link the Supabase CLI to the cloud project
supabase link --project-ref ueknhdfqxkksyjsbtcfq

# 4. Push schema migrations to Supabase
supabase db push

# 5. Run the seed script
supabase db execute --file supabase/seed.sql

# 6. Register the sync rules with PowerSync (via dashboard or CLI)
# See docs/DAY1.md for the dashboard path
```

See **docs/DAY1.md** for the full step-by-step.

## Daily summary

| Day | Goal | Key deliverable |
|---|---|---|
| 1 Mon | Supabase + PowerSync backend stood up, data seeded | Two test users can log in via Supabase, PowerSync sync rules active |
| 2 Tue | RN app skeleton with PowerSync local DB working | Bridge list appears on device, survives airplane mode |
| 3 Wed | CRUD screens (ratings/defects/photos) + upload queue | Inspector can work fully offline; sync flushes on reconnect |
| 4 Thu | Multi-device sync + conflict detection + merge UI | Two devices merge cleanly; overlapping edits surface merge UI |
| 5 Fri | Stress tests (3-day offline, bandwidth throttle) + GO/NO-GO | Demo video + summary + recommendation |

## Success criteria — all must pass for GO

1. 50+ records + 30+ photos created fully offline without loss
2. 3-day simulated offline reaches cloud cleanly within 5 minutes over 4G
3. Two-device parallel non-overlapping editing → zero conflicts (proves section ownership works)
4. Overlapping edits → clear actionable conflict UI, not silent overwrite
5. Photo upload resumes after bandwidth interruption (not fresh start)
6. Audit log captures every write with actor/timestamp/device
7. Supabase RLS blocks unauthorized cross-section writes
8. Projected production cost within budget

One failure = CAUTION or NO-GO, not GO.

## Related docs (parent folder)

- `FRAMEWORK.md` — overall v1 architecture framework
- `POC_PLAN.md` — full PoC plan with risk mitigations
- `TECH_STACK_DECISION.md` — why Supabase + PowerSync
- `TXDOT_Field_Mapping_v1.1.xlsx` — 26-sheet domain catalog
