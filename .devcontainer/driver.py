#!/usr/bin/env python3
"""Drive the real Ara web UI with a browser and photograph every surface.

No fixtures: every screenshot is the state the product is in after the
actions above it, in this same session.
"""
import json
import os
import sys
import time
from pathlib import Path

from playwright.sync_api import sync_playwright

URL = sys.argv[1]
SHOTS = Path(sys.argv[2] if len(sys.argv) > 2 else "demo/shots")
SHOTS.mkdir(parents=True, exist_ok=True)
LOG = []


def log(*a):
    line = " ".join(str(x) for x in a)
    print(line, flush=True)
    LOG.append(line)


def shot(page, name):
    p = SHOTS / f"{name}.png"
    page.screenshot(path=str(p), full_page=False)
    log("shot", p)
    return p


def visible(page, sel):
    try:
        return page.locator(sel).first.is_visible(timeout=500)
    except Exception:
        return False


def click_text(page, text, tag="button"):
    try:
        loc = page.locator(tag, has_text=text).first
        if loc.is_visible(timeout=1000):
            loc.click(timeout=5000)
            return True
    except Exception as e:
        log("click_text failed", text, str(e)[:120])
    return False


def busy(page):
    try:
        return bool(page.evaluate("typeof turnBusy!=='undefined' ? turnBusy : false"))
    except Exception:
        return False


def approval_visible(page):
    return visible(page, "#approval-card")


def settle(page, limit=1500, tag="turn"):
    """Wait for a turn to end, answering every approval as it comes."""
    t0 = time.time()
    n = 0
    while time.time() - t0 < limit:
        if approval_visible(page):
            n += 1
            log(tag, "approval", n, page.locator("#approval-card").inner_text()[:160].replace("\n", " | "))
            shot(page, f"{tag}-approval-{n}")
            if page.locator("#ap-allow").first.is_visible(timeout=2000):
                page.locator("#ap-allow").first.click()
                time.sleep(1.5)
            continue
        if not busy(page):
            return True
        time.sleep(2)
    log(tag, "timeout after", int(time.time() - t0), "s")
    return False


def send(page, text, limit=1500, tag="turn"):
    page.locator("#tab-chat").first.click()
    time.sleep(1)
    box = page.locator("#input").first
    box.click()
    box.fill("")
    box.type(text, delay=2)
    time.sleep(0.4)
    page.locator("#send").first.click(timeout=60000)
    log(tag, "sent:", text[:100])
    return settle(page, limit=limit, tag=tag)


def main():
    with sync_playwright() as p:
        b = p.chromium.launch(args=["--no-sandbox", "--disable-dev-shm-usage"])
        page = b.new_page(viewport={"width": 1440, "height": 900})
        page.goto(URL, wait_until="load", timeout=60000)
        time.sleep(4)
        log("title:", page.title())

        # first run: pick what we came for, then press whatever the card
        # offers next (set it up, say hello) until it is done with us.
        if visible(page, "#firstrun-card"):
            shot(page, "01-firstrun-intent")
            click_text(page, "Work on code")
            time.sleep(3)
            shot(page, "02-firstrun-plan")
            t0 = time.time()
            n = 0
            last = ("", 0)
            while time.time() - t0 < 1800 and visible(page, "#firstrun-card"):
                try:
                    btn = page.locator("#firstrun-card .primary").first
                    if btn.is_visible(timeout=1000):
                        label = btn.inner_text().strip()
                        if label == last[0] and time.time() - last[1] < 25:
                            time.sleep(5)
                            continue
                        btn.click()
                        last = (label, time.time())
                        n += 1
                        log("first run: clicked", label)
                        shot(page, f"03-firstrun-step{n}")
                        time.sleep(8)
                        continue
                except Exception as e:
                    log("firstrun click err", str(e)[:120])
                time.sleep(5)
            shot(page, "04-firstrun-after")
            settle(page, limit=1200, tag="hello")
        log("model chip:", page.evaluate("(document.querySelector('#chip-model-simple')||{}).innerText || (document.querySelector('#model')||{}).innerText || '?'"))

        # turn 1: the real task
        work = os.environ.get("WORK", "work")
        task = (
            f"Read the three files in the folder {work}. Then write {work}/summary.md with the decisions "
            f"and actions from all three notes, one short paragraph. Then run this shell command: "
            f"wc -w {work}/summary.md . Last, search the web for llama.cpp and give me one link you found."
        )
        send(page, task, limit=1800, tag="task")
        shot(page, "05-chat-task")

        # turn 2: memory
        send(page, "Remember that this run was done on a GitHub Codespace on 22 December 2026.",
             limit=600, tag="memory")
        shot(page, "06-chat-memory")

        # every surface, in the state this run left it
        for tid, name in [("tab-models", "07-models"), ("tab-memory", "08-memory"),
                          ("tab-tools", "09-tools"), ("tab-addons", "10-addons"),
                          ("tab-audit", "11-permissions"), ("tab-conns", "12-connections"),
                          ("tab-settings", "13-settings"), ("tab-about", "14-about")]:
            page.locator("#" + tid).first.click()
            time.sleep(3)
            shot(page, name)
            log(name, page.locator("main").first.inner_text()[:200].replace("\n", " / "))

        page.locator("#tab-chat").first.click()
        time.sleep(2)
        shot(page, "15-chat-final")
        text = page.locator("#log").first.inner_text()
        Path("demo/transcript.txt").write_text(text, encoding="utf-8")
        Path("demo/driver.log").write_text("\n".join(LOG), encoding="utf-8")
        b.close()
    log("driver done")


if __name__ == "__main__":
    main()
