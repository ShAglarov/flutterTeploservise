"""Build the Store MSIX after 'flutter build windows --release' and the EXE installer."""

from pathlib import Path
import shutil
import struct
import subprocess
from xml.dom import minidom
from zipfile import ZipFile


ROOT = Path(__file__).resolve().parents[1]
PUBLISHER = 'CN=C8ED80F6-9BE8-4B30-8563-A23FC0412C86'
STORE_NAME = 'Pulse ЖКХ'
STORE_PUBLISHER_NAME = 'Shamil Aglarov'
# This CLSID is the Entra application ID. The service principal's object ID
# belongs in CreateChannelAsync, never in the manifest or the toast activator.
PUSH_ID = '6c8cf545-a08c-40e6-a222-7e10a01611b1'
TOAST_ID = 'adf4099b-0f65-4904-a630-bd7d1adc4ad6'
RUNTIME = 'Microsoft.WindowsAppRuntime.1.8'
RUNTIME_PUBLISHER = 'CN=Microsoft Corporation, O=Microsoft Corporation, L=Redmond, S=Washington, C=US'
# Framework package in Microsoft.WindowsAppSDK.Runtime 1.8.260921001.
RUNTIME_VERSION = '8000.994.2142.0'
NAMESPACES = {
    '': 'http://schemas.microsoft.com/appx/manifest/foundation/windows10',
    'uap': 'http://schemas.microsoft.com/appx/manifest/uap/windows10',
    'com': 'http://schemas.microsoft.com/appx/manifest/com/windows10',
    'desktop': 'http://schemas.microsoft.com/appx/manifest/desktop/windows10',
}


def configure_manifest(data: bytes, *, verify=False) -> bytes:
    # Keep every original xmlns declaration, even unused prefixes referenced
    # only in IgnorableNamespaces. The MSIX plugin generates the rest of the XML.
    doc = minidom.parseString(data)
    package = doc.documentElement
    if package.tagName != 'Package' or package.namespaceURI != NAMESPACES['']:
        raise ValueError('Expected Windows 10 package manifest')
    for prefix in ('com', 'desktop'):
        attr = f'xmlns:{prefix}'
        if not verify and not package.hasAttribute(attr):
            package.setAttribute(attr, NAMESPACES[prefix])
        if package.getAttribute(attr) != NAMESPACES[prefix]:
            raise ValueError(f'Invalid {attr}')

    def element(parent, tag, *, required=False, key=None, **attrs):
        namespace = NAMESPACES[tag.rpartition(':')[0]]
        matches = [
            node for node in parent.childNodes
            if node.nodeType == node.ELEMENT_NODE and node.namespaceURI == namespace
            and node.localName == tag.rpartition(':')[2]
            and (key is None or node.getAttribute(key) == attrs[key])
        ]
        if not matches and not (required or verify):
            node = doc.createElementNS(namespace, tag)
            for name, value in attrs.items():
                node.setAttribute(name, value)
            return parent.appendChild(node)
        if len(matches) != 1 or any(matches[0].getAttribute(k) != v for k, v in attrs.items()):
            raise ValueError(f'Missing, duplicate or conflicting {tag} {attrs}')
        return matches[0]

    # Preserve the PFN and application ID used for existing Store installations.
    element(package, 'Identity', required=True, Name='8B480D1D.Pulse',
            Publisher=PUBLISHER, ProcessorArchitecture='x64')
    properties = element(package, 'Properties', required=True)
    for tag, expected in (('DisplayName', STORE_NAME),
                          ('PublisherDisplayName', STORE_PUBLISHER_NAME)):
        node = element(properties, tag, required=True)
        if len(node.childNodes) != 1 or node.firstChild.nodeValue != expected:
            raise ValueError(f'Unexpected Store {tag}')
    dependencies = element(package, 'Dependencies', required=True)
    element(dependencies, 'PackageDependency', key='Name', Name=RUNTIME,
            Publisher=RUNTIME_PUBLISHER, MinVersion=RUNTIME_VERSION)
    apps = element(package, 'Applications', required=True)
    app = element(apps, 'Application', required=True, Id='teploserviceflutter',
                  Executable='Pulse.exe', EntryPoint='Windows.FullTrustApplication')
    element(app, 'uap:VisualElements', required=True, DisplayName=STORE_NAME)
    extensions = element(app, 'Extensions')
    activation = element(extensions, 'desktop:Extension', key='Category',
                         Category='windows.toastNotificationActivation')
    element(activation, 'desktop:ToastNotificationActivation', ToastActivatorCLSID=TOAST_ID)
    registration = element(extensions, 'com:Extension', key='Category', Category='windows.comServer')
    server = element(registration, 'com:ComServer')
    for arguments, clsid, title in (
        ('----WindowsAppRuntimePushServer:', PUSH_ID, 'Windows App SDK Push'),
        ('----AppNotificationActivated:', TOAST_ID, 'Pulse Notifications'),
    ):
        exe = element(server, 'com:ExeServer', key='Arguments', Executable='Pulse.exe',
                      DisplayName=STORE_NAME, Arguments=arguments)
        element(exe, 'com:Class', Id=clsid, DisplayName=title)
        classes = doc.getElementsByTagNameNS(NAMESPACES['com'], 'Class')
        if sum(c.getAttribute('Id').lower() == clsid for c in classes) != 1:
            raise ValueError(f'Duplicate COM activator {clsid}')
    return doc.toxml(encoding='utf-8')


def verify_package(path: Path):
    with ZipFile(path) as package:
        configure_manifest(package.read('AppxManifest.xml'), verify=True)
        for name in ('Pulse.exe', 'wns/PulseWns.dll'):
            with package.open(name) as binary:
                # Check the PE signature and x64 machine field in the archive,
                # not just the MSIX architecture declared by the Flutter plugin.
                header = binary.read(64)
                if len(header) != 64 or header[:2] != b'MZ':
                    raise ValueError(f'Invalid Windows binary {name}')
                binary.seek(struct.unpack_from('<I', header, 60)[0])
                if binary.read(6) != b'PE\x00\x00\x64\x86':
                    raise ValueError(f'Expected an x64 binary for {name}')


def build():
    release = ROOT / 'build/windows/x64/runner/Release'
    dart = shutil.which('dart')
    if not dart or not (release / 'Pulse.exe').is_file():
        raise RuntimeError('Run flutter build windows --release before packaging')

    # Supported msix plugin customization path. msix:create would regenerate
    # AppxManifest.xml, losing both COM registrations and the framework.
    options = ['--install-certificate', 'false', '--build-windows', 'false']
    subprocess.run([dart, 'run', 'msix:build', *options], cwd=ROOT, check=True)
    subprocess.run(['pwsh', '-NoProfile', '-File', 'windows/wns/build.ps1',
                    '-Destination', release], cwd=ROOT, check=True)
    manifest = release / 'AppxManifest.xml'
    manifest.write_bytes(configure_manifest(manifest.read_bytes()))
    subprocess.run([dart, 'run', 'msix:pack', *options], cwd=ROOT, check=True)
    [package] = release.glob('*.msix')
    verify_package(package)
    print(f'Verified Pulse WNS, toast activation and {RUNTIME} in {package.name}')


if __name__ == '__main__':
    build()
