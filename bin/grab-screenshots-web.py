#!/usr/bin/env python3
"""
Captures Helium web marketing and press screenshots in a Playwright-driven
Chrome window and writes each PNG straight into the www project:

  www/src/assets/img/screenshots/                (feature shots, 1880x1000)
  www/src/assets/img/screenshots/grade-calculator-square.png   (1000x1360)
  www/src/assets/img/screenshots/share-*.png                    (share dialog and import, @2x)
  www/public/press/screenshots/web/helium-web-full-*.png       (2880x1680)
  www/src/assets/img/screenshots/frames/frame-laptop.png       (framed month view)
  www/src/assets/img/og-default.png                            (OG card, 1200x630)
  android/fastlane/.../images/featureGraphic.png               (Play feature graphic, 1024x500)

The press page's other web shots are symlinks to the feature shots, and the
Flutter onboarding copies are synced at the end, so neither needs capturing.

For each shot the script lands on the right page at the right viewport and
zoom and dismisses the Getting Started / What's New dialogs; you do the rest
in the app (switch views, open a dialog, scroll), then confirm.

The browser keeps its own profile (~/.helium-screenshots/chrome). Google sign-in
refuses a Playwright-driven browser, so each run first offers to open a plain
Chrome on that profile to sign in; skip it while the session is still valid.

  APP_URL=http://localhost:8080 .venv/bin/python bin/grab-screenshots-web.py

Requires Google Chrome, Playwright and Pillow (make screenshots sets up .venv).
"""

import base64
import io
import math
import os
import subprocess
import sys
import time
from pathlib import Path

from PIL import Image
from playwright.sync_api import sync_playwright

REPO = Path(__file__).resolve().parent.parent
WWW = REPO.parent / "www"
FEATURE_DEST = WWW / "src/assets/img/screenshots"
PRESS_DEST = WWW / "public/press/screenshots/web"
LAPTOP_DEST = WWW / "src/assets/img/screenshots/frames/frame-laptop.png"
LAPTOP_TEMPLATE = REPO / "bin/frame-laptop.png"
APP_URL = os.environ.get("APP_URL", "https://app.heliumedu.com")
PROFILE = Path.home() / ".helium-screenshots/chrome"
PAGE_SETTLE_SECONDS = 5

# Feature shots: 90% zoom on a 2x display, cropped.
FEATURE_SIZE = (1144, 760)
FEATURE_SCALE = 1.8
FEATURE_CROP = (1880, 1000)

# The calculator square is the same dialog, center-cropped with a margin of dimmed background.
SQUARE_SCALE = 2
SQUARE_CROP = (1000, 1360)

# Sharing, center-cropped like the calculator square: (slug, route, viewport height, crop).
SHARE_SHOTS = [
    ("share-dialog", "/classes", FEATURE_SIZE[1], SQUARE_CROP),
    ("share-import", "/planner", 900, (1000, 1600)),
]

# Press shots and the laptop frame, uncropped.
PRESS_SIZE = (1440, 840)
PRESS_SCALE = 2
LAPTOP_VIEWPORT_ORIGIN = (51, 209)

# Top-level pages: the crop is everything right of the 88px nav rail, and the viewport ends where the crop
# does, so the page's 8px edge shows on both sides of the content.
PAGE_VIEWPORT_WIDTH = math.ceil(88 + FEATURE_CROP[0] / FEATURE_SCALE)
PAGE_CROP_X = round(88 * FEATURE_SCALE)

# (slug, route, viewport width, crop x, crop y), crop origin in device px.
FEATURE_SHOTS = [
    ("month-view", "/planner", PAGE_VIEWPORT_WIDTH, PAGE_CROP_X, 106),
    ("week-view", "/planner", PAGE_VIEWPORT_WIDTH, PAGE_CROP_X, 217),
    ("todos", "/planner", PAGE_VIEWPORT_WIDTH, PAGE_CROP_X, 106),
    ("edit-assignment", "/planner", 1144, 52, 325),
    ("reminders", "/planner/notifications", 1144, 167, 23),
    ("external-calendars", "/planner", 1144, 44, 19),
    ("grades-dashboard", "/grades", PAGE_VIEWPORT_WIDTH, PAGE_CROP_X, 231),
    ("grades-breakdown", "/grades", PAGE_VIEWPORT_WIDTH, PAGE_CROP_X, 24),
    ("grade-calculator", "/grades", 1354, 76, 70),
    ("class-manager", "/classes", PAGE_VIEWPORT_WIDTH, PAGE_CROP_X, 24),
    ("notebook", "/notebook", PAGE_VIEWPORT_WIDTH, PAGE_CROP_X, 24),
    ("edit-note", "/notebook", 1045, 0, 0),
    ("resources", "/resources", PAGE_VIEWPORT_WIDTH, PAGE_CROP_X, 24),
]

# One-time setup to show before a shot's prompt.
SETUP_NOTES = {
    "todos": 'Open the filter menu, check the "Short Stories" and "Quiz" categories, and scroll the menu so '
             '"Graded" is at its top.',
    "external-calendars": 'With Agenda view showing behind it, add a dark green named "Molecular Biology '
                          'Seminars" with URL https://mcb.berkeley.edu/seminars/mcb_seminars.ics — delete when done.',
    "share-dialog": 'Click Share on "Fall Semester", turn sharing on for "Creative Writing", and leave it selected.',
    "share-import": 'Sign out, sign in as a second account (e.g. jamie.rivera@example.com, with a "Fall Semester" of '
                    'its own), and open the "Creative Writing" share link. Sign back in as yourself afterwards.',
}

# Shots whose www filename differs from the name shown in the prompt.
OUTPUT_NAMES = {"edit-assignment": "assignment-planner"}

# Shots zoomed out from FEATURE_SCALE so a dialog taller than the crop fits whole.
FEATURE_SCALES = {"grade-calculator": 1.5}

# (slug, route)
PRESS_SHOTS = [
    ("month-view", "/planner"),
    ("grades-dashboard", "/grades"),
    ("edit-note", "/notebook"),
]

BANNER = "════════════════════════════════════════════════════════════"


class QuitRequested(Exception):
    pass


def ask(prompt):
    reply = input(prompt).strip().lower()
    if reply == "q":
        raise QuitRequested
    return reply


class Browser:
    def __init__(self, page, cdp):
        self.page = page
        self.cdp = cdp

    def fit_window(self, size):
        """Sizes the real window so its page area matches the emulated viewport."""
        width, height = size
        self.cdp.send("Emulation.clearDeviceMetricsOverride")
        window_id = self.cdp.send("Browser.getWindowForTarget")["windowId"]
        self.cdp.send("Browser.setWindowBounds", {"windowId": window_id, "bounds": {"windowState": "normal"}})
        chrome_width, chrome_height = self.page.evaluate(
            "[outerWidth - innerWidth, outerHeight - innerHeight]"
        )
        self.cdp.send("Browser.setWindowBounds", {
            "windowId": window_id,
            "bounds": {"width": width + chrome_width, "height": height + chrome_height},
        })

    def emulate(self, size, scale):
        width, height = size
        self.cdp.send("Emulation.setDeviceMetricsOverride", {
            "width": width,
            "height": height,
            "deviceScaleFactor": scale,
            "mobile": False,
        })

    def open(self, route, size, scale):
        self.fit_window(size)
        self.emulate(size, scale)
        self.page.goto(f"{APP_URL}{route}")
        time.sleep(PAGE_SETTLE_SECONDS)
        while is_signed_out(self.page):
            print(f"\n{BANNER}\n  Sign in\n{BANNER}")
            ask("Signed out. Sign in with your Helium email and password in that window, then press Enter "
                "(Google sign-in only works from the sign-in step at the start; 'q' to quit and rerun): ")
            self.page.goto(f"{APP_URL}{route}")
            time.sleep(PAGE_SETTLE_SECONDS)
        # Getting Started, then What's New if it follows; Escape is a no-op otherwise.
        for _ in range(2):
            self.page.keyboard.press("Escape")
            time.sleep(1)

    def capture(self):
        # Through the same DevTools session, so the emulated scale applies.
        data = self.cdp.send("Page.captureScreenshot", {"format": "png"})["data"]
        return Image.open(io.BytesIO(base64.b64decode(data)))


def wants_shot(slug):
    print()
    if ask(f"  → Next: '{slug}'. Press Enter to open it, 's' to skip, 'q' to quit: ") == "s":
        print("  ↷ skipped")
        return False
    return True


def confirm_capture(slug):
    if slug in SETUP_NOTES:
        print(f"    {SETUP_NOTES[slug]}")
    reply = ask(f"  → Navigate to '{slug}'. Press Enter to capture, 's' to skip, 'q' to quit: ")
    if reply == "s":
        print("  ↷ skipped")
        return False
    return True


def has_same_pixels(image, path):
    with Image.open(path) as existing:
        return existing.size == image.size and existing.convert("RGBA").tobytes() == image.convert("RGBA").tobytes()


def save(image, out):
    """Skips the write when out already has these pixels, so an unchanged screen leaves www clean."""
    if out.exists() and has_same_pixels(image, out):
        print(f"  ⊜ {out} unchanged")
        return
    image.save(out, optimize=True)
    print(f"  ✓ {out}")


def crop(image, x, y, size):
    width, height = size
    return image.crop((x, y, x + width, y + height))


def center_crop(image, size):
    width, height = size
    return crop(image, (image.width - width) // 2, (image.height - height) // 2, size)


def capture_feature(browser, slug, route, width, crop_x, crop_y):
    if not wants_shot(slug):
        return
    size = (width, FEATURE_SIZE[1])
    scale = FEATURE_SCALES.get(slug, FEATURE_SCALE)
    browser.open(route, size, scale)
    if not confirm_capture(slug):
        return
    save(crop(browser.capture(), crop_x, crop_y, FEATURE_CROP), FEATURE_DEST / f"{OUTPUT_NAMES.get(slug, slug)}.png")
    if slug == "grade-calculator":
        browser.emulate(size, SQUARE_SCALE)
        time.sleep(1.5)
        save(center_crop(browser.capture(), SQUARE_CROP), FEATURE_DEST / "grade-calculator-square.png")
        browser.emulate(size, scale)


def capture_share(browser, slug, route, height, crop_size):
    if not wants_shot(slug):
        return
    browser.open(route, (FEATURE_SIZE[0], height), SQUARE_SCALE)
    if not confirm_capture(slug):
        return
    save(center_crop(browser.capture(), crop_size), FEATURE_DEST / f"{slug}.png")


def frame_laptop(capture):
    template = Image.open(LAPTOP_TEMPLATE).convert("RGBA")
    x, y = LAPTOP_VIEWPORT_ORIGIN
    mask = template.crop((x, y, x + capture.width, y + capture.height)).getchannel("A")
    template.paste(capture.convert("RGBA"), (x, y), mask)
    save(template, LAPTOP_DEST)


def capture_press(browser, slug, route):
    if not wants_shot(slug):
        return
    browser.open(route, PRESS_SIZE, PRESS_SCALE)
    if not confirm_capture(slug):
        return
    capture = browser.capture()
    save(capture, PRESS_DEST / f"helium-web-full-{slug}.png")
    if slug == "month-view":
        frame_laptop(capture)


class Session:
    """Launches the browser on first use, so declining every device never opens it."""

    def __init__(self, playwright):
        self.playwright = playwright
        self.context = None
        self.browser = None

    def open_browser(self):
        if self.browser is None:
            self.context = self.playwright.chromium.launch_persistent_context(
                str(PROFILE),
                channel="chrome",
                headless=False,
                no_viewport=True,
                color_scheme="light",
            )
            page = self.context.pages[0] if self.context.pages else self.context.new_page()
            self.browser = Browser(page, self.context.new_cdp_session(page))
        return self.browser

    def close(self):
        if self.context is not None:
            self.context.close()


def run_device(session, label, dest, capture, shots):
    print(f"\n{BANNER}\n  {label}  ({len(shots)} screenshots → {dest})\n{BANNER}")
    if ask(f"Press Enter to open the browser for {label} ('s' to skip this device): ") == "s":
        print(f"Skipping {label}.")
        return
    browser = session.open_browser()
    for shot in shots:
        capture(browser, *shot)


def sign_in_with_plain_chrome():
    """Google sign-in refuses the Playwright-driven browser, so sign in from a plain Chrome on the same profile."""
    print(f"\n{BANNER}\n  Sign in\n{BANNER}")
    if ask("Press Enter to open Chrome and sign in to Helium ('s' if already signed in): ") == "s":
        return
    subprocess.run(["open", "-na", "Google Chrome", "--args", f"--user-data-dir={PROFILE}", f"{APP_URL}/planner"],
                   check=True)
    ask("Sign in to Helium in that Chrome window, quit it with ⌘Q, then press Enter: ")
    while is_profile_in_use():
        ask("That Chrome window is still open. Quit it with ⌘Q, then press Enter: ")


def is_profile_in_use():
    return subprocess.run(["pgrep", "-f", "--", f"--user-data-dir={PROFILE}"], capture_output=True).returncode == 0


def is_signed_out(page):
    return "/signin" in page.url or "/login" in page.url


def build_og_image():
    print(f"\n{BANNER}\nRebuilding the OG image and Play feature graphic from the laptop frame ...\n{BANNER}")
    subprocess.run(["npm", "run", "build-og-image"], cwd=WWW, check=False)
    subprocess.run([str(REPO / "bin/build-feature-graphic.sh")], check=False)


def sync_onboarding():
    print(f"\n{BANNER}\nSyncing onboarding screenshots from www ...\n{BANNER}")
    subprocess.run([str(REPO / "bin/sync-assets.sh")], check=False)


def main():
    if not WWW.is_dir():
        sys.exit(f"✗ www not found at {WWW}")

    print(f"\n\n{BANNER}\n  Web screenshots\n{BANNER}")
    print(f"App           → {APP_URL}")
    print(f"Feature shots → {FEATURE_DEST}")
    print(f"Press shots   → {PRESS_DEST}")

    PROFILE.mkdir(parents=True, exist_ok=True)
    laptop_before = LAPTOP_DEST.stat().st_mtime if LAPTOP_DEST.exists() else None
    with sync_playwright() as playwright:
        session = Session(playwright)
        try:
            sign_in_with_plain_chrome()
            run_device(session, "Web: marketing site feature shots (1144x760 @1.8x)", FEATURE_DEST, capture_feature,
                       FEATURE_SHOTS)
            run_device(session, "Web: marketing site share shots (1144 wide @2x)", FEATURE_DEST, capture_share,
                       SHARE_SHOTS)
            run_device(session, "Web: press kit full-app shots (1440x840 @2x)", PRESS_DEST, capture_press, PRESS_SHOTS)
        except QuitRequested:
            print("Quitting.")
            session.close()
            return
        session.close()

    laptop_after = LAPTOP_DEST.stat().st_mtime if LAPTOP_DEST.exists() else None
    if laptop_after != laptop_before:
        build_og_image()
    sync_onboarding()


if __name__ == "__main__":
    main()
