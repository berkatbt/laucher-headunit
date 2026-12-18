import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum LocalMp3Status {
  loading,
  folderRequired,
  scanning,
  empty,
  ready,
  playing,
  unsupported,
  error,
}

@immutable
class LocalMp3Track {
  const LocalMp3Track({required this.index, required this.name});

  final int index;
  final String name;

  factory LocalMp3Track.fromPlatform(Object? value) {
    if (value is! Map) {
      throw const FormatException('Invalid MP3 track data.');
    }
    final map = Map<Object?, Object?>.from(value);
    final index = map['index'];
    final name = map['name'];
    if (index is! num || name is! String) {
      throw const FormatException('Invalid MP3 track data.');
    }
    return LocalMp3Track(index: index.toInt(), name: name);
  }
}

@immutable
class LocalMp3Snapshot {
  const LocalMp3Snapshot({
    required this.status,
    this.tracks = const [],
    this.folderName,
    this.currentIndex = -1,
    this.title,
    this.artist,
    this.album,
    this.artwork,
    this.durationMs = 0,
    this.positionMs = 0,
    this.isPreparing = false,
    this.isPlaying = false,
    this.isShuffleEnabled = false,
    this.isRepeatEnabled = false,
    this.errorMessage,
    this.metadataError,
    this.visualizerPermissionGranted = false,
    this.visualizerError,
  });

  const LocalMp3Snapshot.loading() : this(status: LocalMp3Status.loading);

  final LocalMp3Status status;
  final List<LocalMp3Track> tracks;
  final String? folderName;
  final int currentIndex;
  final String? title;
  final String? artist;
  final String? album;
  final Uint8List? artwork;
  final int durationMs;
  final int positionMs;
  final bool isPreparing;
  final bool isPlaying;
  final bool isShuffleEnabled;
  final bool isRepeatEnabled;
  final String? errorMessage;
  final String? metadataError;
  final bool visualizerPermissionGranted;
  final String? visualizerError;

  double get progress => durationMs <= 0
      ? 0
      : (positionMs / durationMs).clamp(0.0, 1.0).toDouble();

  factory LocalMp3Snapshot.fromPlatform(
    Map<Object?, Object?> payload, {
    LocalMp3Snapshot? previous,
  }) {
    final rawStatus = payload['status'];
    final status = switch (rawStatus) {
      'folderRequired' => LocalMp3Status.folderRequired,
      'scanning' => LocalMp3Status.scanning,
      'empty' => LocalMp3Status.empty,
      'ready' => LocalMp3Status.ready,
      'playing' => LocalMp3Status.playing,
      'error' => LocalMp3Status.error,
      _ => LocalMp3Status.error,
    };

    final rawTracks = payload['tracks'];
    final tracks = rawTracks is List
        ? rawTracks.map(LocalMp3Track.fromPlatform).toList(growable: false)
        : const <LocalMp3Track>[];

    final hasArtwork = payload.containsKey('artwork');
    final artworkValue = payload['artwork'];
    final artwork = artworkValue is Uint8List
        ? artworkValue
        : artworkValue is List<int>
        ? Uint8List.fromList(artworkValue)
        : hasArtwork
        ? null
        : previous?.artwork;

    return LocalMp3Snapshot(
      status: status,
      tracks: tracks,
      folderName: _readString(payload['folderName']),
      currentIndex: _readInt(payload['currentIndex'], fallback: -1),
      title: _readString(payload['title']),
      artist: _readString(payload['artist']),
      album: _readString(payload['album']),
      artwork: artwork,
      durationMs: _readInt(payload['durationMs']),
      positionMs: _readInt(payload['positionMs']),
      isPreparing: payload['isPreparing'] == true,
      isPlaying: payload['isPlaying'] == true,
      isShuffleEnabled: payload['shuffle'] == true,
      isRepeatEnabled: payload['repeat'] == true,
      errorMessage: _readString(payload['error']),
      metadataError: _readString(payload['metadataError']),
      visualizerPermissionGranted: payload['visualizerPermissionGranted'] == true,
      visualizerError: _readString(payload['visualizerError']),
    );
  }

  static String? _readString(Object? value) {
    if (value is String && value.trim().isNotEmpty) return value.trim();
    return null;
  }

  static int _readInt(Object? value, {int fallback = 0}) =>
      value is num ? value.toInt() : fallback;
}

class LocalMp3Controller extends ChangeNotifier {
  LocalMp3Controller({
    MethodChannel methodChannel = const MethodChannel(_methodChannelName),
    EventChannel eventChannel = const EventChannel(_eventChannelName),
    EventChannel spectrumEventChannel = const EventChannel(
      _spectrumEventChannelName,
    ),
  }) : _methodChannel = methodChannel,
       _eventChannel = eventChannel,
       _spectrumEventChannel = spectrumEventChannel;

  static const _methodChannelName = 'id.omahama.retrohu_no_map/local_mp3';
  static const _eventChannelName = 'id.omahama.retrohu_no_map/local_mp3/events';
  static const _spectrumEventChannelName =
      'id.omahama.retrohu_no_map/local_mp3/spectrum';

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;
  final EventChannel _spectrumEventChannel;

  LocalMp3Snapshot _snapshot = const LocalMp3Snapshot.loading();
  StreamSubscription<dynamic>? _eventSubscription;
  StreamSubscription<dynamic>? _spectrumEventSubscription;
  List<double> spectrum = const [];
  late final ValueNotifier<List<double>> spectrumListenable = ValueNotifier(
    spectrum,
  );
  String? spectrumError;
  bool _started = false;
  bool _disposed = false;

  LocalMp3Snapshot get snapshot => _snapshot;
  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> start() async {
    if (_started || _disposed) return;
    _started = true;
    if (!_isAndroid) {
      _setUnsupported();
      return;
    }

    await refresh();
    if (_disposed || _snapshot.status == LocalMp3Status.unsupported) return;
    _eventSubscription = _eventChannel.receiveBroadcastStream().listen(
      _handleEvent,
      onError: _handleStreamError,
    );
    _spectrumEventSubscription = _spectrumEventChannel
        .receiveBroadcastStream()
        .listen(_handleSpectrumEvent, onError: _handleSpectrumError);
  }

  Future<void> refresh() async {
    if (!_isAndroid) {
      _setUnsupported();
      return;
    }
    try {
      final payload = await _methodChannel.invokeMapMethod<Object?, Object?>(
        'getState',
      );
      if (payload == null) {
        _setError('Local music player returned no status.');
        return;
      }
      _apply(payload);
    } on MissingPluginException {
      _setUnsupported();
    } on PlatformException catch (error) {
      _setError(error.message ?? error.code);
    } on FormatException catch (error) {
      _setError(error.message);
    }
  }

  Future<void> requestFolderAccess() => _invoke('selectFolder');

  Future<void> selectTrack(int index) =>
      _invoke('selectTrack', arguments: {'index': index});

  Future<void> perform(String action) => _invoke(action);

  Future<void> requestSpectrumPermission() async {
    if (!_isAndroid) {
      _setUnsupported();
      return;
    }
    try {
      await _methodChannel.invokeMethod<bool>('requestVisualizerPermission');
      await refresh();
    } on MissingPluginException {
      _setUnsupported();
    } on PlatformException catch (error) {
      spectrumError = error.message ?? error.code;
      notifyListeners();
    }
  }

  Future<void> _invoke(String method, {Object? arguments}) async {
    if (!_isAndroid) {
      _setUnsupported();
      return;
    }
    try {
      await _methodChannel.invokeMethod<void>(method, arguments);
    } on MissingPluginException {
      _setUnsupported();
    } on PlatformException catch (error) {
      _setError(error.message ?? error.code);
    }
  }

  void _handleEvent(dynamic event) {
    if (event is Map) {
      try {
        _apply(Map<Object?, Object?>.from(event));
      } on FormatException catch (error) {
        _setError(error.message);
      }
      return;
    }
    _setError('Local music player sent an invalid status.');
  }

  void _handleStreamError(Object error) {
    if (error is MissingPluginException) {
      _setUnsupported();
    } else if (error is PlatformException) {
      _setError(error.message ?? error.code);
    } else {
      _setError(error.toString());
    }
  }

  void _handleSpectrumEvent(dynamic event) {
    if (_disposed) return;
    if (event is! List || event.any((value) => value is! num)) {
      spectrumError = 'The audio visualizer sent invalid spectrum data.';
      notifyListeners();
      return;
    }
    spectrum = event
        .cast<num>()
        .map((value) => value.toDouble().clamp(0.0, 1.0).toDouble())
        .toList(growable: false);
    spectrumListenable.value = spectrum;
    spectrumError = null;
  }

  void _handleSpectrumError(Object error) {
    if (_disposed) return;
    if (error is MissingPluginException) {
      spectrumError = 'Live audio spectrum is available on Android only.';
    } else if (error is PlatformException) {
      spectrumError = error.message ?? error.code;
    } else {
      spectrumError = error.toString();
    }
    notifyListeners();
  }

  void _apply(Map<Object?, Object?> payload) {
    if (_disposed) return;
    _snapshot = LocalMp3Snapshot.fromPlatform(payload, previous: _snapshot);
    notifyListeners();
  }

  void _setUnsupported() {
    if (_disposed) return;
    _snapshot = const LocalMp3Snapshot(status: LocalMp3Status.unsupported);
    notifyListeners();
  }

  void _setError(String message) {
    if (_disposed) return;
    _snapshot = LocalMp3Snapshot(
      status: LocalMp3Status.error,
      errorMessage: message,
    );
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _eventSubscription?.cancel();
    _spectrumEventSubscription?.cancel();
    spectrumListenable.dispose();
    super.dispose();
  }
}
