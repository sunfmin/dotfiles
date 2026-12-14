#!/usr/bin/env bash
# Re-export iTerm's settings from its live plist into this repo: the Default
# profile (iterm/Default.json) and the curated app-level keys
# (iterm/app-prefs.json). iTerm's config can't be a symlink, since the plist
# holds other state too, so this is the way back from the machine to the repo;
# install.sh merges the two files into the plist the other way.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
plist="$HOME/Library/Preferences/com.googlecode.iterm2.plist"
python3 - "$plist" "$here" <<'PY'
import json, os, plistlib, sys
plist, here = sys.argv[1], sys.argv[2]
keys = ['HapticFeedbackForEsc', 'SoundForEsc', 'VisualIndicatorForEsc',
        'HideTab', 'LeftTabBarWidth', 'PointerActions', 'TabViewType', 'findMode_iTerm']
with open(plist, 'rb') as f:
    d = plistlib.load(f)
guid = d['Default Bookmark Guid']
profile = next(b for b in d['New Bookmarks'] if b.get('Guid') == guid)
with open(os.path.join(here, 'Default.json'), 'w') as f:
    json.dump({'Profiles': [profile]}, f, indent=2, default=str)
    f.write('\n')
with open(os.path.join(here, 'app-prefs.json'), 'w') as f:
    json.dump({k: d[k] for k in keys if k in d}, f, indent=2, default=str)
    f.write('\n')
print(f"exported profile {profile.get('Name')!r} (Guid {guid}) and app-level keys")
PY
