import 'package:flutter_test/flutter_test.dart';
import 'package:qunleashed/components/config.dart';
import 'package:qunleashed/pages/devices/firmware/directory.dart';
import 'package:qunleashed/pages/devices/firmware/matcher.dart';

void main() {
  final donny = QAppConfig.firmware.firmwares.firstWhere(
    (e) => e.shortName == kDonnyBoyShortName,
  );
  final unleashed = FirmwareEntry(
    name: 'Unleashed',
    shortName: 'unlshd',
    icon: 'cfw.png',
    colors: donny.colors,
  );

  Map<String, String> donnyInfo(String version, {String fork = 'DONNY BOY'}) =>
      {
        'firmware.version': version,
        'firmware.origin.fork': fork,
        'firmware.origin.git':
            'https://github.com/luciferbelzebob3-afk/DONNYBOYCZ.git',
      };

  InstallAction resolve({
    FirmwareEntry? entry,
    required String latest,
    required String device,
    required Map<String, String> info,
    String channel = 'release',
  }) => FirmwareMatcher(
    entry: entry ?? donny,
    latestVersion: latest,
    deviceVersion: device,
    deviceInfo: info,
    selectedChannelId: channel,
    selectedVariant: UnleashedVariant.extraPacks,
  ).resolve();

  test('Stejná verze DONNY BOY už nic nenabízí', () {
    expect(
      resolve(latest: 'v1.0.7', device: '1.0.7', info: donnyInfo('1.0.7')),
      InstallAction.noUpdate,
    );
  });

  test('Starší DONNY BOY nabídne aktualizaci', () {
    expect(
      resolve(latest: 'v1.0.7', device: '1.0.5', info: donnyInfo('1.0.5')),
      InstallAction.update,
    );
    expect(
      resolve(latest: 'v1.0.10', device: '1.0.9', info: donnyInfo('1.0.9')),
      InstallAction.update,
    );
  });

  test('Novější vývojové sestavení se nestahuje zpět', () {
    expect(
      resolve(latest: 'v1.0.7', device: '1.0.8a', info: donnyInfo('1.0.8a')),
      InstallAction.noUpdate,
    );
  });

  test('Vývojové sestavení před vydáním nabídne aktualizaci na vydání', () {
    expect(
      resolve(latest: 'v1.0.8', device: '1.0.8a', info: donnyInfo('1.0.8a')),
      InstallAction.update,
    );
  });

  test('Pozná DONNY BOY i podle repozitáře, když fork zůstal Unleashed', () {
    expect(
      resolve(
        latest: 'v1.0.7',
        device: '1.0.6',
        info: donnyInfo('1.0.6', fork: 'Unleashed'),
      ),
      InstallAction.update,
    );
  });

  test('Verze přes BLE s commitem a datem', () {
    expect(
      resolve(
        latest: 'v1.0.7',
        device: 'a1b2c3d4 1.0.7 2026-12-19',
        info: {
          'firmware.origin.fork': 'DONNY BOY',
          'software_revision': 'a1b2c3d4 1.0.7 2026-12-19',
        },
      ),
      InstallAction.noUpdate,
    );
  });

  test('Flipper bez DONNY BOY dostane nabídku instalace', () {
    expect(
      resolve(
        latest: 'v1.0.7',
        device: 'unlshd-097e',
        info: {
          'firmware.version': 'unlshd-097e',
          'firmware.origin.fork': 'Unleashed',
          'firmware.origin.git':
              'https://github.com/DarkFlippers/unleashed-firmware',
        },
      ),
      InstallAction.install,
    );
    expect(
      resolve(
        latest: 'v1.0.7',
        device: '1.1.2',
        info: {'firmware.version': '1.1.2', 'firmware.origin.fork': 'Official'},
      ),
      InstallAction.install,
    );
  });

  test('S DONNY BOY nabídne Unleashed instalaci, ne aktualizaci', () {
    expect(
      resolve(
        entry: unleashed,
        latest: 'unlshd-097',
        device: '1.0.7',
        info: donnyInfo('1.0.7'),
      ),
      InstallAction.install,
    );
  });

  test('Čtení verzí', () {
    expect(parseDonnyBoyVersion('v1.0.7').toString(), '1.0.7');
    expect(parseDonnyBoyVersion('1.0.8a').toString(), '1.0.8a');
    expect(parseDonnyBoyVersion('unlshd-097e'), isNull);
    expect(parseDonnyBoyVersion(null), isNull);
  });
}
