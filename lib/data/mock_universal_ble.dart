import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:universal_ble/universal_ble.dart';

/// Mock implementation of [UniversalBlePlatform] for testing and screenshots.
///
/// The mock exposes a fixed set of generic peripherals (sensor, tracker, media
/// player, LED strip, lock, thermometer and one unnamed device) so screenshots
/// can be regenerated deterministically without a Bluetooth adapter and without
/// showing any real products.
class MockUniversalBle extends UniversalBlePlatform {
  final Map<String, BleConnectionState> _connectionStateMap = {};
  final Map<String, Uint8List> _characteristicValues = {};
  final Set<String> _subscribedCharacteristics = {};
  bool _isScanning = false;

  final List<_MockPeripheral> _peripherals = _MockPeripheral.scenario();

  Uint8List _descriptorValue = utf8.encode('Result');

  _MockPeripheral? _peripheralFor(String deviceId) {
    for (final peripheral in _peripherals) {
      if (peripheral.id.toLowerCase() == deviceId.toLowerCase()) {
        return peripheral;
      }
    }
    return null;
  }

  String _normalize(String uuid) => BleUuidParser.string(uuid);

  @override
  Future<void> startScan({
    ScanFilter? scanFilter,
    PlatformConfig? platformConfig,
  }) async {
    _isScanning = true;
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    for (final peripheral in _peripherals) {
      updateScanResult(
        BleDevice(
          deviceId: peripheral.id,
          name: peripheral.name,
          rssi: peripheral.rssi,
          paired: peripheral.paired,
          services: peripheral.advertisedServices,
          manufacturerDataList: peripheral.manufacturerData,
          timestamp: timestamp,
        ),
      );
    }
  }

  @override
  Future<void> stopScan() async {
    _isScanning = false;
  }

  @override
  Future<bool> isScanning() async {
    return _isScanning;
  }

  @override
  Future<void> connect(
    String deviceId, {
    bool autoConnect = false,
    Duration? connectionTimeout,
    ConnectionPlatformConfig? platformConfig,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    _connectionStateMap[deviceId] = BleConnectionState.connected;
    updateConnection(deviceId, true);
  }

  @override
  Future<void> disconnect(String deviceId) async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    _connectionStateMap[deviceId] = BleConnectionState.disconnected;
    updateConnection(deviceId, false);
  }

  @override
  Future<List<BleService>> discoverServices(
    String deviceId,
    bool withDescriptors, {
    DiscoverServicesPlatformConfig? platformConfig,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    return _peripheralFor(deviceId)?.services ?? const [];
  }

  @override
  Future<bool> enableBluetooth() async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    return true;
  }

  @override
  Future<bool> disableBluetooth() async {
    return true;
  }

  @override
  Future<AvailabilityState> getBluetoothAvailabilityState() async {
    return AvailabilityState.poweredOn;
  }

  @override
  Future<List<BleDevice>> getSystemDevices(List<String>? withServices) async {
    final peripheral = _peripherals.first;
    return [
      BleDevice(
        deviceId: peripheral.id,
        name: peripheral.name,
        rssi: peripheral.rssi,
        paired: peripheral.paired,
        services: peripheral.advertisedServices,
        manufacturerDataList: peripheral.manufacturerData,
        isSystemDevice: true,
      ),
    ];
  }

  @override
  Future<Uint8List> readValue(
    String deviceId,
    String service,
    String characteristic, {
    final Duration? timeout,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 150));
    final key = _normalize(characteristic);
    return _characteristicValues[key] ??
        _peripheralFor(deviceId)?.values[key] ??
        utf8.encode('OK');
  }

  @override
  Future<void> writeValue(
    String deviceId,
    String service,
    String characteristic,
    Uint8List value,
    BleOutputProperty bleOutputProperty,
  ) async {
    await Future<void>.delayed(const Duration(milliseconds: 150));
    _characteristicValues[_normalize(characteristic)] = value;
  }

  @override
  Future<Uint8List> readDescriptorValue(
    String deviceId,
    String service,
    String characteristic,
    String descriptor, {
    Duration? timeout,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 150));
    return _descriptorValue;
  }

  @override
  Future<void> writeDescriptorValue(
    String deviceId,
    String service,
    String characteristic,
    String descriptor,
    Uint8List value,
  ) async {
    await Future<void>.delayed(const Duration(milliseconds: 150));
    _descriptorValue = value;
  }

  @override
  Future<int> requestMtu(String deviceId, int expectedMtu) async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    return 247;
  }

  @override
  Future<int> readRssi(String deviceId) async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    return _peripheralFor(deviceId)?.rssi ?? -50;
  }

  @override
  Future<void> setNotifiable(
    String deviceId,
    String service,
    String characteristic,
    BleInputProperty bleInputProperty,
  ) async {
    final key = _normalize(characteristic);
    if (bleInputProperty == BleInputProperty.disabled) {
      _subscribedCharacteristics.remove(key);
      return;
    }

    _subscribedCharacteristics.add(key);
    final value = _peripheralFor(deviceId)?.values[key];
    if (value == null) return;

    // Emit one notification shortly after subscribing so the log panel shows a
    // live value without depending on wall-clock timing.
    unawaited(
      Future<void>.delayed(const Duration(milliseconds: 300)).then((_) {
        if (!_subscribedCharacteristics.contains(key)) return;
        updateCharacteristicValue(
          deviceId,
          characteristic,
          value,
          DateTime.now().millisecondsSinceEpoch,
        );
      }),
    );
  }

  @override
  Future<bool> isPaired(String deviceId) async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    return _peripheralFor(deviceId)?.paired ?? false;
  }

  @override
  Future<bool> pair(String deviceId) async {
    updatePairingState(deviceId, true);
    return true;
  }

  @override
  Future<void> unpair(String deviceId) async {
    updatePairingState(deviceId, false);
  }

  @override
  Future<BleConnectionState> getConnectionState(String deviceId) async {
    return _connectionStateMap[deviceId] ?? BleConnectionState.disconnected;
  }

  @override
  Future<void> requestPermissions({
    bool withAndroidFineLocation = false,
  }) async {
    return;
  }

  @override
  Future<void> requestConnectionPriority(
    String deviceId,
    BleConnectionPriority priority,
  ) async {}
}

/// A peripheral returned by [MockUniversalBle.startScan].
class _MockPeripheral {
  final String id;
  final String? name;
  final int rssi;
  final bool paired;
  final List<ManufacturerData> manufacturerData;
  final List<String> advertisedServices;
  final List<BleService> services;
  final Map<String, Uint8List> values;

  const _MockPeripheral({
    required this.id,
    required this.name,
    required this.rssi,
    required this.paired,
    required this.manufacturerData,
    required this.advertisedServices,
    required this.services,
    required this.values,
  });

  /// Fixed, generic peripherals so every scan returns the same results.
  static List<_MockPeripheral> scenario() {
    return [
      _peripheral(
        id: '77069161-E2FE-7C83-1FF5-11D04604D2B8',
        name: 'BLE Sensor',
        rssi: -43,
        companyId: 0x1357,
        companyPayload: const [0x01, 0x02, 0x03, 0x04],
        advertisedServices: ['180f', '180a', '1805'],
        gatt: (deviceId) => [
          _service(deviceId, '180f', [
            _characteristic(deviceId, '180f', '2a19', [
              CharacteristicProperty.read,
              CharacteristicProperty.notify,
            ]),
          ]),
          _service(deviceId, '180a', [
            _characteristic(deviceId, '180a', '2a29', [
              CharacteristicProperty.read,
            ]),
            _characteristic(deviceId, '180a', '2a24', [
              CharacteristicProperty.read,
            ]),
            _characteristic(deviceId, '180a', '2a26', [
              CharacteristicProperty.read,
            ]),
            _characteristic(deviceId, '180a', '2a25', [
              CharacteristicProperty.read,
            ]),
          ]),
          _service(deviceId, '1805', [
            _characteristic(deviceId, '1805', '2a2b', [
              CharacteristicProperty.read,
              CharacteristicProperty.write,
              CharacteristicProperty.notify,
            ]),
          ]),
        ],
        values: {
          '2a19': Uint8List.fromList([87]),
          '2a29': Uint8List.fromList(utf8.encode('Acme Devices')),
          '2a24': Uint8List.fromList(utf8.encode('BLE Sensor')),
          '2a26': Uint8List.fromList(utf8.encode('1.4.2')),
          '2a25': Uint8List.fromList(utf8.encode('SN-0001')),
          '2a2b': Uint8List.fromList(
            utf8.encode('2026-01-15 09:41:00'),
          ),
        },
      ),
      _peripheral(
        id: 'F66142E8-EC83-7CDF-A87B-3141A5841F02',
        name: 'Smart TV',
        rssi: -71,
        companyId: 0x2468,
        companyPayload: const [0x01, 0x03, 0x00, 0x02],
        advertisedServices: ['11112222-3333-4444-5555-666677778888'],
        gatt: (deviceId) => [
          _service(
            deviceId,
            '11112222-3333-4444-5555-666677778888',
            [
              _characteristic(
                deviceId,
                '11112222-3333-4444-5555-666677778888',
                '11112222-3333-4444-5555-666677778889',
                [CharacteristicProperty.read, CharacteristicProperty.notify],
              ),
              _characteristic(
                deviceId,
                '11112222-3333-4444-5555-666677778888',
                '11112222-3333-4444-5555-66667777888a',
                [CharacteristicProperty.write],
              ),
            ],
          ),
        ],
        values: {
          '11112222-3333-4444-5555-666677778889':
              Uint8List.fromList(utf8.encode('Ready')),
        },
      ),
      _peripheral(
        id: 'CC1B5CC0-5407-9B90-4C42-734DB7B785C4',
        name: null,
        rssi: -84,
        companyId: 0x3A5C,
        companyPayload: const [0x01, 0x04, 0x00, 0x00],
        advertisedServices: const [],
        gatt: (deviceId) => const [],
        values: const {},
      ),
      _peripheral(
        id: '1CA7AB23-792D-0DAD-C99C-6D224613A30D',
        name: 'LED Strip',
        rssi: -74,
        companyId: 0x4B6D,
        companyPayload: const [0x01, 0x01, 0x00, 0x00, 0x00],
        advertisedServices: ['b1c2d3e4-f5a6-7890-bcde-f01234567890'],
        gatt: (deviceId) => [_customService(deviceId)],
        values: {
          'b1c2d3e4-f5a6-7890-bcde-f01234567892':
              Uint8List.fromList([0x33, 0x01, 0x01]),
        },
      ),
      _peripheral(
        id: 'E9A650D3-FD68-464B-3B37-01FC63D94F17',
        name: 'Temperature Sensor',
        rssi: -86,
        companyId: 0x5C7E,
        companyPayload: const [0x01, 0x01, 0x00, 0x00, 0x00],
        advertisedServices: ['181a'],
        gatt: (deviceId) => [
          _service(deviceId, '181a', [
            _characteristic(deviceId, '181a', '2a6e', [
              CharacteristicProperty.read,
              CharacteristicProperty.notify,
            ]),
          ]),
        ],
        values: {
          '2a6e': Uint8List.fromList([0x6C, 0x09]),
        },
      ),
      _peripheral(
        id: 'DD002E24-D968-61BC-C3A1-88D03BB83E4A',
        name: 'Heart Rate Monitor',
        rssi: -63,
        companyId: 0x1A2B,
        companyPayload: const [0x01, 0x01, 0x00, 0x00, 0x00],
        advertisedServices: ['180d', '180f'],
        gatt: (deviceId) => [
          _service(deviceId, '180d', [
            _characteristic(deviceId, '180d', '2a37', [
              CharacteristicProperty.notify,
            ]),
          ]),
          _service(deviceId, '180f', [
            _characteristic(deviceId, '180f', '2a19', [
              CharacteristicProperty.read,
              CharacteristicProperty.notify,
            ]),
          ]),
        ],
        values: {
          '2a37': Uint8List.fromList([0x00, 0x4B]),
          '2a19': Uint8List.fromList([92]),
        },
      ),
      _peripheral(
        id: '19612D15-927B-F798-832A-911DA34BFD54',
        name: 'Fitness Tracker',
        rssi: -72,
        companyId: 0x2C3D,
        companyPayload: const [0x01, 0x01, 0x00, 0x00, 0x00],
        advertisedServices: ['b1c2d3e4-f5a6-7890-bcde-f01234567890'],
        gatt: (deviceId) => [_customService(deviceId)],
        values: {
          'b1c2d3e4-f5a6-7890-bcde-f01234567892':
              Uint8List.fromList([0x33, 0x01, 0x01]),
        },
      ),
      _peripheral(
        id: 'C62970AF-16AD-E268-CC96-33C9292AA999',
        name: 'Smart Lock',
        rssi: -75,
        companyId: 0x1234,
        companyPayload: const [0x01, 0x01, 0x00, 0x00, 0x00],
        advertisedServices: ['b1c2d3e4-f5a6-7890-bcde-f01234567890'],
        gatt: (deviceId) => [_customService(deviceId)],
        values: {
          'b1c2d3e4-f5a6-7890-bcde-f01234567892':
              Uint8List.fromList([0x33, 0x01, 0x01]),
        },
      ),
    ];
  }

  static _MockPeripheral _peripheral({
    required String id,
    required String? name,
    required int rssi,
    required int companyId,
    required List<int> companyPayload,
    required List<String> advertisedServices,
    required List<BleService> Function(String deviceId) gatt,
    required Map<String, Uint8List> values,
    bool paired = false,
  }) {
    return _MockPeripheral(
      id: id,
      name: name,
      rssi: rssi,
      paired: paired,
      manufacturerData: [
        ManufacturerData(companyId, Uint8List.fromList(companyPayload)),
      ],
      advertisedServices: advertisedServices,
      services: gatt(id),
      values: {
        for (final entry in values.entries)
          BleUuidParser.string(entry.key): entry.value,
      },
    );
  }

  static BleService _customService(String deviceId) {
    const serviceUuid = 'b1c2d3e4-f5a6-7890-bcde-f01234567890';
    return _service(deviceId, serviceUuid, [
      _characteristic(
          deviceId, serviceUuid, 'b1c2d3e4-f5a6-7890-bcde-f01234567891', [
        CharacteristicProperty.read,
        CharacteristicProperty.write,
      ]),
      _characteristic(
          deviceId, serviceUuid, 'b1c2d3e4-f5a6-7890-bcde-f01234567892', [
        CharacteristicProperty.read,
        CharacteristicProperty.write,
        CharacteristicProperty.notify,
      ]),
    ]);
  }

  static BleService _service(
    String deviceId,
    String serviceUuid,
    List<BleCharacteristic> characteristics,
  ) {
    final normalizedService = BleUuidParser.string(serviceUuid);
    return BleService(normalizedService, characteristics);
  }

  static BleCharacteristic _characteristic(
    String deviceId,
    String serviceUuid,
    String characteristicUuid,
    List<CharacteristicProperty> properties, {
    List<BleDescriptor> descriptors = const [],
  }) {
    final normalizedService = BleUuidParser.string(serviceUuid);
    final normalizedCharacteristic = BleUuidParser.string(characteristicUuid);
    return BleCharacteristic.withMetaData(
      deviceId: deviceId,
      serviceId: normalizedService,
      uuid: normalizedCharacteristic,
      properties: properties,
      descriptors: descriptors,
    );
  }
}
