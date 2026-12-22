# macOS's shortcut "Select the previous input source": on / off and its key, or none (macOS's default)
import plistlib, subprocess
out = subprocess.run(["defaults", "export", "com.apple.symbolichotkeys", "-"], check=True, stdout=subprocess.PIPE).stdout
e = plistlib.loads(out).get("AppleSymbolicHotKeys", {}).get("60")
print("none" if e is None else "%s %s" % ("on" if e["enabled"] else "off", e.get("value", {}).get("parameters")))
