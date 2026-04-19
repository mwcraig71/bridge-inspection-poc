# Day 1 — Backend stood up, data seeded

**Goal by end of day:** Supabase has the schema + seed data; PowerSync is connected; you can log in as TL and ATL through the Supabase Studio and see the right rows.

**Time budget:** ~2–4 hours for someone comfortable with web apps / SQL; ~4–6 hours if both Supabase and PowerSync are new to you. Totally fine to do over 2 evenings.

**No code is written on the mobile app today.** That's Day 2.

---

## Before you start — 10-minute prep

1. **Open two browser tabs** side by side:
   - Supabase dashboard → your project (`ueknhdfqxkksyjsbtcfq`)
   - PowerSync dashboard → your instance
2. **Install the Supabase CLI** on your laptop (one-time):
   - **macOS:** `brew install supabase/tap/supabase`
   - **Windows:** `scoop install supabase` (or use the installer from https://github.com/supabase/cli/releases)
   - Verify: `supabase --version` should print a version number
3. **Install git + gh (GitHub CLI)** if you haven't:
   - **macOS:** `brew install git gh`
   - **Windows:** https://cli.github.com/
   - `gh auth login` once (picks up your GitHub credentials)

If any of that blocks — ping me. Don't push past install issues in silence.

---

## Step 1 — Create the GitHub repo (30 seconds)

This is the step I can't do for you. Two options:

**Option A — GitHub web UI (click-only):**
1. Go to https://github.com/organizations/strinteg/repositories/new (or your personal account if you don't have a `strinteg` org yet)
2. Repo name: `bridge-inspection-poc`
3. Visibility: **Private**
4. Don't initialize with a README/license/gitignore — we have our own
5. Click "Create repository"
6. Note the SSH URL (e.g. `git@github.com:strinteg/bridge-inspection-poc.git`)

**Option B — `gh` CLI (one command):**
```bash
gh repo create strinteg/bridge-inspection-poc --private --description "TXDOT Bridge Inspection v1 PoC — offline sync validation"
```

**Then push the starter files I've already built:**
```bash
cd "C:\Users\MichaelCraig\Documents\Claude\Projects\TXDOT Routine Bridge Inspection Collection Tool\poc"
git init
git branch -M main
git add .
git commit -m "Initial PoC scaffold: schema, RLS, seed, sync rules, runbook"
git remote add origin git@github.com:strinteg/bridge-inspection-poc.git
git push -u origin main
```

You should see the files land in the GitHub web UI. ✅ First box checked.

---

## Step 2 — Create the two test users in Supabase (5 minutes)

The seed script needs two auth users to exist before it runs.

1. In the Supabase dashboard, go to **Authentication** → **Users**
2. Click **Add user** → **Create new user**
3. Create user 1:
   - Email: `tl@strinteg.test`
   - Password: pick something memorable (e.g. `PocTL2026!`)
   - **Auto-confirm user:** ✅ (so we don't have to click an email link)
4. Click **Create user**
5. Repeat for user 2:
   - Email: `atl@strinteg.test`
   - Password: e.g. `PocATL2026!`
   - Auto-confirm: ✅

**Note both passwords somewhere safe** — you'll use them on Day 2 and Day 4.

After this, go to **Table Editor** → **profiles**. You should see two rows already — our trigger auto-created them when the auth users were added.

If you DON'T see two rows in `profiles`, the trigger didn't run — that means the schema migration hasn't been applied yet (which is the next step). Skip ahead to Step 3, come back, and the profiles will appear after you re-run the script.

---

## Step 3 — Apply the schema to Supabase (10 minutes)

Now we push the two SQL files in `supabase/migrations/` to the live Supabase project.

### Link the CLI to your cloud project

```bash
cd "C:\Users\MichaelCraig\Documents\Claude\Projects\TXDOT Routine Bridge Inspection Collection Tool\poc"
supabase login
# (a browser tab opens; authorize)

supabase link --project-ref ueknhdfqxkksyjsbtcfq
# It'll ask for the DB password — get it from Supabase > Project Settings > Database > Connection string
```

### Push the migrations

```bash
supabase db push
```

Expected output: it finds the two `.sql` files and applies them in order. You should see something like:

```
Applying migration 20260419120000_initial_schema.sql...
Applying migration 20260419120100_rls_policies.sql...
Finished supabase db push.
```

### Verify

In Supabase Studio → **Table Editor**, you should now see 8 tables:
- `profiles` (with 2 rows — your test users)
- `bridges` (0 rows)
- `inspections` (0 rows)
- `section_assignments` (0 rows)
- `component_ratings` (0 rows)
- `defects` (0 rows)
- `photos` (0 rows)
- `audit_log` (0 rows)

✅ Second box checked.

**If something goes wrong:** copy the full error message and send it to me. Don't guess — SQL errors are usually very specific about the problem and I can tell you exactly what to fix.

---

## Step 4 — Seed the test bridge + inspection (2 minutes)

Run the seed script:

```bash
supabase db execute --file supabase/seed.sql
```

Expected output ends with a row like:
```
 status         | bridges | inspections | section_assignments
----------------+---------+-------------+---------------------
 Seed complete  |       1 |           1 |                  11
```

In Supabase Studio:
- `bridges` has 1 row (SH 121 SBML over Sister Grove Creek)
- `inspections` has 1 row (TL + ATL assigned, Mode A)
- `section_assignments` has 11 rows — 3 owned by TL (Deck / Railings / Railing Transitions), 8 owned by ATL (the underside stuff)

✅ Third box checked.

---

## Step 5 — Create a Storage bucket for photos (3 minutes)

Photos aren't in Day 1's data, but we need the bucket ready for Day 3.

1. Supabase Studio → **Storage** → **New bucket**
2. Name: `inspection-photos`
3. Public: **No** (photos are sensitive)
4. Create

Then add an RLS policy for it. In the bucket's **Policies** tab:

```sql
-- Allow any authenticated user to upload to a path scoped to their inspection
CREATE POLICY "inspection_photos_insert" ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (
  bucket_id = 'inspection-photos'
  AND (storage.foldername(name))[1]::uuid IN (
    SELECT id FROM inspections
    WHERE tl_user_id = auth.uid() OR atl_user_id = auth.uid()
  )
);

-- Allow reading photos from their inspections
CREATE POLICY "inspection_photos_select" ON storage.objects
FOR SELECT TO authenticated
USING (
  bucket_id = 'inspection-photos'
  AND (storage.foldername(name))[1]::uuid IN (
    SELECT id FROM inspections
    WHERE tl_user_id = auth.uid() OR atl_user_id = auth.uid()
  )
);
```

(Folder convention: photos will be saved under `{inspection_id}/{photo_uuid}.jpg`.)

✅ Fourth box checked.

---

## Step 6 — Connect PowerSync to Supabase (15 minutes)

1. In PowerSync dashboard, create a new **Instance** (if you haven't):
   - Give it a name like `strinteg-bridge-poc`
   - Region: closest to Texas (us-east-2 or us-south-1)
2. Connect it to your Supabase project:
   - PowerSync needs a **read replica connection** to your Supabase Postgres
   - Get the connection string from Supabase → **Project Settings** → **Database** → **Connection pooling** (use the "Session" pooler URL)
   - Paste into PowerSync's connection config
   - Use the `postgres` superuser credentials (from Project Settings → Database)
3. Upload the sync rules:
   - PowerSync dashboard → **Sync Rules** → **Import**
   - Point at `poc/powersync/sync-rules.yaml`
   - **Deploy**
4. PowerSync should now show **Status: healthy** and be sync-ready.

### Get the PowerSync URL

Note the instance URL — it'll look like `https://xxxxxxxxxxxx.powersync.journeyapps.com`. Save it in your `.env.local` as `EXPO_PUBLIC_POWERSYNC_URL`.

### Test it

PowerSync has a **Diagnostics** page. Use the JWT signer to impersonate one of your users (paste in the `tl@strinteg.test` user's UUID from `profiles`) and run a sync preview. You should see:
- 1 bridge row
- 1 inspection row
- 3 section assignments (the TL-owned sections)
- 2 profile rows (self + coworker)
- 0 ratings / defects / photos (nothing seeded yet)

Repeat for the ATL user — you should see 8 section assignments instead of 3.

✅ Fifth box checked.

---

## Step 7 — Copy `.env.example` → `.env.local` (2 minutes)

```bash
cd poc
cp .env.example .env.local
```

Edit `.env.local`. Fill in:
- `EXPO_PUBLIC_SUPABASE_URL` — already filled: `https://ueknhdfqxkksyjsbtcfq.supabase.co`
- `EXPO_PUBLIC_SUPABASE_ANON_KEY` — from Supabase → Project Settings → API → `anon public` key
- `SUPABASE_SERVICE_ROLE_KEY` — from Supabase → Project Settings → API → `service_role` key (keep secret)
- `EXPO_PUBLIC_POWERSYNC_URL` — the PowerSync instance URL from Step 6
- `POWERSYNC_PRIVATE_KEY` — from PowerSync → Instance Settings → Keys (used to sign JWTs)
- `SUPABASE_DB_PASSWORD` — the DB password you used in Step 3
- Keep the test email defaults unless you picked different ones

**Do NOT commit `.env.local`.** Our `.gitignore` blocks it, but double-check with `git status` — it should not appear as a tracked file.

✅ Sixth box checked.

---

## Step 8 — Commit progress (1 minute)

```bash
git add .
git commit -m "Day 1: schema + RLS applied, seed data loaded, PowerSync connected"
git push
```

---

## Done-for-the-day checklist

- [ ] GitHub repo created and initial scaffold pushed
- [ ] Two Supabase Auth users created (`tl@` and `atl@`)
- [ ] Schema migrations applied (8 tables visible in Table Editor)
- [ ] Seed script run (1 bridge, 1 inspection, 11 section assignments)
- [ ] Storage bucket `inspection-photos` created with RLS policies
- [ ] PowerSync instance connected to Supabase, sync rules deployed, diagnostics show correct row counts per user
- [ ] `.env.local` filled in with all secrets
- [ ] Day 1 work committed and pushed

---

## Troubleshooting

**"supabase link" asks for a password I don't have.** Reset it in Supabase Studio → Project Settings → Database → "Reset database password."

**Migration fails with "permission denied to create extension."** You're running as a regular user; try the `supabase db push` which uses the owner role automatically.

**Seed script says `tl@strinteg.test not found in profiles`.** You created the auth user AFTER the migration but the `on_auth_user_created` trigger didn't fire for some reason. Manually run:
```sql
INSERT INTO profiles (id, email, full_name)
SELECT id, email, email FROM auth.users WHERE email IN ('tl@strinteg.test', 'atl@strinteg.test')
ON CONFLICT DO NOTHING;
```

**PowerSync diagnostics shows 0 rows.** Usually an issue with the sync rules YAML or the DB connection not replicating yet. Check that logical replication is enabled on the Supabase database (Project Settings → Database → WAL level = `logical`, which is the default for Supabase projects created after ~2023).

**Something else broken.** Send me:
1. The exact error message (or screenshot)
2. Which step you were on
3. The output of `supabase status` if it's a CLI issue

I'll diagnose within the hour.

---

## What's next — Day 2 preview

Tomorrow we scaffold the React Native app:
- `npx create-expo-app` the mobile directory
- Install PowerSync + Supabase SDKs
- Build a login screen → Supabase Auth
- Wire PowerSync to the authenticated session
- Confirm bridge + inspection rows appear on-device, survive airplane mode

I'll have Day 2 runbook ready by the time you finish Day 1.
