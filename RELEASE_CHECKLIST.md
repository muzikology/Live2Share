Release checklist for Live2Share

**Release gates — Johannesburg pilot**

- **Local verification:** Use an isolated PostgreSQL database, set `DATABASE_URL`, run `npm run db:migrate`, start the API with `npm run dev`, then run `npm run test:integration:full` and `flutter test`. The API suite creates demo accounts and listings; never run it against production. The live-API Flutter smoke test also writes fixtures: `flutter test --dart-define=LIVE_API_SMOKE=true --name "Flutter can log in" test\widget_test.dart`.
- **Invite-only staging:** Deploy the API and Flutter web app to separate HTTPS staging origins; set `API_BASE_URL` to the staging API including `/api`. Verify allowed origins, transactional email, persistent image storage, backups, logs, and the tenant and landlord journeys on real devices. Review any existing database initialized with `db:push` before applying recorded migrations. Legacy listings receive draft status; explicitly review and publish those intended to go live.
- **Store testing:** Use the same staging API for a signed Android AAB on Play internal testing and an iOS build on TestFlight. Confirm release signing, consistent bundle IDs, store privacy/data-safety declarations, and account deletion before submitting for public review.
- **Public pilot:** Ship reporting, blocking, moderation and suspension workflows, 18+ onboarding, listing authorisation, private address sharing, and safe viewing coordination before opening discovery to strangers. Have South African privacy/legal counsel review the POPIA, rental and anti-discrimination requirements. Scores describe matching preferences, not trust or identity.
- **Intentionally later:** Dedicated property sales, groups and couples, paid visibility, identity-provider integration, and AI explanations are not required for the initial rentals-and-roommates pilot.

1. Secrets & env
   - Ensure `JWT_SECRET` is set to a strong value in production.
   - Configure SMTP credentials (`SMTP_HOST`, `SMTP_PORT`, `SMTP_USER`, `SMTP_PASS`, `FROM_EMAIL`) if email delivery is required.
   - Set `DATABASE_URL` to the production DB and verify connectivity.

2. Android
   - Update `android/app/build.gradle.kts` `applicationId` to your production package id.
   - Configure a release signing keystore and update `signingConfigs`.
   - Update Play Store listing and upload signed AAB.

3. iOS
   - Configure provisioning profiles, App ID, and signing certificates.
   - Update `CFBundleIdentifier` in Xcode project to production bundle id.
   - Build and archive in Xcode, upload to App Store Connect.

4. Server
   - Apply and verify versioned Drizzle migrations in staging before running `npm run db:migrate` against production.
   - Set environment variables securely (use Vault/Secrets Manager).
   - Configure process manager (pm2/systemd) and reverse proxy (nginx).

5. CI/CD
   - Ensure CI runs lint, tests, and migrations where applicable.
   - Add healthchecks and deployment steps to pipeline.
   - Add integration tests for image upload and reviews to CI test matrix.
   - Ensure image cleanup policy (retention limits) is defined and enforced.

6. Post-release
   - Monitor logs and errors for first 48 hours.
   - Verify user signup, login, password reset, listings creation, image uploads, and payments (if enabled).

Checklist Commands
- Run migrations: `npm run db:migrate` (`db:push` is for disposable development databases)
- Seed DB for staging: `npm run db:seed`
- Run full Node integration tests: `npm run test:integration:full`
- Run Flutter integration tests locally: `flutter test integration_test/flutter_app_test.dart`

SMTP & Email
- Ensure SMTP credentials are set in staging: `SMTP_HOST`, `SMTP_PORT`, `SMTP_USER`, `SMTP_PASS`, `FROM_EMAIL`.
- Verify with `npm run test:integration:smtp` in staging before enabling production email sending.

Security
- Ensure `JWT_SECRET` is stored in secrets manager and rotated regularly.
- Remove development token fallback (already enforced: tokens not returned in production).

CI/CD
- Cache dependencies for faster runs (implemented).
- Upload integration artifacts for debugging (implemented).

Deployment
- Configure actual deployment commands in the `staging_deploy` job in `.github/workflows/integration.yml`.
- Ensure staging SSH/deploy secrets are added to repository secrets before enabling deploy job.

Staging deploy secrets
- Add these GitHub Secrets for the staging deploy job to function:
   - `STAGING_HOST` — staging server host or IP
   - `STAGING_USER` — SSH user on the staging server
   - `STAGING_PATH` — target path on the remote server (e.g. `/var/www/live2share`)
   - `STAGING_SSH_PRIVATE_KEY` — SSH private key for `STAGING_USER`
   - Optional: `STAGING_SSH_PORT` — SSH port (defaults to `22` in the workflow)

The CI will rsync the repository to `$STAGING_PATH` and run remote commands: `npm ci`, `npm run build`, then reload or start the process with `pm2`.

GCP Cloud Run deploy
- If you choose Cloud Run, add these GitHub Secrets:
   - `GCP_SA_KEY` — JSON service account key (full JSON content)
   - `GCP_PROJECT_ID` — GCP project id
   - `GCP_REGION` — Cloud Run region (e.g. `us-central1`)
   - `CLOUD_RUN_SERVICE` — Cloud Run service name (e.g. `live2share`)

The CI will use Cloud Build to build and push an image to `gcr.io/$GCP_PROJECT_ID/live2share:$GITHUB_SHA`, then deploy it to Cloud Run.

Adding secrets via GitHub CLI
- You can add the required repository secrets quickly using the GitHub CLI. Example interactive commands:

   - Bash helper (interactive):
      - Run: `./.github/scripts/set-gh-secrets.sh`

   - PowerShell helper (interactive):
      - Run: `./.github/scripts/set-gh-secrets.ps1`

   - Manual single secret (example):
      - `gh secret set SMTP_HOST --body "smtp.office365.com"`

Notes:
- Ensure `gh auth login` is done and you have admin access to the repo before running the scripts.
- The scripts call `gh secret set` and store values securely in GitHub.

Microsoft Graph (Azure) mail configuration
- Recommended for org accounts or when MFA/app-passwords are not desirable. Steps:
   1. Register an app in Azure AD: https://portal.azure.com -> Azure Active Directory -> App registrations -> New registration.
   2. Add the `Mail.Send` application permission under API permissions and grant admin consent for the tenant.
   3. Create a client secret under Certificates & secrets and copy the secret value.
   4. Add the following repository secrets via `gh` or the GitHub UI:
       - `MS_CLIENT_ID` — App (client) ID
       - `MS_CLIENT_SECRET` — Client secret
       - `MS_TENANT_ID` — Directory (tenant) ID
       - `MS_SENDER_EMAIL` — The user mailbox to send from (e.g. `service@yourdomain.com`). The app needs permission to send as this user.

The server will try SMTP first (if configured), then Microsoft Graph (if configured), then fall back to printing tokens in non-production.

Notes
- Password reset tokens are short-lived (1h). In production tokens are emailed and not returned in API responses.
- Always rotate secrets if leakage is suspected.
