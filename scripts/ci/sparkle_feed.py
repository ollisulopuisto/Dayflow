#!/usr/bin/env python3
"""The fork's own Sparkle update feed, used only by the release workflow.

The committed Info.plist has no update feed, so local, test and upstream-rebuild
builds never update themselves. `stamp` adds the feed to a release build;
`appcast` writes the feed once the update's signature matches the public key
inside the app that was just built.

The private key is read from SPARKLE_PRIVATE_KEY and is never printed. It is the
base64 of a 32-byte Ed25519 seed, the format Sparkle's `generate_keys -x` exports.
"""
import argparse
import base64
import binascii
import email.utils
import hashlib
import os
import pathlib
import plistlib
import re
import sys
import xml.etree.ElementTree as ET

FEED_URL = "https://github.com/ollisulopuisto/Dayflow/releases/download/appcast/appcast.xml"
DOWNLOAD_PREFIX = "https://github.com/ollisulopuisto/Dayflow/releases/download/"
SPARKLE_NS = "http://www.andymatuschak.org/xml-namespaces/sparkle"

# Ed25519 (RFC 8032). The runner's Python has no Ed25519 module, and installing
# one from the network next to the signing key is worse than these few lines.
# Sparkle's own sign_update does the signing; this derives the public key and
# checks the result.
P = 2**255 - 19
Q = 2**252 + 27742317777372353535851937790883648493
D = -121665 * pow(121666, P - 2, P) % P
SQRT_M1 = pow(2, (P - 1) // 4, P)


def _add(a, b):
    e = (a[1] - a[0]) * (b[1] - b[0]) % P
    f = (a[1] + a[0]) * (b[1] + b[0]) % P
    g = 2 * a[3] * b[3] * D % P
    h = 2 * a[2] * b[2] % P
    w, x, y, z = f - e, h - g, h + g, f + e
    return (w * x % P, y * z % P, x * y % P, w * z % P)


def _multiply(scalar, point):
    result = (0, 1, 1, 0)
    while scalar:
        if scalar & 1:
            result = _add(result, point)
        point = _add(point, point)
        scalar >>= 1
    return result


def _recover_x(y, sign):
    if y >= P:
        return None
    x2 = (y * y - 1) * pow(D * y * y + 1, P - 2, P) % P
    if x2 == 0:
        return None if sign else 0
    x = pow(x2, (P + 3) // 8, P)
    if (x * x - x2) % P:
        x = x * SQRT_M1 % P
    if (x * x - x2) % P:
        return None
    return P - x if (x & 1) != sign else x


def _decode_point(data):
    y = int.from_bytes(data, "little")
    sign = y >> 255
    y &= (1 << 255) - 1
    x = _recover_x(y, sign)
    return None if x is None else (x, y, 1, x * y % P)


def _encode_point(point):
    inverse = pow(point[2], P - 2, P)
    x, y = point[0] * inverse % P, point[1] * inverse % P
    return (y | ((x & 1) << 255)).to_bytes(32, "little")


_BASE_Y = 4 * pow(5, P - 2, P) % P
_BASE_X = _recover_x(_BASE_Y, 0)
BASE = (_BASE_X, _BASE_Y, 1, _BASE_X * _BASE_Y % P)


def public_key(seed):
    digest = hashlib.sha512(seed).digest()
    scalar = int.from_bytes(digest[:32], "little")
    scalar &= (1 << 254) - 8
    scalar |= 1 << 254
    return _encode_point(_multiply(scalar, BASE))


def verify(public, message, signature):
    if len(public) != 32 or len(signature) != 64:
        return False
    a, r = _decode_point(public), _decode_point(signature[:32])
    s = int.from_bytes(signature[32:], "little")
    if a is None or r is None or s >= Q:
        return False
    k = int.from_bytes(hashlib.sha512(signature[:32] + public + message).digest(), "little") % Q
    return _encode_point(_multiply(s, BASE)) == _encode_point(_add(r, _multiply(k, a)))


def _decode_base64(text, length, what):
    """Decode without ever echoing the input, which may be the private key."""
    try:
        data = base64.b64decode(text.strip(), validate=True)
    except (binascii.Error, ValueError):
        data = b""
    if len(data) != length:
        raise SystemExit(f"{what} must be the base64 of exactly {length} bytes")
    return data


def private_seed():
    return _decode_base64(os.environ.get("SPARKLE_PRIVATE_KEY", ""), 32, "SPARKLE_PRIVATE_KEY")


def build_number(base, run_number, run_attempt):
    """182.64.1: newer than plain 182 and every earlier run, older than any 183.x."""
    parts = [str(base), str(run_number), str(run_attempt)]
    if not all(re.fullmatch(r"\d+", part) for part in parts):
        raise SystemExit(f"Build number parts must be whole numbers, got {parts}")
    return ".".join(parts)


def version_key(version):
    if not re.fullmatch(r"\d+(\.\d+)*", version or ""):
        raise SystemExit(f"Not a numeric build number: {version!r}")
    return tuple(int(part) for part in version.split("."))


def stamp(plist_path, build):
    """Give this build a feed. Without a key it only gets its build number."""
    path = pathlib.Path(plist_path)
    info = plistlib.loads(path.read_bytes())
    info["CFBundleVersion"] = build
    has_key = bool(os.environ.get("SPARKLE_PRIVATE_KEY", "").strip())
    if has_key:
        info["SUFeedURL"] = FEED_URL
        info["SUPublicEDKey"] = base64.b64encode(public_key(private_seed())).decode()
        info["SUEnableAutomaticChecks"] = True
        info["SUAutomaticallyUpdate"] = True
    path.write_bytes(plistlib.dumps(info, sort_keys=False))
    return has_key


def current_feed_version(feed_path):
    root = ET.fromstring(pathlib.Path(feed_path).read_bytes())
    versions = [
        enclosure.get(f"{{{SPARKLE_NS}}}version") for enclosure in root.iter("enclosure")]
    return max(versions, key=version_key) if versions else None


def appcast(app_plist, dmg_path, signature, url, notes_url, previous=None):
    """Return the feed for one update, or stop if installed apps would reject it."""
    info = plistlib.loads(pathlib.Path(app_plist).read_bytes())
    if info.get("SUFeedURL") != FEED_URL:
        raise SystemExit("The built app does not use the fork's update feed")
    if not url.startswith(DOWNLOAD_PREFIX) or "/untagged-" in url:
        raise SystemExit(f"Not a public release download of this fork: {url}")
    build = info["CFBundleVersion"]
    if previous:
        latest = current_feed_version(previous)
        if latest and version_key(build) <= version_key(latest):
            raise SystemExit(f"Build {build} is not newer than {latest}, which is in the feed")
    dmg = pathlib.Path(dmg_path).read_bytes()
    public = _decode_base64(info["SUPublicEDKey"], 32, "SUPublicEDKey")
    if not verify(public, dmg, _decode_base64(signature, 64, "The update signature")):
        raise SystemExit("The update signature does not match the public key in the app")

    ET.register_namespace("sparkle", SPARKLE_NS)
    sparkle = lambda name: f"{{{SPARKLE_NS}}}{name}"
    short = info["CFBundleShortVersionString"]
    rss = ET.Element("rss", {"version": "2.0"})
    channel = ET.SubElement(rss, "channel")
    ET.SubElement(channel, "title").text = "Dayflow (ollisulopuisto fork) updates"
    ET.SubElement(channel, "language").text = "en"
    item = ET.SubElement(channel, "item")
    ET.SubElement(item, "title").text = f"Version {short} ({build})"
    ET.SubElement(item, "pubDate").text = email.utils.formatdate(usegmt=True)
    ET.SubElement(item, "link").text = notes_url
    ET.SubElement(item, sparkle("minimumSystemVersion")).text = info["LSMinimumSystemVersion"]
    ET.SubElement(item, sparkle("releaseNotesLink")).text = notes_url
    ET.SubElement(item, "enclosure", {
        "url": url,
        sparkle("version"): build,
        sparkle("shortVersionString"): short,
        "length": str(len(dmg)),
        "type": "application/octet-stream",
        sparkle("edSignature"): signature.strip(),
    })
    ET.indent(rss)
    return ET.tostring(rss, encoding="utf-8", xml_declaration=True) + b"\n"


def release_notes(changelog, version, unreleased=False):
    """The changelog section for this build, by exact heading, without the heading."""
    sections = {}
    for section in re.split(r"^## ", changelog, flags=re.MULTILINE)[1:]:
        heading, _, body = section.partition("\n")
        name = re.match(r"\[([^\]]+)\]", heading)
        if name:
            sections.setdefault(name.group(1), body.strip())
    notes = (sections.get("Unreleased") if unreleased else None) or sections.get(version)
    return notes or "See CHANGELOG.md for full details."


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    commands = parser.add_subparsers(dest="command", required=True)
    stamping = commands.add_parser("stamp", help="print the build number written to the plist")
    stamping.add_argument("plist")
    stamping.add_argument("--run-number", required=True)
    stamping.add_argument("--run-attempt", required=True)
    commands.add_parser("check-key", help="stop unless SPARKLE_PRIVATE_KEY is usable")
    notes = commands.add_parser("notes", help="print the release notes for this build")
    notes.add_argument("changelog")
    notes.add_argument("--version", required=True)
    notes.add_argument("--unreleased", action="store_true")
    feed = commands.add_parser("appcast")
    for name in ("app-plist", "dmg", "signature", "url", "notes-url", "out"):
        feed.add_argument(f"--{name}", required=True)
    feed.add_argument("--previous")
    options = parser.parse_args(argv)

    if options.command == "check-key":
        print("Update key OK; public key", base64.b64encode(public_key(private_seed())).decode())
    elif options.command == "notes":
        print(release_notes(
            pathlib.Path(options.changelog).read_text(), options.version, options.unreleased))
    elif options.command == "stamp":
        base = plistlib.loads(pathlib.Path(options.plist).read_bytes())["CFBundleVersion"]
        build = build_number(base, options.run_number, options.run_attempt)
        if not stamp(options.plist, build):
            print("::warning::SPARKLE_PRIVATE_KEY is not set: this build has no update feed.",
                  file=sys.stderr)
        print(build)
    else:
        pathlib.Path(options.out).write_bytes(appcast(
            options.app_plist, options.dmg, options.signature, options.url, options.notes_url,
            options.previous))
        print(f"Wrote {options.out}")


if __name__ == "__main__":
    main(sys.argv[1:])
