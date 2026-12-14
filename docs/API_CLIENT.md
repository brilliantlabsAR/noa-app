# API Client

The app talks to a Django REST backend over HTTPS with JWT auth. This page
covers the client side: the HTTP client, its interceptors, token storage and
refresh, local MMKV storage, and the repositories that call the API.

Feature flows live in [Auth.md](Auth.md) and
[MINI_APPS.md](MINI_APPS.md).

## Server host

`API_BASE_URL` is set in `.env` (see [SETUP.md](SETUP.md)).
`NoaEnvConstants.load()` loads `.env`, and
`NoaEnvConstants.apiBaseUrl` returns the URL with a trailing `/`
(`lib/core/constants/noa_env_constants.dart`). No server host is hardcoded in
source.

Do not add `/api` to `API_BASE_URL`. Every path in `ApiEndpoints`
(`lib/core/api/endpoints.dart`) already starts with `/api/`.

## ApiClient

`lib/core/api/api_client.dart` wraps Dio. It has typed `get`, `post`, `put`,
`patch` and `delete` methods plus `getPaginated` for
`{"count", "next", "results"}` list responses. Each returns an
`ApiResponse<T>`, so callers do not catch `DioException`.

Defaults come from `lib/core/api/api_constants.dart`: JSON headers, 15 s
connect and send timeouts, 30 s receive timeout.

Get the client with `ref.read(apiClientProvider)`
(`lib/core/api/api_provider.dart`). The provider also wires the auth-expired
callback: it shows a warning when the session was replaced by another login
or the account is suspended, then calls `AppStateManager.logout()`.

### ApiResponse

`lib/core/api/api_response.dart`:

```dart
sealed class ApiResponse<T> { ... }
class ApiSuccess<T> extends ApiResponse<T> { final T data; }
class ApiError<T> extends ApiResponse<T> { final ApiException exception; }
```

Helpers: `dataOrThrow`, `dataOrNull`, `map`. `ApiException` carries an
`ApiExceptionType` (`network`, `timeout`, `server`, `auth`, `validation`,
`forbidden`, `notFound`, `cancelled`, `unknown`), the status code, the server
`errorCode` and any field errors.

### Plain Dio

`lib/core/api/plain_dio.dart` exports `plainDio`, a shared Dio with no base
URL and no interceptors. Use it for third-party hosts, signed media URLs and
user-set mini-app endpoints, so no JWT is sent to a foreign host.

## Interceptors

Dio runs interceptors in list order for requests, responses and errors. The
order set in `ApiClient`:

```
AppBuildInterceptor -> ConnectivityInterceptor -> AuthInterceptor
  -> SanitizedDioLogger (debug builds only) -> RetryInterceptor -> ErrorInterceptor
```

All live in `lib/core/api/interceptors/`.

- **`AppBuildInterceptor`** adds `X-App-Build` (build number) and
  `X-App-Platform` (`ios` or `android`) so the server can gate features by
  build. The realtime socket sends the same headers.
- **`ConnectivityInterceptor`** rejects a request at once with
  `ApiException.network` when the OS reports no network. Public auth paths are
  never blocked.
- **`AuthInterceptor`** attaches `Authorization: Bearer <access token>` from
  `SecureTokenStorage`. It skips `ApiConstants.publicEndpoints` (email OTP,
  Google, Apple, token refresh and verify, app version check) and requests
  that set the `callerOwnsAuth` extra. On a 401 it refreshes the token and
  retries the request once. See [Token refresh](#token-refresh).
- **`SanitizedDioLogger`** logs method, path, sanitized request payload,
  status and duration with `debugPrint`. It never logs response bodies and is
  only added when `kDebugMode` is true.
- **`RetryInterceptor`** retries `GET` and `HEAD` only, up to 3 times, with
  1 s, 2 s, 4 s backoff (or the `Retry-After` header). It retries connection
  errors, connect or send timeouts, and 500, 502, 503, 504. It never retries
  `POST` or other writes, receive timeouts, cancelled requests or 4xx.
- **`ErrorInterceptor`** turns every `DioException` into an `ApiException`. It
  reads `detail`, `message` or `error` for the message, `errorCode` or `code`
  for the code, and `details` or top-level field lists
  (`{"field": ["error"]}`) for field errors.

## Token refresh

`AccessTokenRefresher` (`lib/services/auth/access_token_refresher.dart`) owns
refresh. `ApiClient` gives it a separate bare Dio with no interceptors, so a
refresh cannot deadlock the main pipeline.

- **Reactive (401):** `AuthInterceptor` calls `refreshAccessToken()`, which
  posts `{"refresh": <token>}` to `/api/auth/token/refresh/`, saves the new
  access token, refresh token and expiry, then retries the original request.
- **Proactive:** `ensureFreshAccessToken()` refreshes when the access token is
  within 5 minutes of expiry. The realtime socket uses it before connecting.
- **Single flight:** concurrent 401s wait on one in-flight refresh through a
  `Completer`.
- **iOS:** the refresh runs inside a background task, because the server
  rotates the refresh token on each call and the new one must be saved.
- **Failure:** a 401 or 403, a replaced session or a suspended account clears
  the tokens and fires the auth-expired callback once. Network errors, timeouts
  and 5xx keep the session so the app can try again later.
- A 401 whose body has `errorCode: account_suspended` logs out at once without
  a refresh.

## Local storage

| Store | File | Backing | Holds |
|-------|------|---------|-------|
| `SecureTokenStorage` | `lib/core/storage/secure_token_storage.dart` | `flutter_secure_storage` (iOS Keychain, Android Keystore) | access token, refresh token, token expiry, user id, optional user-supplied realtime voice API key |
| `AppStorage` | `lib/core/storage/app_storage.dart` | MMKV default instance, AES-256 encrypted | app preferences, session flag, cached profile, caches |
| `MmkvCryptKeyStore` | `lib/core/storage/mmkv_crypt_key_store.dart` | `flutter_secure_storage` | the MMKV encryption key |

### SecureTokenStorage

Main methods: `saveTokens`, `getAccessToken`, `getRefreshToken`,
`getTokenExpiresAt`, `saveUserId`, `getUserId`, `hasSession` and
`clearTokens`. `hasSession()` is true when a refresh token is stored. Expiry is
not checked there; an expired access token is handled by refresh.

On iOS the Keychain items use `first_unlock_this_device`. Before the first
unlock after a reboot the Keychain cannot be read
(`isKeychainUnavailable`); callers treat that as "not yet", never as logged
out.

### AppStorage (MMKV)

`AppStorage.init()` runs once at startup, before `runApp`. It opens the MMKV
default instance encrypted with a key from `MmkvCryptKeyStore`. An older
plaintext file is encrypted in place on first launch. Access it with
`AppStorage.instance`: typed `get`/`set` for `String`, `int`, `bool` and
`double`, plus JSON helpers, `containsKey`, `delete` and `deleteByPrefix`.
Key names live in `lib/core/storage/storage_keys.dart`.

Built on top of it:

- `UserPrefs` (`lib/core/utils/user_prefs.dart`): typed app preferences.
- `AuthSessionStore` (`lib/core/storage/auth_session_store.dart`): the
  synchronous logged-in flag and cached user id read at cold start. At launch
  `reconcileWithSecureStorage` clears Keychain tokens left over from an
  uninstall, since iOS keeps the Keychain while MMKV is wiped.
- `CachedUserProfileStore` and `CachedUserIdentityStore`: the current user's
  profile for a fast cold start.

JWTs are only kept in `SecureTokenStorage`, never in MMKV.

## Session state

`lib/core/state/app_state_manager.dart` (`AppStateManager`) owns login state.
`restoreSession()` checks the MMKV session flag, then the stored refresh
token, then loads `GET /api/users/me/`. `logout()` clears the session and
tokens and resets per-user providers through
`lib/core/state/user_scope_registry.dart`.

## Repositories

Repositories in `lib/core/api/repositories/` wrap the REST calls. Most extend
`BaseRepository` (`lib/core/api/base_repository.dart`) and use `ApiClient`.
Each has a Riverpod `Provider`.

| Repository | Covers |
|------------|--------|
| `AuthRepository` | email OTP, Google and Apple login, email verification, logout. Uses the `ApiClient` Dio directly and stores tokens on login |
| `ProfileRepository` | `GET` and `PATCH /api/users/me/`, onboarding, account delete |
| `ProgramsRepository` | program list, create, detail, publish, duplicate, version, mini-app requests |
| `ProgramsApiRepository` | program nodes, connections, node execute, program delete |
| `ProgramWebhooksRepository` | program webhook URLs |
| `ProgramCloudAudioRepository` | mini-app cloud speech-to-text and text-to-speech |
| `ApiKeysRepository` | user API keys for program integrations |
| `GameRepository` | NPC, invite and PvP game endpoints |
| `GameMapRepository` | map job requests over HTTP when the realtime socket is not ready |
| `EvolutionRepository` | evolution endpoints |
| `FriendsRepository` | friends, user discovery, location |
| `NotificationsRepository` | mark read, delete, restore saved game invites |
| `PrefsRepository` | agent preference catalog |
| `SafetyRepository` | report, block, support |
| `LiveKitRepository` | LiveKit room tokens |
| `DevicesRepository` | push token register and unregister |
| `AppUpdateRepository` | public app version check (no auth) |

All endpoint paths are in `lib/core/api/endpoints.dart`. Auth examples:

- `POST /api/auth/login/email/` sends an OTP to the email.
- `POST /api/auth/otp/verify/` returns tokens and the profile.
- `POST /api/auth/login/google/` and `POST /api/auth/login/apple/`.
- `POST /api/auth/token/refresh/` returns a new access token and a rotated
  refresh token.
