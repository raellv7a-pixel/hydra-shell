#!/usr/bin/env python3
"""Emit one in-memory window thumbnail as a data URI for the screen-share picker."""
import base64
import json
import shutil
import subprocess
import sys
import time

TIMEOUT_SECONDS = 4.0
MAX_EDGE = 480
MAX_IMAGE_BYTES = 2 * 1024 * 1024


def fail(message):
    sys.stdout.write(json.dumps({"ok": False, "error": message}) + "\n")
    return 1


def remaining(deadline):
    left = deadline - time.monotonic()
    if left <= 0:
        raise subprocess.TimeoutExpired("preview", TIMEOUT_SECONDS)
    return left


def run(argv, deadline, input_bytes=None):
    return subprocess.run(
        argv,
        input=input_bytes,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        timeout=remaining(deadline),
        check=False,
    )


def main():
    if len(sys.argv) != 2:
        return fail("usage")
    identifier = sys.argv[1]
    if not identifier or len(identifier) > 1024 or "\x00" in identifier:
        return fail("invalid identifier")
    grim = shutil.which("grim")
    if not grim:
        return fail("grim unavailable")
    magick = shutil.which("magick")
    deadline = time.monotonic() + TIMEOUT_SECONDS

    # grim targets only the opaque foreign toplevel handle, never title or app_id.
    capture = [grim, "-T", identifier, "-t", "png", "-s", "0.5" if magick else "0.25", "-"]
    try:
        grabbed = run(capture, deadline)
        if grabbed.returncode != 0 or not grabbed.stdout:
            return fail("capture failed")
        png = grabbed.stdout
        if not png.startswith(b"\x89PNG\r\n\x1a\n"):
            return fail("invalid image")
        if magick:
            resized = run(
                [magick, "png:-", "-strip", "-filter", "Lanczos",
                 "-resize", f"{MAX_EDGE}x{MAX_EDGE}>", "png:-"],
                deadline,
                input_bytes=png,
            )
            if resized.returncode != 0 or not resized.stdout:
                return fail("resize failed")
            png = resized.stdout
    except subprocess.TimeoutExpired:
        return fail("timeout")
    except OSError:
        return fail("unavailable")

    if len(png) > MAX_IMAGE_BYTES:
        return fail("too large")
    encoded = base64.b64encode(png).decode("ascii")
    sys.stdout.write(json.dumps({
        "ok": True,
        "dataUri": "data:image/png;base64," + encoded,
    }) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
