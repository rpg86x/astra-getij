"""Build a universal macOS release in an isolated temporary folder."""
from pathlib import Path
import plistlib
import shutil
import struct
import subprocess
import argparse
import hashlib
import tempfile
import zipfile

HERE = Path(__file__).resolve().parent
NAME = 'Astra Getij'
CREDITS = """Astra Getij 1.0   ·   Bronnen / Sources

Nederlands
De animatie verbeeldt de kust bij Kijkduin. Het getij is gebaseerd op Scheveningen.
De wind wordt gemeten bij Hoek van Holland, de golven en watertemperatuur op zee.
Weer- en zeemodellen vullen ontbrekende metingen aan. De weergave is een artistieke
interpretatie. Waarden kunnen vertraagd zijn. Alleen ter informatie. Gebruik deze
weergave niet voor navigatie of beslissingen over veiligheid.

English
The scene depicts the coast near Kijkduin. Tides refer to Scheveningen.
Wind observations come from Hoek van Holland. Wave height and water temperature
are measured offshore. Weather and marine models supplement missing observations.
The scene is an artistic interpretation. Readings may be delayed. For information
only. Do not use this display for navigation or safety decisions.

Rijkswaterstaat   ·   Waterinfo / WaterWebservices
https://waterinfo.rws.nl/
https://rijkswaterstaatdata.nl/waterdata/

Rijkswaterstaat   ·   Hydro Meteo Centrum (HMC API)
https://waterberichtgeving.rws.nl/dynamisch/hmc-api/hmc-api.html
https://waterberichtgeving.rws.nl/dynamisch/hmc-api/getij.json

Open-Meteo   ·   Weer en zee / Weather and marine data (CC BY 4.0)
https://open-meteo.com/
https://open-meteo.com/en/docs
https://open-meteo.com/en/docs/marine-weather-api
https://open-meteo.com/en/licence
https://creativecommons.org/licenses/by/4.0/

Modelbronnen / Model providers, depending on availability
KNMI, DWD, ECMWF, NOAA NCEP, Météo-France and E.U. Copernicus Marine Service.
Marine products generated using E.U. Copernicus Marine Service Information.
https://doi.org/10.48670/moi-00017
https://doi.org/10.48670/moi-00016

Bewerking / Processing
Neerslag omgerekend naar mm/uur. Golfhoogte weergegeven in meters.
Precipitation converted to mm/h. Wave height displayed in metres.
"""

def chunk(tag, data):
    return tag.encode('ascii') + struct.pack('>I', len(data) + 8) + data

def build_icon(work):
    dest = work / 'Getij.iconset'
    subprocess.run([str(work / 'Icon'), str(dest)], check=True)
    records = []
    for points, tags in [(16, ('icp4','ic11')), (32, ('icp5','ic12')),
                         (128, ('ic07','ic13')), (256, ('ic08','ic14')),
                         (512, ('ic09','ic10'))]:
        for suffix, tag in zip(('', '@2x'), tags):
            path = dest / f'icon_{points}x{points}{suffix}.png'
            records.append(chunk(tag, path.read_bytes()))
    return chunk('icns', b''.join(records))

def bundle(work, target, icon, ext, executable, package_type, principal):
    root = target / f'{NAME}.{ext}'
    contents = root / 'Contents'
    resources = contents / 'Resources'
    binaries = contents / 'MacOS'
    for folder in (resources, binaries):
        folder.mkdir(parents=True, exist_ok=True)
    info = dict(CFBundleName=NAME, CFBundleDisplayName=NAME,
                CFBundleExecutable=executable, CFBundleDevelopmentRegion='nl',
                CFBundleLocalizations=['nl', 'en'],
                CFBundleIdentifier='local.rpg86x.astra-getij.' + ext,
                CFBundleInfoDictionaryVersion='6.0', CFBundlePackageType=package_type,
                CFBundleShortVersionString='1.0', CFBundleVersion='1',
                CFBundleIconFile='Getij.icns', LSMinimumSystemVersion='13.0',
                NSHighResolutionCapable=True, NSPrincipalClass=principal)
    if ext == 'app':
        info.update(NSQuitAlwaysKeepsWindows=False, NSSupportsAutomaticTermination=False)
    (contents / 'Info.plist').write_bytes(plistlib.dumps(info))
    (resources / 'Getij.icns').write_bytes(icon)
    (resources / 'Bronnen.txt').write_text(CREDITS, encoding='utf-8')
    temp = binaries / (executable + '.new')
    shutil.copyfile(work / executable, temp)
    temp.chmod(0o755)
    temp.replace(binaries / executable)
    subprocess.run(['codesign', '--force', '--sign', '-', '--timestamp=none', str(root)], check=True)
    subprocess.run(['codesign', '--verify', '--all-architectures', '--strict', '--verbose=2', str(root)], check=True)

def compile_programs(work):
    base = ['xcrun', 'clang', '-fobjc-arc', '-O2', '-Wall', '-Wextra',
            '-mmacosx-version-min=13.0']
    frameworks = ['-framework', 'Cocoa', '-framework', 'QuartzCore',
                  '-framework', 'ImageIO']
    sources = ['Coast.m', 'Scene.m', 'Overlay.m', 'Seascape.m',
               'Tide.m', 'Weather.m', 'Donation.m']
    # The icon renderer only runs on the build Mac.
    subprocess.run(base + ['Icon.m', '-o', str(work / 'Icon')] + frameworks,
                   cwd=HERE, check=True)
    for name, mode in [('GetijPlayer', ['Player.m']),
                       ('GetijSaver', ['-bundle', 'Saver.m', '-framework', 'ScreenSaver'])]:
        binary = work / name
        subprocess.run(base + ['-arch', 'arm64', '-arch', 'x86_64'] + sources +
                       mode + frameworks + ['-o', str(binary)], cwd=HERE, check=True)
        archs = subprocess.check_output(['xcrun', 'lipo', '-archs', str(binary)], text=True)
        if not {'arm64', 'x86_64'}.issubset(archs.split()):
            raise RuntimeError(f'Unexpected architectures for {name}: {archs}')


def release(destination):
    destination.mkdir(parents=True, exist_ok=True)
    filename = 'Astra-Getij-1.0-macOS.zip'
    with tempfile.TemporaryDirectory(prefix='getij-build-') as folder:
        work = Path(folder)
        compile_programs(work)
        icon = build_icon(work)
        target = work / 'Astra Getij 1.0'
        bundle(work, target, icon, 'app', 'GetijPlayer', 'APPL', 'NSApplication')
        bundle(work, target, icon, 'saver', 'GetijSaver', 'BNDL', 'KZScreenSaver')
        guide = 'Lees mij - Read me.txt'
        shutil.copyfile(HERE / guide, target / guide)
        (target / 'Bronnen.txt').write_text(CREDITS, encoding='utf-8')
        archive = work / filename
        with zipfile.ZipFile(archive, 'w', compression=zipfile.ZIP_DEFLATED) as z:
            for path in sorted(target.rglob('*')):
                if path.is_file():
                    z.write(path, path.relative_to(work).as_posix())
        digest = hashlib.sha256(archive.read_bytes()).hexdigest()
        shutil.copyfile(archive, destination / filename)
        (destination / 'SHA256SUMS').write_text(f'{digest}  {filename}\n', encoding='ascii')
        print(destination / filename)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('destination', nargs='?', default='build', type=Path,
                        help='Directory for the ZIP and SHA256SUMS (default: build)')
    release(parser.parse_args().destination.resolve())
