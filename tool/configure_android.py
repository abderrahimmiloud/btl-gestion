"""Réglages Android ajoutés après `flutter create` (utilisé par GitHub Actions).

- permission Internet (Supabase)
- nom de l'application (argument 1, par défaut « BTL Gestion »)
- autorisation d'ouvrir le téléphone, WhatsApp et les liens
"""
import pathlib
import re
import sys

LABEL = sys.argv[1] if len(sys.argv) > 1 else "BTL Gestion"

manifest = pathlib.Path("android/app/src/main/AndroidManifest.xml")
xml = manifest.read_text(encoding="utf-8")

if "android.permission.INTERNET" not in xml:
    xml = xml.replace(
        "<application",
        '<uses-permission android:name="android.permission.INTERNET"/>\n    <application',
        1,
    )

xml = re.sub(r'android:label="[^"]*"', f'android:label="{LABEL}"', xml, count=1)

intents = """
        <intent>
            <action android:name="android.intent.action.DIAL" />
            <data android:scheme="tel" />
        </intent>
        <intent>
            <action android:name="android.intent.action.VIEW" />
            <data android:scheme="https" />
        </intent>"""

if 'android:scheme="tel"' not in xml:
    if "<queries>" in xml:
        xml = xml.replace("<queries>", "<queries>" + intents, 1)
    else:
        xml = xml.replace("</manifest>", "    <queries>" + intents + "\n    </queries>\n</manifest>", 1)

manifest.write_text(xml, encoding="utf-8")
print("AndroidManifest.xml configuré")
