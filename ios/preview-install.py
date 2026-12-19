"""Update the existing Fridgely preview on one paired iPhone using macOS Keychain."""

import asyncio
import datetime
import hashlib
import http.client
import time
import json
import os
import plistlib
import re
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

from pymobiledevice3.exceptions import PyMobileDevice3Exception
from pymobiledevice3.lockdown import create_using_usbmux
from pymobiledevice3.services.misagent import MisagentService

DATA = Path(__file__).resolve().parent / "DerivedData"
DEVICE = DATA / "preview-tools" / "device"
PREVIEW = "com.fridgely.app.preview"
APP = "Payload/Fridgely.app"


def device_command(device, group, command, *args):
    output = subprocess.check_output([
        "/usr/bin/devicectl", "device", group, command, "--device", device,
        "--timeout", "60", "--quiet", "--json-output", "-", *args,
    ])
    return json.loads(output)["result"]


def installed_preview(device):
    apps = device_command(device, "info", "apps", "--include-all-apps")["apps"]
    previews = [a for a in apps if a["builtByDeveloper"] and
                re.fullmatch(re.escape(PREVIEW) + r"\.[A-Z0-9]{10}", a["bundleIdentifier"])]
    if len(previews) != 1:
        sys.exit("Expected one AltServer-installed Fridgely Preview. Install it once with AltServer first.")
    return previews[0]


async def phone_profiles(udid):
    # Let usbmuxd prefer USB when attached and use the paired Wi-Fi connection otherwise.
    async with await create_using_usbmux(serial=udid, autopair=False) as phone:
        if not phone.paired:
            sys.exit("Unlock your iPhone and trust this Mac first.")
        async with MisagentService(phone) as service:
            return await service.copy_all()


async def signing_material(udid, bundle):
    team = bundle.split(".")[-1]
    app_id = f"{team}.{bundle}"
    identities = subprocess.check_output(
        ["/usr/bin/security", "find-identity", "-v", "-p", "codesigning"], text=True
    )
    fingerprints = set(re.findall(r'\b([0-9A-F]{40}) "(?:Apple Development|iPhone Developer):', identities))
    cache = Path.home() / "Library/Caches/FridgelyPreview/profile.mobileprovision"
    try:
        profiles = await asyncio.wait_for(phone_profiles(udid), timeout=15)
    except (PyMobileDevice3Exception, TimeoutError):
        if not cache.is_file():
            raise
        print("Profile service unavailable. Checking cached preview profile.")
        candidates = [cache.read_bytes()]
        from_phone = False
    else:
        # Prefer the latest renewal. Never cache profiles belonging to other apps.
        candidates = [entry.buf for entry in sorted(profiles, key=lambda p: p.plist["ExpirationDate"], reverse=True)
                      if entry.plist.get("Entitlements", {}).get("application-identifier") == app_id]
        from_phone = True

    for raw in candidates:
        profile = plistlib.loads(subprocess.check_output(["/usr/bin/security", "cms", "-D"], input=raw))
        entitlements = profile["Entitlements"]
        expiry = profile["ExpirationDate"].replace(tzinfo=datetime.timezone.utc)
        if (expiry <= datetime.datetime.now(datetime.timezone.utc)
                or udid not in profile.get("ProvisionedDevices", [])
                or "iOS" not in profile["Platform"]
                or team not in profile["TeamIdentifier"]
                or entitlements.get("application-identifier") != app_id
                or entitlements.get("com.apple.developer.team-identifier") != team):
            continue
        for cert in profile["DeveloperCertificates"]:
            # security find-identity and codesign use the certificate's SHA-1 fingerprint.
            fingerprint = hashlib.sha1(cert).hexdigest().upper()
            if fingerprint in fingerprints:
                print(f"Profile valid until {expiry.astimezone():%Y-%m-%d %H:%M %Z}.")
                if from_phone:
                    try:
                        cache.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
                        with tempfile.TemporaryDirectory(dir=cache.parent) as folder:
                            staged = Path(folder) / cache.name
                            staged.write_bytes(raw)
                            staged.chmod(0o600)
                            staged.replace(cache)
                    except OSError:
                        print("Could not cache the profile. Continuing with the phone copy.")
                return raw, fingerprint
    sys.exit("No valid Fridgely profile matching this iPhone and Mac signing identity. "
             "Renew with AltServer using the same Apple account, then retry.")


def build_number(ipa):
    with zipfile.ZipFile(ipa) as archive:
        info = plistlib.loads(archive.read(f"{APP}/Info.plist"))
    if (info["CFBundleIdentifier"] != PREVIEW or info["CFBundleExecutable"] != "Fridgely"
            or info["CFBundleSupportedPlatforms"] != ["iPhoneOS"]):
        sys.exit("Not a Fridgely iPhone preview. Refusing to sign.")
    return int(info["CFBundleVersion"])


def sign(ipa, folder, bundle, profile, fingerprint):
    with zipfile.ZipFile(ipa) as archive:
        for entry in archive.infolist():
            if entry.filename != "Payload/" and not entry.filename.startswith(APP + "/"):
                sys.exit("Unexpected payload in preview IPA.")
            if ".." in Path(entry.filename).parts or (entry.external_attr >> 16) & 0o170000 == 0o120000:
                sys.exit("Unexpected link or path in preview IPA.")
    subprocess.run(["/usr/bin/ditto", "-x", "-k", ipa, folder], check=True)
    app = folder / APP
    info_path = app / "Info.plist"
    info = plistlib.loads(info_path.read_bytes())
    info["CFBundleIdentifier"] = bundle
    info_path.write_bytes(plistlib.dumps(info, fmt=plistlib.FMT_BINARY))
    (app / "embedded.mobileprovision").write_bytes(profile)
    team = bundle.split(".")[-1]
    entitlements = folder / "preview.plist"
    entitlements.write_bytes(plistlib.dumps({
        "application-identifier": f"{team}.{bundle}",
        "com.apple.developer.team-identifier": team,
        "keychain-access-groups": [f"{team}.{bundle}"],
    }))
    codesign = ["/usr/bin/codesign", "--force", "--sign", fingerprint, "--timestamp=none"]
    for framework in (app / "Frameworks").glob("*.framework"):
        subprocess.run([*codesign, framework], check=True)
    subprocess.run([*codesign, "--entitlements", entitlements, "--generate-entitlement-der", app], check=True)
    subprocess.run(["/usr/bin/codesign", "--verify", "--deep", "--strict", app], check=True)
    print("Local signature verified.")
    return app


def launch_preview(udid, bundle):
    # Only the configured paired phone receives an assistant-only session.
    key = subprocess.run(["/usr/bin/security", "find-generic-password", "-s", "com.fridgely.preview",
                          "-a", "PREVIEW_ACCESS_CODE", "-w"], capture_output=True)
    code = key.stdout.strip().decode()
    token = None
    if not key.returncode and re.fullmatch(r"[a-f0-9]{64}", code):
        connection = http.client.HTTPSConnection("fridgely-api.1hrly.workers.dev", timeout=12)
        try:
            connection.request("POST", "/auth/preview", json.dumps({"code": code}),
                               {"Content-Type": "application/json"})
            response = connection.getresponse()
            if response.status == 200:
                token = json.load(response).get("token")
        except (OSError, http.client.HTTPException, ValueError):
            pass
        finally:
            connection.close()
    if not token:
        print("AI pairing unavailable. Keeping existing iPhone session.")
        device_command(udid, "process", "launch", bundle)
        return

    domain = ["--domain-type", "appDataContainer", "--domain-identifier", bundle]
    with tempfile.TemporaryDirectory() as folder:
        receipt = Path(folder) / "fridgely-paired.txt"
        payload = Path(folder) / "fridgely-pairing.json"
        receipt.write_text("pending")
        payload.write_text(json.dumps({"code": code, "token": token}))
        payload.chmod(0o600)
        for file in (receipt, payload):
            device_command(udid, "copy", "to", *domain, "--source", str(file),
                           "--destination", "tmp/" + file.name)
        device_command(udid, "process", "launch", "--terminate-existing", bundle)
        for attempt in range(10):
            time.sleep(0.5)
            result = Path(folder) / str(attempt)
            device_command(udid, "copy", "from", *domain, "--source", "tmp/" + receipt.name,
                           "--destination", str(result))
            if result.read_text() == "paired":
                listing = device_command(udid, "info", "files", *domain, "--subdirectory", "tmp")
                if payload.name not in json.dumps(listing):
                    print("AI pairing confirmed. Temporary pairing file removed.")
                    return
        sys.exit("AI pairing unconfirmed. Unlock the iPhone and retry --launch.")


def main(mode):
    if mode == "--setup":
        target = os.environ.get("IPHONE_UDID") or "iPhone"
    else:
        target = DEVICE.read_text().strip()
    details = device_command(target, "info", "details")
    hardware = details["hardwareProperties"]
    connection = details["connectionProperties"]
    if not hardware["marketingName"].startswith("iPhone") or connection["pairingState"] != "paired":
        sys.exit("Select a paired iPhone. Connect by USB and trust this Mac for initial pairing.")
    udid = hardware["udid"]
    if mode != "--setup" and udid != target:
        sys.exit("The connected device doesn't match the configured iPhone.")
    current = installed_preview(udid)
    bundle = current["bundleIdentifier"]
    installed = int(current["bundleVersion"])
    print(f"{hardware['marketingName']} ({connection['transportType']}): Fridgely Preview build {installed}.")
    if mode == "--setup":
        asyncio.run(asyncio.wait_for(signing_material(udid, bundle), timeout=20))
        DEVICE.write_text(udid)
        DEVICE.chmod(0o600)
        print("Automatic preview updates enabled for this iPhone.")
        return
    if mode != "--launch":
        if mode == "--update":
            ipa = Path(sys.argv[2])
        else:
            ipas = (DATA / "Previews").glob("[0-9]*/Fridgely-Preview.ipa")
            ipa = max(ipas, key=build_number, default=None)
            if ipa is None:
                sys.exit("No local preview found. Run bash ios/preview.sh --download first.")
        build = build_number(ipa)
        if build < installed:
            sys.exit("Refusing to downgrade the preview on your iPhone.")
        if build != installed or mode != "--update":
            material = asyncio.run(asyncio.wait_for(signing_material(udid, bundle), timeout=20))
            print(f"Signing preview build {build} with macOS Keychain...")
            with tempfile.TemporaryDirectory(dir=DATA) as folder:
                app = sign(ipa, Path(folder), bundle, *material)
                if mode == "--verify":
                    return
                device_command(udid, "install", "app", str(app))
            result = installed_preview(udid)
            if result["bundleIdentifier"] != bundle or int(result["bundleVersion"]) != build:
                sys.exit("Could not confirm the updated preview on the iPhone.")
            print(f"Confirmed build {build} installed.")
    launch_preview(udid, bundle)
    print("Opened Fridgely Preview.")


if __name__ == "__main__":
    try:
        main(sys.argv[1])
    except (PyMobileDevice3Exception, TimeoutError) as error:
        sys.exit(f"Cannot read provisioning profiles ({type(error).__name__}). Unlock the iPhone and check "
                 "Finder > iPhone > General > Show this iPhone when on Wi-Fi, or connect by USB.")
    except subprocess.CalledProcessError as error:
        if error.cmd[0] == "/usr/bin/devicectl":
            sys.exit("iPhone command failed. Unlock the paired phone on the same Wi-Fi network or connect by USB. "
                     "Retry a downloaded build with bash ios/preview.sh --install.")
        sys.exit(f"{Path(error.cmd[0]).name} failed. See the message above.")
    except (OSError, ValueError, KeyError, zipfile.BadZipFile) as error:
        sys.exit(f"Cannot read preview data ({type(error).__name__}). Check the download and device setup.")
