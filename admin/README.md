# Codynest POS — License admin

One page (`index.html`) for creating and managing licenses, hosted on Firebase
Hosting. Everything here runs on Firebase's free plan.

## How licensing works

- Each license is **signed** with a private Ed25519 key. The app has the
  matching public key (`lib/data/services/license_certificate.dart`) and refuses
  any license that isn't signed with it, so nobody can create or change a
  license by editing the database or the phone's storage.
- The private key file lives only on your computer. Load it into the admin
  page once per browser (Signing key page). It's stored in the browser and
  never uploaded.
- **Firestore rules** (`firestore.rules`) let only the admin account list and
  edit licenses. The app can read one license by its key and change only its
  list of phones, never past the limit.

## One-time setup

1. **Turn on Google sign-in.** Firebase console → Authentication → Sign-in
   method → Google → Enable.
2. **Check the admin email.** It's `hqazi62@gmail.com` in both
   `firestore.rules` (`isAdmin`) and `index.html` (`ADMIN_EMAILS`). Change
   both if you use another Google account.
3. **Deploy** from this folder:
   ```sh
   firebase deploy --only firestore:rules,hosting
   ```
   The rules close everything in the project except `licenses` and
   `trial_devices`. If anything else uses this Firebase project, add its
   rules to `firestore.rules` before deploying.
4. **Load the signing key.** Open the admin page → Signing key → Choose file →
   `codynest-license-signing-key.pem`.
5. **Sign or delete old licenses.** Licenses made before signing appear as
   "Unsigned"; sign them on the Signing key page, or delete test ones.

## Keep the key safe

Back up `codynest-license-signing-key.pem` somewhere private (a password
manager or an encrypted drive). Never commit it or send it to anyone.
If it's lost, nobody can sign new licenses until a new key is made and a new
app version with the new public key is released. If it leaks, anyone could
make licenses: make a new key and release a new app version.

## Testing the rules locally

The rules can be tested against the Firestore emulator (needs Java) with
`@firebase/rules-unit-testing`, using a `demo-` project id so nothing touches
the real database.
