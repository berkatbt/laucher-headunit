import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum ObdBluetoothState {
  unavailable,
  bluetoothOff,
  disconnected,
  connecting,
  connected,
  error,
}

class ObdBluetoothDevice {
  const ObdBluetoothDevice({required this.name, required this.address});

  final String name;
  final String address;
}

class ObdBluetoothController extends ChangeNotifier {
  static const _methods = MethodChannel('retrohu/obd_bluetooth');
  static const _events = EventChannel('retrohu/obd_telemetry');

  StreamSubscription<dynamic>? _eventSubscription;
  List<ObdBluetoothDevice> devices = const [];
  ObdBluetoothState state = ObdBluetoothState.disconnected;
  String? message;
  String? connectedAddress;
  double? rpm;
  double? speedKmh;
  bool supported = true;

  Future<void> initialize() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      supported = false;
      state = ObdBluetoothState.unavailable;
      message = 'Bluetooth OBD-II is available on Android only.';
      notifyListeners();
      return;
    }

    _eventSubscription ??= _events.receiveBroadcastStream().listen(
      _handleEvent,
      onError: (Object error) {
        state = ObdBluetoothState.error;
        message = 'Bluetooth status stream failed: $error';
        notifyListeners();
      },
    );
    await refreshDevices();
    if (state == ObdBluetoothState.bluetoothOff) {
      await requestBluetoothEnable();
    }
  }

  Future<void> refreshDevices() async {
    if (!supported) return;
    try {
      final result = await _methods.invokeMapMethod<String, Object?>(
        'getPairedDevices',
      );
      if (result == null) {
        throw const FormatException('Bluetooth returned no device list.');
      }

      final available = result['available'] == true;
      final enabled = result['enabled'] == true;
      devices = _parseDevices(result['devices']);
      if (!available) {
        state = ObdBluetoothState.unavailable;
        message = 'This device does not have a Bluetooth adapter.';
      } else if (!enabled) {
        state = ObdBluetoothState.bluetoothOff;
        message = 'Turn on Bluetooth, then refresh paired devices.';
      } else if (state != ObdBluetoothState.connected &&
          state != ObdBluetoothState.connecting) {
        state = ObdBluetoothState.disconnected;
        message = devices.isEmpty
            ? 'Pair an OBD-II adapter in Android Bluetooth settings.'
            : 'Select a paired OBD-II adapter to connect.';
      }
      notifyListeners();
    } on PlatformException catch (error) {
      state = ObdBluetoothState.error;
      message = error.message ?? 'Unable to read paired Bluetooth devices.';
      notifyListeners();
    } on MissingPluginException {
      supported = false;
      state = ObdBluetoothState.unavailable;
      message = 'Bluetooth OBD-II is available on Android only.';
      notifyListeners();
    } on FormatException catch (error) {
      state = ObdBluetoothState.error;
      message = error.message;
      notifyListeners();
    }
  }

  Future<void> openBluetoothSettings() async {
    if (!supported) return;
    try {
      await _methods.invokeMethod<void>('openBluetoothSettings');
    } on PlatformException catch (error) {
      state = ObdBluetoothState.error;
      message = error.message ?? 'Unable to open Android Bluetooth settings.';
      notifyListeners();
    } on MissingPluginException {
      supported = false;
      state = ObdBluetoothState.unavailable;
      message = 'Bluetooth OBD-II is available on Android only.';
      notifyListeners();
    }
  }

  Future<void> requestBluetoothEnable() async {
    if (!supported) return;
    try {
      await _methods.invokeMethod<void>('requestBluetoothEnable');
    } on PlatformException catch (error) {
      state = ObdBluetoothState.error;
      message = error.message ?? 'Unable to request Bluetooth activation.';
      notifyListeners();
    } on MissingPluginException {
      supported = false;
      state = ObdBluetoothState.unavailable;
      message = 'Bluetooth OBD-II is available on Android only.';
      notifyListeners();
    }
  }

  Future<void> connect(ObdBluetoothDevice device) async {
    if (!supported) return;
    state = ObdBluetoothState.connecting;
    connectedAddress = device.address;
    rpm = null;
    speedKmh = null;
    message = 'Connecting to ${device.name}…';
    notifyListeners();
    try {
      await _methods.invokeMethod<void>(
        'connect',
        <String, Object>{'address': device.address},
      );
    } on PlatformException catch (error) {
      state = ObdBluetoothState.error;
      connectedAddress = null;
      message = error.message ?? 'Could not connect to ${device.name}.';
      notifyListeners();
    } on MissingPluginException {
      supported = false;
      state = ObdBluetoothState.unavailable;
      connectedAddress = null;
      message = 'Bluetooth OBD-II is available on Android only.';
      notifyListeners();
    }
  }

  Future<void> disconnect() async {
    if (!supported) return;
    try {
      await _methods.invokeMethod<void>('disconnect');
    } on PlatformException catch (error) {
      state = ObdBluetoothState.error;
      message = error.message ?? 'Unable to disconnect Bluetooth.';
      notifyListeners();
    } on MissingPluginException {
      supported = false;
      state = ObdBluetoothState.unavailable;
      message = 'Bluetooth OBD-II is available on Android only.';
      notifyListeners();
    }
  }

  void _handleEvent(dynamic event) {
    if (event is! Map) return;
    final values = Map<Object?, Object?>.from(event);
    final eventState = values['state'];
    if (eventState is String) {
      state = switch (eventState) {
        'connecting' => ObdBluetoothState.connecting,
        'connected' => ObdBluetoothState.connected,
        'disconnected' => ObdBluetoothState.disconnected,
        'error' => ObdBluetoothState.error,
        _ => state,
      };
    }
    final eventMessage = values['message'];
    if (eventMessage is String) message = eventMessage;
    if (values.containsKey('rpm')) rpm = (values['rpm'] as num?)?.toDouble();
    if (values.containsKey('speedKmh')) {
      speedKmh = (values['speedKmh'] as num?)?.toDouble();
    }
    if (state == ObdBluetoothState.disconnected ||
        state == ObdBluetoothState.error) {
      connectedAddress = null;
    }
    notifyListeners();
  }

  List<ObdBluetoothDevice> _parseDevices(Object? value) {
    if (value is! List) return const [];
    return value.whereType<Map>().map((device) {
      final name = device['name'];
      final address = device['address'];
      if (name is! String || address is! String) {
        throw const FormatException('Bluetooth returned an invalid device.');
      }
      return ObdBluetoothDevice(name: name, address: address);
    }).toList(growable: false);
  }

  @override
  void dispose() {
    unawaited(_eventSubscription?.cancel());
    super.dispose();
  }
}
