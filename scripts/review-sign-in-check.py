#!/usr/bin/env python3
"""Sign in as App Review will, from a machine Clerk has never seen, and say whether it gets in.

Version 1.0 was rejected (2.1(a), 2026-11-15) because Clerk's Device Trust asked the reviewer for
an e-mailed code. This check takes the demo account App Review will use straight from the
version's App Review Information in App Store Connect (never a copy that could drift), then
signs in the way the app does (ClerkKit: `POST /v1/client/sign_ins` with the e-mail, then
`attempt_first_factor` with the password, `_is_native=true`, the client token carried in
`Authorization`), and reads the athlete's profile with the session's token.

Passes only when the sign-in is complete on the password alone and the account is onboarded.
`needs_client_trust` means Device Trust is on: turn it off before submitting.

Environment: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8 (the App Store Connect API key the TestFlight
workflow uses). Optional: ASC_VERSION (default: the version being prepared or reviewed).
Needs `pyjwt` and `cryptography`. Prints neither the e-mail nor the password.
"""

import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

import jwt

APP_ID = "6815704395"
CLERK_FAPI = "https://clerk.sharpit.app"
API_ORIGIN = "https://api.sharpit.app"
# The SDK's own headers (ClerkKit DependencyContainer); the API version pins the response shape.
CLERK_HEADERS = {
    "Content-Type": "application/x-www-form-urlencoded",
    "clerk-api-version": "2026-08-20",
    "x-mobile": "1",
    "User-Agent": "sharpit-review-check",
}
OPEN_STATES = "PREPARE_FOR_SUBMISSION,DEVELOPER_REJECTED,REJECTED,METADATA_REJECTED,WAITING_FOR_REVIEW,IN_REVIEW"


def fail(message: str) -> None:
    print(f"::error::{message}" if os.environ.get("GITHUB_ACTIONS") else f"FAIL {message}")
    sys.exit(1)


def mask(value: str) -> None:
    if os.environ.get("GITHUB_ACTIONS") and value:
        print(f"::add-mask::{value}")


def http(method: str, url: str, headers: dict, body: dict | None = None):
    data = urllib.parse.urlencode(body).encode() if body is not None else None
    request = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            return response.status, dict(response.headers), json.loads(response.read() or b"{}")
    except urllib.error.HTTPError as error:
        payload = error.read()
        try:
            parsed = json.loads(payload or b"{}")
        except json.JSONDecodeError:
            parsed = {"raw": payload[:200].decode(errors="replace")}
        return error.code, dict(error.headers), parsed


def asc_error(body: dict) -> str:
    errors = body.get("errors") or [{}]
    return errors[0].get("detail") or errors[0].get("title") or "no detail"


def asc_token() -> str:
    key = os.environ["ASC_KEY_P8"].replace("\\n", "\n")
    now = int(time.time())
    claims = {"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"}
    return jwt.encode(claims, key, algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def review_account() -> tuple[str, str, str]:
    headers = {"Authorization": f"Bearer {asc_token()}"}
    query = {"filter[platform]": "IOS", "limit": "10"}
    wanted = os.environ.get("ASC_VERSION")
    if wanted:
        query["filter[versionString]"] = wanted
    else:
        query["filter[appVersionState]"] = OPEN_STATES
    url = f"https://api.appstoreconnect.apple.com/v1/apps/{APP_ID}/appStoreVersions?{urllib.parse.urlencode(query)}"
    status, _, body = http("GET", url, headers)
    if status != 200:
        fail(f"App Store Connect answered {status} when listing versions: {asc_error(body)}")
    if not body.get("data"):
        if wanted:
            fail(f"no App Store version {wanted}")
        print("No version is being prepared or reviewed: nothing to check.")
        sys.exit(0)
    version = body["data"][0]
    label = version["attributes"]["versionString"]
    status, _, body = http("GET", f"https://api.appstoreconnect.apple.com/v1/appStoreVersions/{version['id']}/appStoreReviewDetail", headers)
    if status != 200:
        fail(f"version {label} has no App Review Information (App Store Connect answered {status})")
    attributes = body["data"]["attributes"]
    name, password = attributes.get("demoAccountName") or "", attributes.get("demoAccountPassword") or ""
    mask(name)
    mask(password)
    if not attributes.get("demoAccountRequired") or not name or not password:
        fail(f"version {label}: App Review Information has no demo account (sign-in required, name and password)")
    return label, name, password


def clerk(method: str, path: str, client_token: str | None, body: dict | None = None):
    headers = dict(CLERK_HEADERS)
    if client_token:
        headers["Authorization"] = client_token
    status, response_headers, payload = http(method, f"{CLERK_FAPI}{path}?_is_native=true", headers, body)
    # A native client keeps its client in the token Clerk sends back, as the SDK does.
    token = next((v for k, v in response_headers.items() if k.lower() == "authorization"), None) or client_token
    return status, token, payload


def clerk_error(payload: dict) -> str:
    errors = payload.get("errors") or [{}]
    return errors[0].get("code") or errors[0].get("message") or "unknown"


def sign_in(email: str, password: str) -> str:
    status, client, payload = clerk("POST", "/v1/client/sign_ins", None, {"identifier": email, "locale": "fr-FR"})
    if status != 200:
        fail(f"Clerk refused the e-mail step ({status} {clerk_error(payload)})")
    sign_in_id = payload["response"]["id"]
    factors = [f.get("strategy") for f in payload["response"].get("supported_first_factors") or []]
    if "password" not in factors:
        fail(f"the review account cannot sign in with a password (offered: {', '.join(map(str, factors)) or 'nothing'})")

    status, client, payload = clerk(
        "POST", f"/v1/client/sign_ins/{sign_in_id}/attempt_first_factor", client, {"strategy": "password", "password": password}
    )
    if status != 200:
        fail(f"Clerk refused the password ({status} {clerk_error(payload)}): update App Review Information")
    result = payload["response"]["status"]
    if result == "needs_client_trust":
        fail("Clerk asks for an e-mailed code on a new device (needs_client_trust): turn Device Trust off before submitting")
    if result != "complete":
        fail(f"sign-in stops at '{result}': App Review cannot get past it with a password")

    session_id = payload["response"].get("created_session_id")
    sessions = (payload.get("client") or {}).get("sessions") or []
    session = next((s for s in sessions if s.get("id") == session_id), sessions[0] if sessions else None)
    jwt_token = ((session or {}).get("last_active_token") or {}).get("jwt")
    if not jwt_token:
        status, client, payload = clerk("POST", f"/v1/client/sessions/{session_id}/tokens", client, {})
        jwt_token = payload.get("jwt")
    if not jwt_token:
        fail("sign-in completed but Clerk gave no session token")
    mask(jwt_token)
    return jwt_token


def check_profile(jwt_token: str) -> None:
    headers = {"Authorization": f"Bearer {jwt_token}", "Accept": "application/json", "User-Agent": "sharpit-review-check"}
    status, _, payload = http("GET", f"{API_ORIGIN}/api/v1/athlete-profile", headers)
    if status != 200:
        fail(f"the API refused the review account's session ({status})")
    # As the app reads it (`V1AthleteProfile.needsOnboarding`): the key present and null.
    if '"onboardingCompletedAt": null' in json.dumps(payload):
        fail("the review account is not onboarded: App Review would land in the onboarding")


def main() -> None:
    label, email, password = review_account()
    check_profile(sign_in(email, password))
    print(f"OK version {label}: the App Review account signs in on a new device with its password alone and is onboarded")


if __name__ == "__main__":
    main()
