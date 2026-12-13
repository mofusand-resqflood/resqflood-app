# ResQFlood Administrator Guide: Member Pre-Registration & Management

Public self-registration is disabled for First Responders. Only an active **Administrator** (`role = 'admin'`) can pre-register responder accounts, reset PINs, or deactivate members through the `admin_create_member` Supabase Edge Function.

---

## Security Rules
- **Server-Side Privileged Operations:** All member mutations run inside `supabase/functions/admin_create_member/index.ts` using `SUPABASE_SERVICE_ROLE_KEY`. Never expose the service role key in the Flutter client app.
- **Hashed PIN Storage:** Member 6-digit PINs are salted with a 16-byte cryptographic random salt and hashed with **PBKDF2-HMAC-SHA256** (100,000 iterations). Plaintext PINs are never stored in `public.responder_members` and never written to server logs.
- **Strict Role Enforcement:** The Edge Function verifies the caller's JWT and confirms `is_active = true` and `role = 'admin'` before executing any action.

---

## 1. Pre-Register a New Member (`action: "create"`)

1. Sign in as an active **Administrator** to obtain your Bearer JWT (`<ADMIN_JWT>`).
2. Send a `POST` request to `/functions/v1/admin_create_member`:

~~~bash
curl -X POST "https://<PROJECT_REF>.supabase.co/functions/v1/admin_create_member" \
  -H "Authorization: Bearer <ADMIN_JWT>" \
  -H "apikey: <SUPABASE_ANON_KEY>" \
  -H "Content-Type: application/json" \
  -d '{
    "action": "create",
    "station_id": "BBP-SHAH-ALAM",
    "member_id": "FR-104",
    "role": "first_responder",
    "full_name": "Ahmad bin Zulkifli",
    "pin": "482910"
  }'
~~~

### Required Fields
- `station_id`: Station identifier (normalized to uppercase, e.g., `BBP-SHAH-ALAM`).
- `member_id`: Unique member ID within that station (e.g., `FR-104`).
- `role`: Either `"first_responder"` or `"admin"`.
- `pin`: Exactly **6 numeric digits** (`000000`–`999999`).
- `full_name` *(optional)*: Display name stored in `public.profiles`.

3. Share the assigned **Station ID**, **Member ID**, and temporary **6-digit PIN** securely with the responder out-of-band.

---

## 2. Reset a Member's PIN (`action: "reset_pin"`)

If a responder forgets their PIN or requires a credential rotation:

~~~bash
curl -X POST "https://<PROJECT_REF>.supabase.co/functions/v1/admin_create_member" \
  -H "Authorization: Bearer <ADMIN_JWT>" \
  -H "apikey: <SUPABASE_ANON_KEY>" \
  -H "Content-Type: application/json" \
  -d '{
    "action": "reset_pin",
    "station_id": "BBP-SHAH-ALAM",
    "member_id": "FR-104",
    "pin": "739104"
  }'
~~~

This generates a new random salt and overwrites `pin_salt` and `pin_hash` in `public.responder_members`.

---

## 3. Deactivate a Member (`action: "deactivate"`)

When a responder leaves a station or is suspended:

~~~bash
curl -X POST "https://<PROJECT_REF>.supabase.co/functions/v1/admin_create_member" \
  -H "Authorization: Bearer <ADMIN_JWT>" \
  -H "apikey: <SUPABASE_ANON_KEY>" \
  -H "Content-Type: application/json" \
  -d '{
    "action": "deactivate",
    "station_id": "BBP-SHAH-ALAM",
    "member_id": "FR-104"
  }'
~~~

### What Deactivation Does
- Sets `is_active = false` and records `deactivated_at` in `public.responder_members`.
- Bans the corresponding `auth.users` account so the member can no longer sign in or refresh sessions.
- Administrators cannot deactivate their own account.