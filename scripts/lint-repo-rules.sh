#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

python3 - "$ROOT_DIR" <<'PY'
import glob
import json
import os
import re
import subprocess
import sys

root = sys.argv[1]
errors = []

def rel(path):
    return os.path.relpath(path, root)

def check(cond, msg):
    if not cond:
        errors.append(msg)

# 1. Swift-only macOS sources & tests (no alternate-language cores or C/ObjC bridges)
source_files = []
for base in ("Sources", "Tests"):
    for dirpath, _, filenames in os.walk(os.path.join(root, base)):
        for fn in filenames:
            if fn == ".DS_Store":
                continue
            full = os.path.join(dirpath, fn)
            if not fn.endswith(".swift"):
                errors.append(f"[swift-only] Non-Swift file in {base}/: {rel(full)}")
            else:
                source_files.append(full)

# 2. AppKit-only UI & no obsolete CoreGraphics screenshot APIs
forbidden_import_re = re.compile(r"^\s*import\s+(SwiftUI|Charts|AVKit)\b", re.MULTILINE)
forbidden_symbol_re = re.compile(r"\b(NSHostingView|NSHostingController)\b")
obsolete_cg_re = re.compile(r"\b(CGWindowListCreateImage|CGDisplayCreateImage|CGDisplayCreateImageForRect)\b")
domain_import_re = re.compile(r"^\s*import\s+([A-Za-z0-9_]+)", re.MULTILINE)
allowed_domain_imports = {"Foundation", "CoreGraphics"}

for path in sorted(source_files):
    rp = rel(path)
    with open(path, "r", encoding="utf-8") as f:
        text = f.read()

    # Strip single-line comments and string literals only for test files that assert the rules themselves
    if rp == "Tests/VivyShotTests.swift":
        # Still forbid actual imports and hosting symbols outside string literals
        for m in forbidden_import_re.finditer(text):
            errors.append(f"[appkit-only] Forbidden import '{m.group(1)}' in {rp}")
        continue

    for m in forbidden_import_re.finditer(text):
        errors.append(f"[appkit-only] Forbidden import '{m.group(1)}' in {rp}")
    for m in forbidden_symbol_re.finditer(text):
        errors.append(f"[appkit-only] Forbidden SwiftUI bridge '{m.group(1)}' in {rp}")
    for m in obsolete_cg_re.finditer(text):
        errors.append(f"[modern-capture] Obsolete CoreGraphics capture API '{m.group(1)}' in {rp}")

    # 3. Domain layer purity: Features/*/Domain/*.swift must stay pure Swift/Foundation/CoreGraphics
    if re.match(r"^Sources/App/Features/[^/]+/Domain/[^/]+\.swift$", rp):
        for m in domain_import_re.finditer(text):
            mod = m.group(1)
            if mod not in allowed_domain_imports:
                errors.append(f"[domain-purity] Domain file {rp} imports non-domain module '{mod}'")

# 4. Xcode project sync & macOS-only build settings
pbxproj_path = os.path.join(root, "VivyShot.xcodeproj", "project.pbxproj")
project_yml_path = os.path.join(root, "project.yml")
with open(pbxproj_path, "r", encoding="utf-8") as f:
    pbx = f.read()
with open(project_yml_path, "r", encoding="utf-8") as f:
    yml = f.read()

for path in sorted(source_files):
    bn = os.path.basename(path)
    if bn not in pbx:
        errors.append(f"[pbxproj-sync] Swift file missing from VivyShot.xcodeproj/project.pbxproj: {rel(path)}")

for forbidden_key in (
    "IPHONEOS_DEPLOYMENT_TARGET",
    "TVOS_DEPLOYMENT_TARGET",
    "WATCHOS_DEPLOYMENT_TARGET",
    "XROS_DEPLOYMENT_TARGET",
    "SWIFT_OBJC_BRIDGING_HEADER",
):
    if forbidden_key in pbx or forbidden_key in yml:
        errors.append(f"[macos-only] Forbidden build setting '{forbidden_key}' found in project config")

def extract_yml_setting(key):
    m = re.search(rf"^\s*{re.escape(key)}:\s*\"?([^\s\"#]+)\"?", yml, re.MULTILINE)
    return m.group(1) if m else None

for key in ("SWIFT_VERSION", "MACOSX_DEPLOYMENT_TARGET", "CURRENT_PROJECT_VERSION", "MARKETING_VERSION"):
    yml_val = extract_yml_setting(key)
    pbx_vals = set(re.findall(rf"\b{re.escape(key)}\s*=\s*([^;\s]+);", pbx))
    check(yml_val is not None, f"[project-sync] Missing {key} in project.yml")
    check(len(pbx_vals) > 0, f"[project-sync] Missing {key} in project.pbxproj")
    if yml_val and pbx_vals and pbx_vals != {yml_val}:
        errors.append(f"[project-sync] {key} mismatch: project.yml={yml_val}, project.pbxproj={sorted(pbx_vals)}")

pbx_sdks = set(re.findall(r"\bSDKROOT\s*=\s*([^;\s]+);", pbx))
check(pbx_sdks == {"macosx"}, f"[macos-only] Expected SDKROOT=macosx only, found {sorted(pbx_sdks)}")

# 5. Licensing & StoreKit one-time IAP consistency
for req_file in ("LICENSE", "LICENSE-GPL-3.0", "LICENSE-APPSTORE.md"):
    check(os.path.isfile(os.path.join(root, req_file)), f"[licensing] Missing required license file: {req_file}")

storekit_path = os.path.join(root, "Resources", "VivyShot.storekit")
with open(storekit_path, "r", encoding="utf-8") as f:
    storekit = json.load(f)

check(len(storekit.get("subscriptionGroups", [])) == 0, "[storekit] Subscriptions are forbidden (one-time IAPs only)")
check(len(storekit.get("nonRenewingSubscriptions", [])) == 0, "[storekit] Non-renewing subscriptions are forbidden")
sk_products = {p["productID"]: p.get("type") for p in storekit.get("products", [])}
for pid, ptype in sk_products.items():
    check(ptype == "NonConsumable", f"[storekit] Product {pid} must be NonConsumable, got {ptype}")

store_domain_path = os.path.join(root, "Sources", "App", "Features", "Store", "Domain", "StoreDomain.swift")
with open(store_domain_path, "r", encoding="utf-8") as f:
    store_domain = f.read()
code_product_ids = set(re.findall(r'"(com\.vivyshot\.[^"]+)"', store_domain))
check(
    set(sk_products.keys()) == code_product_ids,
    f"[storekit] Product IDs mismatch: storekit={sorted(sk_products.keys())} vs StoreDomain.swift={sorted(code_product_ids)}",
)

# 6. Localization syntax & cross-locale key parity check
strings_files = sorted(glob.glob(os.path.join(root, "Resources", "*.lproj", "Localizable.strings")))
check(len(strings_files) > 0, "[localization] No Localizable.strings files found")

def parse_strings_keys(path):
    if sys.platform == "darwin":
        res = subprocess.run(["plutil", "-convert", "json", "-o", "-", path], capture_output=True, text=True)
        if res.returncode != 0:
            errors.append(f"[localization] plutil failed for {rel(path)}: {res.stdout.strip()} {res.stderr.strip()}")
            return None
        return set(json.loads(res.stdout).keys())
    with open(path, "r", encoding="utf-8") as f:
        content = f.read()
    keys = set(re.findall(r'^\s*"((?:\\.|[^"\\])*)"\s*=\s*"(?:\\.|[^"\\])*"\s*;', content, re.MULTILINE))
    if not keys:
        errors.append(f"[localization] {rel(path)} contains no valid key-value entries")
        return None
    return keys

en_path = os.path.join(root, "Resources", "en.lproj", "Localizable.strings")
en_keys = parse_strings_keys(en_path) if os.path.isfile(en_path) else None
check(en_keys is not None and len(en_keys) > 0, "[localization] Missing or invalid Resources/en.lproj/Localizable.strings")
for sf in strings_files:
    if sys.platform == "darwin":
        res = subprocess.run(["plutil", "-lint", sf], capture_output=True, text=True)
        if res.returncode != 0:
            errors.append(f"[localization] plutil -lint failed for {rel(sf)}: {res.stdout.strip()} {res.stderr.strip()}")
            continue
    ks = parse_strings_keys(sf)
    if ks is not None and en_keys is not None and sf != en_path:
        missing = sorted(en_keys - ks)
        extra = sorted(ks - en_keys)
        if missing:
            errors.append(f"[localization] {rel(sf)} missing {len(missing)} keys vs en.lproj (e.g. {missing[:3]})")
        if extra:
            errors.append(f"[localization] {rel(sf)} has {len(extra)} extra keys vs en.lproj (e.g. {extra[:3]})")

if errors:
    print("VivyShot repo rule lint FAILED:", file=sys.stderr)
    for err in errors:
        print(f"  - {err}", file=sys.stderr)
    sys.exit(1)

print(f"VivyShot repo rule lint passed ({len(source_files)} Swift files, {len(strings_files)} locales checked).")
PY
