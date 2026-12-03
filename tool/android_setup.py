"""Prépare le projet Android généré par `flutter create` : permissions (internet, caméra, GPS) et nom de l'application.
Usage (depuis la racine du projet) :  python3 tool/android_setup.py"""
import pathlib, re

p = pathlib.Path('android/app/src/main/AndroidManifest.xml')
s = p.read_text(encoding='utf-8')
lines = [
    '<uses-permission android:name="android.permission.INTERNET"/>',
    '<uses-permission android:name="android.permission.CAMERA"/>',
    '<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>',
    '<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>',
    '<uses-feature android:name="android.hardware.camera" android:required="false"/>',
    '<uses-feature android:name="android.hardware.location.gps" android:required="false"/>',
]
add = ''.join(f'    {l}\n' for l in lines if l.split('"')[1] not in s)
s = s.replace('<application', add + '    <application', 1)
s = re.sub(r'android:label="[^"]*"', 'android:label="Facturation"', s, count=1)
p.write_text(s, encoding='utf-8')
print('AndroidManifest.xml préparé.')
