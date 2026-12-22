"""Validate the embedded widget and the shared container in both signatures."""

import plistlib
import subprocess
import sys
from pathlib import Path


def metadata(bundle):
    return plistlib.loads((bundle / "Contents" / "Info.plist").read_bytes())


def entitlements(bundle):
    result = subprocess.run(["codesign", "-d", "--entitlements", "-", "--xml", bundle],
                            check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    return plistlib.loads(result.stdout)


app = Path(sys.argv[1])
widget = app / "Contents/PlugIns/AIUsageWidget.appex"
host, extension = metadata(app), metadata(widget)
assert extension["CFBundleIdentifier"] == host["CFBundleIdentifier"] + ".widget"
assert extension["NSExtension"]["NSExtensionPointIdentifier"] == "com.apple.widgetkit-extension"
for key in ["CFBundleShortVersionString", "CFBundleVersion", "LSMinimumSystemVersion"]:
    assert host[key] == extension[key], key
assert any("aiusage" in item["CFBundleURLSchemes"] for item in host["CFBundleURLTypes"])
for asset in ["cursor.svg", "codex.svg", "en.lproj/Localizable.strings", "ru.lproj/Localizable.strings"]:
    assert (widget / "Contents/Resources" / asset).read_bytes() == (app / "Contents/Resources" / asset).read_bytes()
group = "com.apple.security.application-groups"
app_rights, widget_rights = entitlements(app), entitlements(widget)
assert app_rights[group] == widget_rights[group] and len(widget_rights[group]) == 1
assert widget_rights["com.apple.security.app-sandbox"]
assert not widget_rights.get("com.apple.security.network.client")
if "--release" in sys.argv:
    team = widget_rights[group][0].split(".")[0]
    for bundle in [app, widget]:
        signature = subprocess.check_output(["codesign", "-dv", bundle], stderr=subprocess.STDOUT, text=True)
        assert f"TeamIdentifier={team}" in signature.splitlines()
print("Validated WidgetKit bundle, resources and App Group entitlements")
