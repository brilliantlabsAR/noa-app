# Authentication — Django REST API

The Flutter app authenticates against the Django backend set in `.env` (`API_BASE_URL`, read by `NoaEnvConstants.apiBaseUrl` in `lib/core/constants/noa_env_constants.dart`; see [SETUP.md](SETUP.md)). Route paths in `ApiEndpoints` already include the `/api/` prefix.

## Flows

| Method    | Endpoints                                                    | Client                               |
| --------- | ------------------------------------------------------------ | ------------------------------------ |
| Email OTP | `POST /api/auth/login/email/` → `POST /api/auth/otp/verify/` | `AuthRepository`, login UI           |
| Google    | `POST /api/auth/login/google/`                               | `AuthRepository`                     |
| Apple     | `POST /api/auth/login/apple/`                                | `AuthRepository` (iOS Sign in with Apple) |
| Refresh   | `POST /api/auth/token/refresh/`                              | `AuthInterceptor` (automatic on 401) |
| Logout    | `POST /api/auth/logout/`                                     | `AuthRepository`                     |
| Email verify | `GET/POST /api/auth/email/verification/*`                 | `AuthRepository`, Account Settings   |

Successful login returns JWT access + refresh tokens and a user profile. Tokens are stored in `SecureTokenStorage` (Keychain / Keystore). Non-sensitive flags use `AppStorage` (MMKV).

## Single-login sessions

The backend allows one active login session per user (`session_version` on JWT).

- `POST /api/auth/login/email/` returns **201** or **202** (`otp_sent`). Both are success; the app continues to OTP entry either way.
- Verifying OTP (or OAuth login) invalidates previous refresh tokens.
- The **previous device** is not notified at OTP time. On its next authenticated API call it gets **401**, then attempts refresh. If refresh also fails (replaced session / 401/403), tokens are cleared and that device is logged out immediately with *Signed in on another device*. Only the new login remains signed in.
- **Important:** access-token expiry alone must still refresh successfully — never logout on access 401 before refresh fails.
- Transient refresh network/timeout failures do **not** force logout; the session is kept and the next call can retry refresh.
- After logout or a successful login token save, `AccessTokenRefresher.clearAuthExpiredLatch()` resets so a later session replace can force-logout again (the refresher is long-lived).

## Email verification

Gate the Settings CTA from profile `emailVerified` on `/users/me/` (false for Apple private-relay addresses and other addresses the server cannot verify). Do **not** call `GET .../verification/status/` just to decide whether to show the button.

Flow when `emailVerified == false`: **Account Settings → Verify email** → bottom sheet → `POST .../request/` → OTP → `POST .../verify/` → profile/plan refresh.

## Session lifecycle

1. User completes OTP or OAuth → `AuthRepository` saves tokens and profile.
2. `AppStateManager` maps profile → `NoaUser` via `noaUserFromProfile` and sets `authStatus`.
3. Every API call: `AuthInterceptor` attaches `Authorization: Bearer <access>`.
4. On 401: refresh once, retry; if refresh fails with auth/session-replaced → clear tokens and logout immediately (toast when session was replaced). Network-only refresh failures keep the session.
5. Logout: call `/api/auth/logout/`, clear secure storage, reset `AppState`.

## User identity

- **Canonical user id:** `currentUserIdProvider` (`lib/features/profile/providers/user_profile_provider.dart`) — from JWT profile / `AppState.userId`.
- **Profile:** `GET/PATCH /api/users/me/` via `ProfileRepository`.
- **Account delete:** `DELETE /api/users/me/`.

Do not use email as a document id; use the profile user id from the API.

## Related code

| Area              | Location                                                  |
| ----------------- | --------------------------------------------------------- |
| HTTP client       | `lib/core/api/api_client.dart`                            |
| Auth API          | `lib/core/api/repositories/auth_repository.dart`          |
| Endpoints         | `lib/core/api/endpoints.dart`                             |
| App orchestration | `lib/core/state/app_state_manager.dart`                   |
| LiveKit token     | `LiveKitRepository` → `POST /api/token/livekit/generate/` |

## Environment

- **`.env`** (see `.env.template`, bundled into every build, public config only): `API_BASE_URL` (the Django origin), `MINIAPP_SHARE_BASE_URL` and the Google OAuth client ids. `ApiClient` reads `NoaEnvConstants.apiBaseUrl` at startup.


## Billing

Plans, purchases and quota are described in [BILLING.md](BILLING.md).

## Further reading

- REST client layer: [API_CLIENT.md](API_CLIENT.md)
- Mini-apps: [MINI_APPS.md](MINI_APPS.md)
