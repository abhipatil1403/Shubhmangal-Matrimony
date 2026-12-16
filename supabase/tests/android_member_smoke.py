"""Drive the opt-in debug APK on an isolated English-language emulator."""

import argparse
import re
import secrets
import shlex
import subprocess
import time
import xml.etree.ElementTree as ET
from pathlib import Path
from urllib.parse import urlencode

import auth_mail_smoke


APP = "com.shubhmangalmatrimony.app"
UI_XML = "/sdcard/shubhmangal-member-smoke.xml"


class Device:
    def __init__(self, serial, photos=False):
        self.serial = serial
        self.app = APP + (".photos" if photos else "")

    def adb(self, *args):
        return subprocess.check_output(["adb", "-s", self.serial, *args], stderr=subprocess.DEVNULL,
                                       timeout=35).decode(errors="replace")

    def shell(self, command):
        return self.adb("shell", command)

    def node(self, label, last=False, attempts=6, editor=False):
        labels = (label,) if isinstance(label, str) else label
        for _ in range(attempts):
            try:
                dump = self.shell(f"rm -f {UI_XML}; uiautomator dump --compressed {UI_XML} >/dev/null; cat {UI_XML}")
                root = ET.fromstring(dump)
                matches = [n for n in root.iter("node") if n.get("text") in labels or n.get("content-desc") in labels]
                if matches:
                    match = matches[-1] if last else matches[0]
                    if not editor:
                        return match
                    parents = {child: parent for parent in root.iter() for child in parent}
                    while match in parents and match.get("class") != "android.widget.EditText":
                        match = parents[match]
                    if match.get("class") == "android.widget.EditText":
                        return match
                system_wait = next((n for n in root.iter("node") if n.get("text") == "Wait"), None)
                if system_wait is not None and any("isn't responding" in n.get("text", "") for n in root.iter("node")):
                    self.tap_node(system_wait)
            except (subprocess.SubprocessError, ET.ParseError):
                pass
            time.sleep(1)
        raise RuntimeError(f"Expected Android control was unavailable: {label}")

    def tap_node(self, node):
        left, top, right, bottom = map(int, re.findall(r"\d+", node.attrib["bounds"]))
        self.shell(f"input tap {(left + right) // 2} {(top + bottom) // 2}")
        time.sleep(0.7)

    def tap(self, label, last=False):
        self.tap_node(self.node(label, last))

    def scroll_to(self, label):
        sizes = re.findall(r"(\d+)x(\d+)", self.shell("wm size"))
        width, height = map(int, sizes[-1])
        for _ in range(7):
            try:
                return self.node(label, attempts=1)
            except RuntimeError:
                self.shell(f"input swipe {width // 2} {height * 3 // 4} {width // 2} {height // 3} 350")
        return self.node(label)

    def close_keyboard(self):
        # Avoid sending Back to navigation when the emulator uses a hardware keyboard.
        state = self.shell("dumpsys input_method | grep mInputShown")
        if "mInputShown=true" in state:
            self.shell("input keyevent 4")
            time.sleep(0.8)

    def enter(self, label, value):
        field = self.node(label, editor=True)
        self.tap_node(field)
        self.type_text(value, chunk_size=6 if len(value) > 60 else 16)
        after = self.node(label, editor=True)
        if len(after.get("text", "")) != len(value):
            self.shell("input keycombination KEYCODE_CTRL_LEFT KEYCODE_A; input keyevent KEYCODE_DEL")
            self.type_text(value, chunk_size=2)
            after = self.node(label, editor=True)
            if len(after.get("text", "")) != len(value):
                raise RuntimeError(f"The emulator lost text input for {label}")
        self.close_keyboard()

    def focus_field(self, label):
        self.tap_node(self.node(label, editor=True))

    def type_text(self, value, chunk_size=16):
        # Long input bursts can lose key events on a loaded emulator.
        for start in range(0, len(value), chunk_size * 3):
            section = value[start:start + chunk_size * 3]
            commands = ("input text " + shlex.quote(section[index:index + chunk_size].replace(" ", "%s"))
                        for index in range(0, len(section), chunk_size))
            self.shell("; sleep 0.15; ".join(commands))

    def launch(self):
        self.shell(f"am start -n {self.app}/{APP}.MainActivity")
        time.sleep(3)

    def verify_protected_session_record(self):
        record = subprocess.check_output(
            ["adb", "-s", self.serial, "exec-out", "run-as", self.app, "cat", "no_backup/member-refresh-v1"],
            stderr=subprocess.DEVNULL, timeout=25,
        )
        if len(record) <= 29 or record[0] != 1 or record.isascii():
            raise RuntimeError("The emulator did not persist the protected session record")

    def picker_fixture(self, source):
        target = "/sdcard/Pictures/shubhmangal-fixture.jpg"
        self.shell("mkdir -p /sdcard/Pictures")
        self.adb("push", str(source), target)
        self.shell(f"am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://{target}")
        time.sleep(2)
        self.tap("Choose a photo")

    def picker_image(self):
        for _ in range(8):
            try:
                data = self.shell(f"rm -f {UI_XML}; uiautomator dump --compressed {UI_XML} >/dev/null; cat {UI_XML}")
                root = ET.fromstring(data)
            except (subprocess.SubprocessError, ET.ParseError):
                time.sleep(1)
                continue
            for node in root.iter("node"):
                if node.get("package") not in {"com.android.providers.media.module", "com.google.android.providers.media.module"}:
                    continue
                edges = re.findall(r"\d+", node.get("bounds", ""))
                thumbnail = node.get("resource-id", "").endswith("/icon_thumbnail")
                if len(edges) == 4 and (thumbnail or re.search(r"photo|image|picture", node.get("content-desc", ""), re.I)):
                    left, top, right, bottom = map(int, edges)
                    if min(right - left, bottom - top) >= 80:
                        self.tap_node(node)
                        return
            time.sleep(1)
        raise RuntimeError("The isolated system picker did not expose the synthetic image")


def exercise(device, submission=False, photo_file=None, onboarding_only=False):
    email = "android-" + secrets.token_hex(4) + "@example.test"
    password = "Isolated" + secrets.token_hex(8)
    new_password = "Replaced" + secrets.token_hex(8)
    device.shell("input keyevent KEYCODE_WAKEUP; wm dismiss-keyguard")
    device.shell(f"am force-stop {device.app}")
    device.launch()
    if onboarding_only:
        redirect = "?" + urlencode({"redirect_to": auth_mail_smoke.CALLBACK})
        status, _, _ = auth_mail_smoke.request(auth_mail_smoke.AUTH, "/signup" + redirect,
                                             {"email": email, "password": password})
        auth_mail_smoke.check(status == 200, "Synthetic account preparation failed")
        auth_mail_smoke.verify(auth_mail_smoke.mail_link(email))
        device.tap("Sign in to your account")
    else:
        device.tap("Create your profile")
        device.enter("Email address", email)
        device.enter("Password", password)
        device.tap("Create an account", last=True)
        device.node("Confirm your email")
        device.enter("Verification link", auth_mail_smoke.mail_link(email).geturl())
        device.tap("Verify link")
        device.node("Email confirmed. Sign in to continue.")
        print("Android email confirmation passed.", flush=True)

    device.enter("Email address", email)
    device.enter("Password", password)
    device.tap("Sign in to your account", last=True)
    device.node("No profile draft yet")
    device.tap("Create your profile")
    device.enter("Display name", "Android fixture")
    device.tap("Date of birth")
    device.tap("OK")
    device.enter("About you", "Draft from Android")
    device.tap("Save draft")
    device.node("Your private draft was saved.")
    print("Android persisted a draft.", flush=True)
    device.verify_protected_session_record()
    device.shell(f"am force-stop {device.app}")
    device.launch()
    device.tap("Android fixture")
    device.node("Draft from Android")
    device.focus_field("About you")
    device.shell("input keyevent KEYCODE_MOVE_END; input text %supdated")
    device.close_keyboard()
    device.tap("Save draft")
    device.node("Your private draft was saved.")
    if onboarding_only:
        device.tap("Android fixture")
        device.node("Draft from Android updated")
        submit_profile(device, photo_file)
        return
    device.tap("Sign out")
    device.tap("Sign in to your account")
    device.tap("Forgot password?")
    device.enter("Email address", email)
    device.tap("Request recovery email", last=True)
    device.node("Check for a recovery email")
    device.enter("Verification link", auth_mail_smoke.mail_link(email, after=1).geturl())
    device.tap("Verify link")
    device.enter("Password", new_password)
    device.tap("Save new password", last=True)
    device.node("Your password was changed. Sign in with the new password.")
    device.enter("Email address", email)
    device.enter("Password", new_password)
    device.tap("Sign in to your account", last=True)
    device.tap("Android fixture")
    device.node("Draft from Android updated")
    if submission:
        submit_profile(device, photo_file)


def submit_profile(device, photo_file=None):
    device.tap_node(device.scroll_to("Continue setting up your profile"))
    device.tap("Profile details")
    device.tap("Man")
    device.tap("Never married")
    device.tap_node(device.scroll_to("Kannada"))
    device.tap_node(device.scroll_to("Search for a city"))
    device.shell("input text Fixture")
    device.close_keyboard()
    device.tap_node(device.scroll_to("Search"))
    device.tap_node(device.scroll_to("Fixture City · Fixture District, Fixture State"))
    device.tap_node(device.scroll_to("Save profile details"))
    device.tap_node(device.scroll_to("Community declaration"))
    device.tap("Confirm declaration")
    device.node("Declaration recorded")
    device.tap("Privacy preferences")
    device.tap("People I approve")
    device.tap_node(device.scroll_to("Save privacy preferences"))
    device.tap_node(device.scroll_to("Privacy notice · Version local-v1"))
    device.tap("I accept this version")
    device.tap_node(device.scroll_to("Terms of use · Version local-v1"))
    device.tap("I accept this version")
    if photo_file:
        upload_fixture_photo(device, photo_file)
    device.tap_node(device.scroll_to("Submit for review"))
    device.node("Your profile is private while it awaits review.")
    device.shell(f"am force-stop {device.app}")
    device.launch()
    device.node("Your profile is private while it awaits review.")


def upload_fixture_photo(device, photo_file):
    device.tap_node(device.scroll_to(("Private photos", "Profile photos")))
    device.picker_fixture(photo_file)
    device.picker_image()
    device.node("Primary photo")
    for _ in range(8):
        try:
            device.node("Awaiting review", attempts=1)
            break
        except RuntimeError:
            device.tap("Refresh photo status")
    device.node("Awaiting review")
    device.tap("Primary photo")
    device.tap("Close photo")
    device.shell("input keyevent 4")
    print("Android selected, uploaded and reopened the trusted private photo.", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--serial", required=True, help="Isolated Android emulator serial")
    parser.add_argument("--submission", action="store_true", help="also exercise saved consent, privacy and submission")
    parser.add_argument("--photo-fixture", action="store_true", help="use the isolated private Storage fixture and APK")
    parser.add_argument("--photo-file", type=Path, help="synthetic local JPEG for the isolated system picker")
    parser.add_argument("--onboarding-only", action="store_true", help="preconfirm the fixture account over HTTP and test Android onboarding")
    args = parser.parse_args()
    if args.photo_file and (not args.photo_fixture or not args.submission or not args.photo_file.is_file()):
        parser.error("--photo-file requires an existing synthetic JPEG, --photo-fixture and --submission")
    if args.onboarding_only and not args.submission:
        parser.error("--onboarding-only requires --submission")
    try:
        if args.photo_fixture:
            auth_mail_smoke.AUTH = "http://127.0.0.1:55441"
            auth_mail_smoke.MAIL = "http://127.0.0.1:55444"
            auth_mail_smoke.CALLBACK = "http://127.0.0.1:55445/auth/callback"
        exercise(Device(args.serial, args.photo_fixture), args.submission, args.photo_file, args.onboarding_only)
    except RuntimeError as error:
        raise SystemExit(str(error)) from None
    except (ValueError, OSError, subprocess.SubprocessError):
        # Shell commands can transport ephemeral credentials. Keep them out of output.
        raise SystemExit("The Android smoke could not drive the isolated emulator") from None
    if args.onboarding_only:
        print("Android sign-in, encrypted restore and draft edit passed with a preconfirmed fixture account.")
    else:
        print("Android signup, confirmation, sign-in, encrypted restore, draft edit, logout and password recovery passed.")
    if args.submission:
        print("Android profile basics, consent, privacy and persistent submission status passed.")
