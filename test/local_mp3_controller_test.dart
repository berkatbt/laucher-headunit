import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:retrohu_no_map/features/media/controllers/local_mp3_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const methodChannel = MethodChannel('retrohu/local_mp3_test');
  const eventChannel = EventChannel('retrohu/local_mp3_events_test');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final originalPlatform = debugDefaultTargetPlatformOverride;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = originalPlatform;
    messenger.setMockMethodCallHandler(methodChannel, null);
  });

  test('reads local MP3 library and sends playback commands', () async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(methodChannel, (call) async {
      calls.add(call.method);
      if (call.method == 'getState') {
        return <String, Object?>{
          'status': 'ready',
          'folderName': 'Music',
          'tracks': [
            {'index': 0, 'name': 'Night Drive.mp3'},
            {'index': 1, 'name': 'Coastline.mp3'},
          ],
          'currentIndex': 0,
          'title': 'Night Drive',
          'artist': 'Retro Radio',
          'durationMs': 180000,
          'positionMs': 45000,
          'isPlaying': false,
          'artwork': Uint8List.fromList([1, 2, 3]),
        };
      }
      return null;
    });

    final controller = LocalMp3Controller(
      methodChannel: methodChannel,
      eventChannel: eventChannel,
    );
    addTearDown(controller.dispose);

    await controller.refresh();
    expect(controller.snapshot.status, LocalMp3Status.ready);
    expect(controller.snapshot.title, 'Night Drive');
    expect(controller.snapshot.artist, 'Retro Radio');
    expect(controller.snapshot.progress, 0.25);
    expect(controller.snapshot.tracks, hasLength(2));
    expect(controller.snapshot.tracks.last.name, 'Coastline.mp3');
    expect(controller.snapshot.artwork, isA<Uint8List>());

    await controller.selectTrack(1);
    await controller.perform('playPause');
    expect(calls, ['getState', 'selectTrack', 'playPause']);
  });

  test('asks for a folder when no folder access has been granted', () async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(methodChannel, (call) async {
      calls.add(call.method);
      if (call.method == 'getState') {
        return <String, Object?>{
          'status': 'folderRequired',
          'tracks': const [],
          'currentIndex': -1,
        };
      }
      return null;
    });

    final controller = LocalMp3Controller(
      methodChannel: methodChannel,
      eventChannel: eventChannel,
    );
    addTearDown(controller.dispose);

    await controller.refresh();
    expect(controller.snapshot.status, LocalMp3Status.folderRequired);

    await controller.requestFolderAccess();
    expect(calls, ['getState', 'selectFolder']);
  });

  test('requests the Android playback visualizer permission', () async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(methodChannel, (call) async {
      calls.add(call.method);
      if (call.method == 'getState') {
        return <String, Object?>{
          'status': 'ready',
          'tracks': const [],
          'currentIndex': 0,
          'visualizerPermissionGranted': true,
        };
      }
      if (call.method == 'requestVisualizerPermission') return true;
      return null;
    });

    final controller = LocalMp3Controller(
      methodChannel: methodChannel,
      eventChannel: eventChannel,
    );
    addTearDown(controller.dispose);

    await controller.requestSpectrumPermission();

    expect(calls, ['requestVisualizerPermission', 'getState']);
    expect(controller.snapshot.visualizerPermissionGranted, isTrue);
  });

  test('keeps artwork when native progress updates omit it', () {
    final artwork = Uint8List.fromList([1, 2, 3]);
    final initial = LocalMp3Snapshot.fromPlatform({
      'status': 'playing',
      'tracks': const [],
      'currentIndex': 0,
      'artwork': artwork,
    });
    final progress = LocalMp3Snapshot.fromPlatform({
      'status': 'playing',
      'tracks': const [],
      'currentIndex': 0,
      'positionMs': 1000,
    }, previous: initial);

    expect(progress.artwork, same(artwork));
    expect(progress.positionMs, 1000);
  });

  test('keeps spectrum samples as a list and exposes separate listenable', () {
    final controller = LocalMp3Controller(
      methodChannel: methodChannel,
      eventChannel: eventChannel,
    );
    addTearDown(controller.dispose);

    expect(controller.spectrum, isA<List<double>>());
    expect(controller.spectrumListenable.value, same(controller.spectrum));
  });
}
