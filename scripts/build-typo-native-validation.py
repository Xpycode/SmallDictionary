#!/usr/bin/env python3
"""Build-only TS-3 native fixture. Does not launch any app or run app-hosted tests."""
import hashlib
import json
from pathlib import Path
import plistlib
import shlex
import subprocess
import datetime

root = Path(__file__).resolve().parent.parent
out = root / '04_Exports/TypoSuggestions/Wave3/NativeHarness'
out.mkdir(parents=True, exist_ok=True)
app = out / 'TypoNativeValidation.app'
macos = app / 'Contents/MacOS'
macos.mkdir(parents=True, exist_ok=True)
source_root = root / '01_Project/SmallDictionary'
paths = [source_root / path for path in [
    'Services/PersonalDictionaryStore.swift', 'Views/PersonalDictionaryActions.swift',
    'Services/DictionaryModels.swift', 'Services/DictionaryStore.swift',
    'Services/Fold.swift', 'Services/SpellingSuggestions.swift',
    'Services/WordInfo.swift', 'Views/ModeBar.swift', 'Model/AppSettings.swift',
    'ViewModels/LookupViewModel.swift', 'Views/LookupPresentation.swift',
    'Views/PanelPresentation.swift', 'Views/PanelRootView.swift',
    'Views/ResultsList.swift', 'Views/SuggestionList.swift',
    'Views/SearchField.swift', 'Views/EmptyStateView.swift', 'Panel/PanelPalette.swift',
]] + [root / 'scripts/typo-native-validation.swift']
command = ['xcrun', 'swiftc', '-swift-version', '6', '-parse-as-library',
           '-target', 'arm64-apple-macosx15.0', '-module-cache-path', str(out / 'ModuleCache'),
           '-module-name', 'TypoNativeValidation', '-g', *map(str, paths),
           '-o', str(macos / 'TypoNativeValidation')]
record = {'timestamp': datetime.datetime.now(datetime.timezone.utc).isoformat(),
          'cwd': str(root), 'command': shlex.join(command),
          'effect': 'compile/link only; no launch; no production defaults/profile/hotkey access',
          'sources': {str(p): hashlib.sha256(p.read_bytes()).hexdigest() for p in paths}}
with (out / 'build.log').open('w') as log:
    result = subprocess.run(command, cwd=root, stdout=log, stderr=subprocess.STDOUT)
record['exit_status'] = result.returncode
if result.returncode == 0:
    with (app / 'Contents/Info.plist').open('wb') as f:
        plistlib.dump({'CFBundleExecutable': 'TypoNativeValidation', 'CFBundleName': 'TypoNativeValidation',
            'CFBundleIdentifier': 'com.lucesumbrarum.SmallDictionary.TS3NativeValidation',
            'CFBundlePackageType': 'APPL', 'CFBundleVersion': '1', 'CFBundleShortVersionString': '1.0',
            'LSMinimumSystemVersion': '15.0', 'NSPrincipalClass': 'NSApplication'}, f)
    record['binary_sha256'] = hashlib.sha256((macos / 'TypoNativeValidation').read_bytes()).hexdigest()
    record['artifact'] = str(app)
(out / 'build.json').write_text(json.dumps(record, indent=2) + '\n')
print(json.dumps(record, indent=2))
raise SystemExit(result.returncode)
