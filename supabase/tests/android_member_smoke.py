"""Drive the opt-in debug APK on an isolated English-language emulator."""

import argparse
import re
import secrets
import shlex
import subprocess
import time
import xml.etree.ElementTree as ET

from auth_mail_smoke import mail_link


APP = "com.shubhmangalmatrimony.app"
UI_XML = "/sdcard/shubhmangal-member-smoke.xml"


class Device:
    def __init__(self, serial):
        self.serial = serial

    def adb(self, *args):
        return subprocess.check_output(["adb", "-s", self.serial, *args], stderr=subprocess.DEVNULL,
                                       timeout=35).decode(errors="replace")

    def shell(self, command):
        return self.adb("shell", command)

    def node(self, label, last=False):
        for _ in range(6):
            try:
                dump = self.shell(f"rm -f {UI_XML}; uiautomator dump --compressed {UI_XML} >/dev/null; cat {UI_XML}")
                root = ET.fromstring(dump)
                matches = [n for n in root.iter("node") if label in (n.get("text"), n.get("content-desc"))]
                if matches:
                    return matches[-1] if last else matches[0]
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

    def close_keyboard(self):
        # Avoid sending Back to navigation when the emulator uses a hardware keyboard.
        state = self.shell("dumpsys input_method | grep mInputShown")
        if "mInputShown=true" in state:
            self.shell("input keyevent 4")
            time.sleep(0.8)

    def enter(self, label, value):
        self.tap(label)
        self.shell("input text " + shlex.quote(value.replace(" ", "%s")))
        self.close_keyboard()

    def launch(self):
        self.shell(f"am start -n {APP}/.MainActivity")
        time.sleep(3)


def exercise(device):
    email = "android-" + secrets.token_hex(4) + "@example.test"
    password = "Isolated" + secrets.token_hex(8)
    new_password = "Replaced" + secrets.token_hex(8)
    device.shell("input keyevent KEYCODE_WAKEUP; wm dismiss-keyguard")
    device.launch()
    device.tap("Create your profile")
    device.enter("Email address", email)
    device.enter("Password", password)
    device.tap("Create an account", last=True)
    device.node("Confirm your email")
    device.enter("Verification link", mail_link(email).geturl())
    device.tap("Verify link")
    device.node("Email confirmed. Sign in to continue.")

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
    device.shell(f"am force-stop {APP}")
    device.launch()
    device.tap("Android fixture")
    device.node("Draft from Android")
    device.tap("About you")
    device.shell("input keyevent KEYCODE_MOVE_END; input text %supdated")
    device.close_keyboard()
    device.tap("Save draft")
    device.node("Your private draft was saved.")
    device.tap("Sign out")
    device.tap("Sign in to your account")
    device.tap("Forgot password?")
    device.enter("Email address", email)
    device.tap("Request recovery email", last=True)
    device.node("Check for a recovery email")
    device.enter("Verification link", mail_link(email, after=1).geturl())
    device.tap("Verify link")
    device.enter("Password", new_password)
    device.tap("Save new password", last=True)
    device.node("Your password was changed. Sign in with the new password.")
    device.enter("Email address", email)
    device.enter("Password", new_password)
    device.tap("Sign in to your account", last=True)
    device.tap("Android fixture")
    device.node("Draft from Android updated")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--serial", required=True, help="Isolated Android emulator serial")
    args = parser.parse_args()
    try:
        exercise(Device(args.serial))
    except RuntimeError as error:
        raise SystemExit(str(error)) from None
    except (ValueError, OSError, subprocess.SubprocessError):
        # Shell commands can transport ephemeral credentials. Keep them out of output.
        raise SystemExit("The Android smoke could not drive the isolated emulator") from None
    print("Android signup, confirmation, sign-in, encrypted restore, draft edit, logout and password recovery passed.")
