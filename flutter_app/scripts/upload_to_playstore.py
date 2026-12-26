"""Automated Google Play Store .aab uploader using Google Play Android Publisher API v3.

Prerequisites (one-time in Google Play Console):
  1. Create your app in Play Console and manually upload the very first .aab once
     (Google Play requires initial app creation in the Console UI).
  2. In Play Console -> Setup -> API access (or Google Cloud IAM), create a
     Service Account with 'Release manager' permission and download its JSON key.

Usage:
  python scripts/upload_to_playstore.py --service-account path/to/play-key.json --track alpha
"""

from __future__ import annotations

import argparse
import base64
import json
import sys
import time
from pathlib import Path

import requests
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding


PACKAGE_NAME = "in.brightpath.coachingattendance"
DEFAULT_AAB = Path(__file__).resolve().parent.parent / "build" / "app" / "outputs" / "bundle" / "release" / "app-release.aab"
SCOPE = "https://www.googleapis.com/auth/androidpublisher"


def _b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def get_access_token(sa_info: dict) -> str:
    now = int(time.time())
    header = _b64url(json.dumps({"alg": "RS256", "typ": "JWT"}).encode("utf-8"))
    claim = _b64url(
        json.dumps(
            {
                "iss": sa_info["client_email"],
                "scope": SCOPE,
                "aud": sa_info.get("token_uri", "https://oauth2.googleapis.com/token"),
                "iat": now,
                "exp": now + 3600,
            }
        ).encode("utf-8")
    )
    signing_input = f"{header}.{claim}".encode("ascii")

    private_key = serialization.load_pem_private_key(
        sa_info["private_key"].encode("utf-8"),
        password=None,
    )
    signature = private_key.sign(signing_input, padding.PKCS1v15(), hashes.SHA256())
    assertion = f"{header}.{claim}.{_b64url(signature)}"

    resp = requests.post(
        sa_info.get("token_uri", "https://oauth2.googleapis.com/token"),
        data={
            "grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer",
            "assertion": assertion,
        },
        timeout=30,
    )
    resp.raise_for_status()
    return resp.json()["access_token"]


def upload_aab(
    service_account_path: Path,
    aab_path: Path,
    package_name: str,
    track: str,
    status: str,
) -> None:
    if not service_account_path.is_file():
        raise FileNotFoundError(f"Service account JSON not found: {service_account_path}")
    if not aab_path.is_file():
        raise FileNotFoundError(f"AAB bundle not found: {aab_path}")

    sa_info = json.loads(service_account_path.read_text(encoding="utf-8"))
    token = get_access_token(sa_info)
    headers = {"Authorization": f"Bearer {token}"}
    base_api = f"https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{package_name}"

    print(f"[1/4] Creating Play Console edit for {package_name}...")
    edit_resp = requests.post(f"{base_api}/edits", headers=headers, json={}, timeout=30)
    edit_resp.raise_for_status()
    edit_id = edit_resp.json()["id"]

    print(f"[2/4] Uploading {aab_path.name} ({aab_path.stat().st_size // (1024 * 1024)} MB)...")
    upload_url = (
        f"https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications/"
        f"{package_name}/edits/{edit_id}/bundles?uploadType=media"
    )
    with aab_path.open("rb") as f:
        bundle_resp = requests.post(
            upload_url,
            headers={**headers, "Content-Type": "application/octet-stream"},
            data=f,
            timeout=300,
        )
    bundle_resp.raise_for_status()
    version_code = bundle_resp.json()["versionCode"]
    print(f"      Uploaded versionCode: {version_code}")

    print(f"[3/4] Assigning versionCode {version_code} to track '{track}' ({status})...")
    track_resp = requests.put(
        f"{base_api}/edits/{edit_id}/tracks/{track}",
        headers=headers,
        json={
            "track": track,
            "releases": [
                {
                    "versionCodes": [str(version_code)],
                    "status": status,
                }
            ],
        },
        timeout=30,
    )
    track_resp.raise_for_status()

    print("[4/4] Committing edit...")
    commit_resp = requests.post(f"{base_api}/edits/{edit_id}:commit", headers=headers, timeout=30)
    commit_resp.raise_for_status()
    print(f"Done! {package_name} (versionCode {version_code}) published to '{track}'.")


def main() -> int:
    parser = argparse.ArgumentParser(description="Upload Android App Bundle (.aab) to Google Play Console.")
    parser.add_argument("--service-account", required=True, type=Path, help="Path to Google Play Service Account JSON key")
    parser.add_argument("--aab", default=DEFAULT_AAB, type=Path, help="Path to app-release.aab")
    parser.add_argument("--package", default=PACKAGE_NAME, help="Android applicationId")
    parser.add_argument(
        "--track",
        default="alpha",
        choices=["internal", "alpha", "beta", "production"],
        help="Play Console track (alpha = Closed Testing)",
    )
    parser.add_argument(
        "--status",
        default="completed",
        choices=["completed", "draft", "inProgress", "halted"],
        help="Release status (use 'draft' if app is still in draft in Play Console)",
    )
    args = parser.parse_args()

    try:
        upload_aab(args.service_account, args.aab, args.package, args.track, args.status)
        return 0
    except requests.HTTPError as exc:
        print(f"Play API error ({exc.response.status_code}): {exc.response.text}", file=sys.stderr)
        return 1
    except Exception as exc:
        print(f"Error: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
