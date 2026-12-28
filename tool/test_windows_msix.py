import io
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch
from xml.etree import ElementTree as ET
from zipfile import ZipFile

import windows_msix as msix


MANIFEST = '''<Package xmlns="http://schemas.microsoft.com/appx/manifest/foundation/windows10"
    xmlns:uap3="http://schemas.microsoft.com/appx/manifest/uap/windows10/3"
    xmlns:uap="http://schemas.microsoft.com/appx/manifest/uap/windows10"
    IgnorableNamespaces="uap3">
  <Identity Name="8B480D1D.Pulse" Version="5.1.47.0" ProcessorArchitecture="x64"
            Publisher="CN=C8ED80F6-9BE8-4B30-8563-A23FC0412C86" />
  <Properties><DisplayName>Pulse ЖКХ</DisplayName>
    <PublisherDisplayName>Shamil Aglarov</PublisherDisplayName></Properties>
  <Dependencies><TargetDeviceFamily Name="Windows.Desktop" MinVersion="10.0.17763.0"
                                    MaxVersionTested="10.0.22621.2506"/></Dependencies>
  <Applications>
    <Application Id="teploserviceflutter" Executable="Pulse.exe" EntryPoint="Windows.FullTrustApplication">
      <uap:VisualElements DisplayName="Pulse ЖКХ" />
    </Application>
  </Applications>
</Package>'''.encode('utf-8')


X64 = b'MZ'.ljust(60, b'\x00') + (64).to_bytes(4, 'little') + b'PE\x00\x00\x64\x86'


def archive(target, manifest, *, dll=X64):
    with ZipFile(target, 'w') as package:
        package.writestr('AppxManifest.xml', manifest)
        package.writestr('Pulse.exe', X64)
        if dll is not None:
            package.writestr('wns/PulseWns.dll', dll)
    return target


class StoreManifestTest(unittest.TestCase):
    def test_existing_extensions_and_store_identity_survive_repeated_configuration(self):
        source = MANIFEST.replace(b'</Application>', b'''
          <Extensions>
            <uap:Extension Category="windows.protocol"><uap:Protocol Name="pulse"/></uap:Extension>
          </Extensions></Application>''')
        data = msix.configure_manifest(source)
        self.assertEqual(ET.canonicalize(msix.configure_manifest(data)), ET.canonicalize(data))
        self.assertIn(b'xmlns:uap3=', data)
        self.assertIn(b'Name="pulse"', data)
        root = ET.fromstring(data)
        ns = msix.NAMESPACES
        self.assertEqual(root.find('Identity', ns).attrib, ET.fromstring(source).find('Identity', ns).attrib)
        self.assertEqual(root.find('Dependencies/PackageDependency', ns).attrib, {
            'Name': 'Microsoft.WindowsAppRuntime.1.8',
            'Publisher': 'CN=Microsoft Corporation, O=Microsoft Corporation, L=Redmond, S=Washington, C=US',
            'MinVersion': '8000.994.2142.0',
        })
        extensions = root.find('Applications/Application/Extensions', ns)
        servers = extensions.findall('com:Extension/com:ComServer/com:ExeServer', ns)
        self.assertEqual(len(servers), 2)
        toast = extensions.find('desktop:Extension/desktop:ToastNotificationActivation', ns)
        self.assertEqual(toast.attrib['ToastActivatorCLSID'], 'adf4099b-0f65-4904-a630-bd7d1adc4ad6')
        self.assertEqual({
            (s.attrib['Executable'], s.attrib['Arguments']): s.find('com:Class', ns).attrib['Id']
            for s in servers
        }, {
            ('Pulse.exe', '----WindowsAppRuntimePushServer:'): '6c8cf545-a08c-40e6-a222-7e10a01611b1',
            ('Pulse.exe', '----AppNotificationActivated:'): toast.attrib['ToastActivatorCLSID'],
        })

    def test_wrong_identity_or_conflicting_com_registration_blocks_packaging(self):
        configured = msix.configure_manifest(MANIFEST)
        for old, new in (
            (b'8B480D1D.Pulse', b'8B480D1D.Other'),
            (b'CN=C8ED80F6-9BE8-4B30-8563-A23FC0412C86', b'CN=1234'),
            (b'Shamil Aglarov', b'Wrong Publisher'),
            ('<DisplayName>Pulse ЖКХ'.encode(), b'<DisplayName>Other'),
            ('VisualElements DisplayName="Pulse ЖКХ"'.encode(),
             b'VisualElements DisplayName="Other"'),
            (b'teploserviceflutter', b'other'),
            (b'x64', b'arm64'),
            (msix.PUSH_ID.encode(), b'c282656a-2c77-4cbc-8f83-e68c4e0e0ab5'),
            (msix.RUNTIME_VERSION.encode(), b'1.0.0.0'),
        ):
            with self.subTest(old=old), self.assertRaises(ValueError):
                msix.configure_manifest(configured.replace(old, new))

    def test_verify_checks_final_archive_without_repairing_it(self):
        configured = msix.configure_manifest(MANIFEST)
        msix.verify_package(archive(io.BytesIO(), configured))
        with self.assertRaises(ValueError):
            msix.verify_package(archive(io.BytesIO(), MANIFEST))
        with self.assertRaises(KeyError):
            msix.verify_package(archive(io.BytesIO(), configured, dll=None))
        with self.assertRaisesRegex(ValueError, 'x64'):
            msix.verify_package(archive(io.BytesIO(), configured, dll=X64[:-2] + b'\x4c\x01'))

    def test_build_places_bridge_between_plugin_build_and_pack(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            release = root / 'build/windows/x64/runner/Release'
            release.mkdir(parents=True)
            (release / 'Pulse.exe').write_bytes(b'MZ')
            manifest = release / 'AppxManifest.xml'
            stages = []

            def run(args, cwd, check):
                self.assertEqual(cwd, root)
                self.assertTrue(check)
                if args[0] == 'pwsh':
                    self.assertEqual(args[-3:], ['windows/wns/build.ps1', '-Destination', release])
                    stages.append('bridge')
                elif args[2] == 'msix:build':
                    manifest.write_bytes(MANIFEST)
                    stages.append(args[2])
                elif args[2] == 'msix:pack':
                    archive(release / 'fixture.msix', manifest.read_bytes())
                    stages.append(args[2])

            with patch.object(msix, 'ROOT', root), patch.object(msix.shutil, 'which', return_value='dart'):
                with patch.object(subprocess, 'run', side_effect=run):
                    msix.build()
                self.assertEqual(stages, ['msix:build', 'bridge', 'msix:pack'])


if __name__ == '__main__':
    unittest.main()
