# Approve a Pledge for the Demo (RQF-429)

The First Responder app has no approval screen for pledges yet. For the demo,
approve the pledge in the Supabase dashboard. The shelter manager's
**My Pledges** screen changes by itself, with no refresh.

| Shown in the app | `aid_pledges.status` | Set by |
|------------------|----------------------|--------|
| Offered | `pledged` | The manager sends the pledge |
| Accepted | `in_transit` | You, in the dashboard (steps below) |
| Delivered | `delivered` | The database, when proof of delivery is saved |

`Accepted` is stored as `in_transit` because the table only allows `pledged`,
`in_transit`, `delivered` and `cancelled`. Typing `accepted` gives an error.

## Before the demo

Run `supabase/migrations/20261224010000_rqf429_pledge_delivered.sql` once on
the Supabase project.

## 1. Offered

1. Sign in as Shelter Manager (see `test-accounts.md`).
2. Tap **+**, fill in the form and register the pledge.
3. On **Home**, tap **Active Pledges**. The pledge shows **Offered**.
   Keep this screen open.

## 2. Accepted

1. Open the Supabase dashboard, then **Table Editor**, then `aid_pledges`.
2. Find the pledge (the newest `created_at`).
3. Change `status` from `pledged` to `in_transit` and save.
4. The chip on the phone changes to **Accepted**.

## 3. Delivered

When the proof of delivery form is built, saving it does this step. It must
save a `deliveries` row with `status = 'received'` and the pledge's ID in
`aid_pledge_id`.

Until then, open **SQL Editor** in the dashboard, replace `PLEDGE_ID` with the
`id` of the pledge, and run:

```sql
INSERT INTO public.deliveries
  (organisation_id, shelter_id, aid_pledge_id, quantity, status, received_at, created_by)
SELECT organisation_id, shelter_id, id, quantity, 'received', now(), created_by
FROM public.aid_pledges
WHERE id = 'PLEDGE_ID';
```

The chip on the phone changes to **Delivered**.
