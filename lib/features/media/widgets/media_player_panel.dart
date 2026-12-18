import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/widgets/glass_panel.dart';
import '../../../theme/app_colors.dart';
import '../controllers/local_mp3_controller.dart';

class MediaPlayerPanel extends StatefulWidget {
  const MediaPlayerPanel({super.key});

  @override
  State<MediaPlayerPanel> createState() => _MediaPlayerPanelState();
}

class _MediaPlayerPanelState extends State<MediaPlayerPanel>
    with WidgetsBindingObserver {
  final _controller = LocalMp3Controller();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_controller.start());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_controller.refresh());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => GlassPanel(
        borderRadius: 20,
        padding: const EdgeInsets.all(12),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final snapshot = _controller.snapshot;
            if (constraints.maxHeight < 300) {
              return _buildCompact(snapshot);
            }
            return _buildFull(snapshot, compact: constraints.maxHeight < 400);
          },
        ),
      ),
    );
  }

  Widget _buildFull(LocalMp3Snapshot snapshot, {required bool compact}) {
    final canPickTracks = snapshot.tracks.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(
              Icons.graphic_eq_rounded,
              color: AppColors.accentCyan,
              size: 16,
            ),
            const SizedBox(width: 7),
            const Expanded(
              child: Text(
                'LOCAL MP3',
                style: TextStyle(
                  color: AppColors.secondaryText,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.3,
                ),
              ),
            ),
            Tooltip(
              message: _statusLabel(snapshot),
              child: Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: _statusColor(snapshot),
                  shape: BoxShape.circle,
                ),
              ),
            ),
            _MediaButton(
              icon: Icons.folder_open_rounded,
              tooltip: 'Choose an MP3 folder',
              onPressed: () => unawaited(_controller.requestFolderAccess()),
            ),
            _MediaButton(
              icon: Icons.queue_music_rounded,
              tooltip: 'Show MP3 playlist',
              onPressed: canPickTracks ? () => _showPlaylist(snapshot) : null,
            ),
          ],
        ),
        SizedBox(height: compact ? 4 : 8),
        SizedBox(
          height: compact ? 46 : 54,
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: SizedBox(
                  width: compact ? 42 : 50,
                  height: compact ? 42 : 50,
                  child: _Artwork(snapshot: snapshot),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _title(snapshot),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.primaryText,
                        fontSize: compact ? 14 : 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _artist(snapshot),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.secondaryText,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: compact ? 5 : 8),
        Expanded(
          child: _AudioSpectrum(
            snapshot: snapshot,
            spectrum: _controller.spectrumListenable,
            compact: compact,
            onEnable: _requestSpectrumPermission,
          ),
        ),
        SizedBox(height: compact ? 5 : 8),
        _ProgressBar(snapshot: snapshot, height: 3),
        const SizedBox(height: 5),
        _DurationLabels(snapshot: snapshot),
        SizedBox(height: compact ? 4 : 7),
        _PlaybackControls(snapshot: snapshot, action: _action, dense: false),
      ],
    );
  }

  Widget _buildCompact(LocalMp3Snapshot snapshot) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 38,
                height: 38,
                child: _Artwork(snapshot: snapshot),
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _title(snapshot),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.primaryText,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    _artist(snapshot),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.secondaryText,
                      fontSize: 8,
                    ),
                  ),
                ],
              ),
            ),
            _MediaButton(
              icon: Icons.folder_open_rounded,
              tooltip: 'Choose an MP3 folder',
              onPressed: () => unawaited(_controller.requestFolderAccess()),
              dense: true,
            ),
            _MediaButton(
              icon: Icons.queue_music_rounded,
              tooltip: 'Show MP3 playlist',
              onPressed: snapshot.tracks.isNotEmpty
                  ? () => _showPlaylist(snapshot)
                  : null,
              dense: true,
            ),
          ],
        ),
        const SizedBox(height: 5),
        Expanded(
          child: _AudioSpectrum(
            snapshot: snapshot,
            spectrum: _controller.spectrumListenable,
            compact: true,
            onEnable: _requestSpectrumPermission,
          ),
        ),
        const SizedBox(height: 4),
        _ProgressBar(snapshot: snapshot, height: 2),
        _DurationLabels(snapshot: snapshot, compact: true),
        const SizedBox(height: 3),
        _PlaybackControls(snapshot: snapshot, action: _action, dense: true),
      ],
    );
  }

  Future<void> _requestSpectrumPermission() async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.panelSurface,
        title: const Text('Enable audio spectrum?'),
        content: const Text(
          'Android requires microphone permission for its playback visualizer. '
          'RetroHU analyzes only audio from its own MP3 player; it does not '
          'record or save microphone audio.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('NOT NOW'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('CONTINUE'),
          ),
        ],
      ),
    );
    if (approved == true) {
      await _controller.requestSpectrumPermission();
    }
  }

  Future<void> _showPlaylist(LocalMp3Snapshot snapshot) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.panelSurface,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.72,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
                child: Text(
                  snapshot.folderName == null
                      ? 'MP3 PLAYLIST'
                      : 'MP3 PLAYLIST · ${snapshot.folderName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.primaryText,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                  ),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: snapshot.tracks.length,
                  itemBuilder: (context, index) {
                    final track = snapshot.tracks[index];
                    final selected = track.index == snapshot.currentIndex;
                    return ListTile(
                      dense: true,
                      leading: Icon(
                        selected && snapshot.isPlaying
                            ? Icons.graphic_eq_rounded
                            : Icons.music_note_rounded,
                        color: selected
                            ? AppColors.accentCyan
                            : AppColors.secondaryText,
                      ),
                      title: Text(
                        track.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: selected
                              ? AppColors.accentCyan
                              : AppColors.primaryText,
                          fontSize: 12,
                        ),
                      ),
                      onTap: () {
                        Navigator.of(context).pop();
                        unawaited(_controller.selectTrack(track.index));
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  VoidCallback? _action(bool enabled, String name) =>
      enabled ? () => unawaited(_controller.perform(name)) : null;

  String _statusLabel(LocalMp3Snapshot snapshot) {
    return switch (snapshot.status) {
      LocalMp3Status.loading => 'CHECKING',
      LocalMp3Status.folderRequired => 'FOLDER REQUIRED',
      LocalMp3Status.scanning => 'SCANNING',
      LocalMp3Status.empty => 'NO MP3 FILES',
      LocalMp3Status.ready => snapshot.isPreparing ? 'LOADING' : 'READY',
      LocalMp3Status.playing => 'PLAYING',
      LocalMp3Status.unsupported => 'ANDROID ONLY',
      LocalMp3Status.error => 'PLAYER ERROR',
    };
  }

  Color _statusColor(LocalMp3Snapshot snapshot) {
    return switch (snapshot.status) {
      LocalMp3Status.playing => AppColors.success,
      LocalMp3Status.ready => AppColors.accentCyan,
      LocalMp3Status.folderRequired ||
      LocalMp3Status.empty => AppColors.warning,
      LocalMp3Status.error => AppColors.danger,
      _ => AppColors.secondaryText,
    };
  }

  String _title(LocalMp3Snapshot snapshot) {
    if (snapshot.title != null) return snapshot.title!;
    return switch (snapshot.status) {
      LocalMp3Status.loading => 'Preparing local music',
      LocalMp3Status.folderRequired => 'Choose an MP3 folder',
      LocalMp3Status.scanning => 'Scanning for MP3 files',
      LocalMp3Status.empty => 'No MP3 files found',
      LocalMp3Status.ready || LocalMp3Status.playing => 'Select a track',
      LocalMp3Status.unsupported => 'Local player unavailable',
      LocalMp3Status.error => 'Unable to load MP3s',
    };
  }

  String _artist(LocalMp3Snapshot snapshot) {
    if (snapshot.artist != null) return snapshot.artist!;
    return switch (snapshot.status) {
      LocalMp3Status.loading => 'Checking authorized folder',
      LocalMp3Status.folderRequired =>
        'Grant access to a folder containing music',
      LocalMp3Status.scanning => 'Searching selected folder and subfolders',
      LocalMp3Status.empty =>
        snapshot.folderName ?? 'Choose a different folder',
      LocalMp3Status.ready || LocalMp3Status.playing =>
        snapshot.metadataError == null
            ? 'Artist unavailable'
            : 'Tags unavailable',
      LocalMp3Status.unsupported => 'Available on Android devices',
      LocalMp3Status.error =>
        snapshot.errorMessage ?? 'Local MP3 access failed',
    };
  }
}

class _Artwork extends StatelessWidget {
  const _Artwork({required this.snapshot});

  final LocalMp3Snapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final artwork = snapshot.artwork;
    if (artwork != null) {
      return Image.memory(
        artwork,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => const _ArtworkFallback(),
      );
    }
    return _ArtworkFallback(
      icon:
          snapshot.status == LocalMp3Status.folderRequired ||
              snapshot.status == LocalMp3Status.empty
          ? Icons.folder_open_rounded
          : Icons.album_rounded,
    );
  }
}

class _ArtworkFallback extends StatelessWidget {
  const _ArtworkFallback({this.icon = Icons.album_rounded});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Icon(
        icon,
        size: 42,
        color: AppColors.secondaryText.withValues(alpha: 0.75),
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.snapshot, required this.height});

  final LocalMp3Snapshot snapshot;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: LinearProgressIndicator(
        value: snapshot.durationMs > 0 ? snapshot.progress : 0,
        minHeight: height,
        backgroundColor: AppColors.secondaryText.withValues(alpha: 0.16),
        color: AppColors.accentCyan,
      ),
    );
  }
}

class _DurationLabels extends StatelessWidget {
  const _DurationLabels({required this.snapshot, this.compact = false});

  final LocalMp3Snapshot snapshot;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final available = snapshot.durationMs > 0;
    final current = available ? _formatTime(snapshot.positionMs) : '--:--';
    final total = available ? _formatTime(snapshot.durationMs) : '--:--';

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(current, style: _durationStyle),
        Expanded(
          child: Text(
            snapshot.album ?? snapshot.folderName ?? _progressStatus(snapshot),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.secondaryText,
              fontSize: compact ? 7 : 8,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Text(total, style: _durationStyle),
      ],
    );
  }

  TextStyle get _durationStyle =>
      const TextStyle(color: AppColors.secondaryText, fontSize: 9);

  String _progressStatus(LocalMp3Snapshot snapshot) {
    return switch (snapshot.status) {
      LocalMp3Status.loading => 'CHECKING LIBRARY',
      LocalMp3Status.folderRequired => 'FOLDER ACCESS REQUIRED',
      LocalMp3Status.scanning => 'SCANNING',
      LocalMp3Status.empty => 'NO TRACKS',
      LocalMp3Status.ready || LocalMp3Status.playing => 'LOCAL MP3',
      LocalMp3Status.unsupported => 'ANDROID ONLY',
      LocalMp3Status.error => 'PLAYER ERROR',
    };
  }
}

class _PlaybackControls extends StatelessWidget {
  const _PlaybackControls({
    required this.snapshot,
    required this.action,
    required this.dense,
  });

  final LocalMp3Snapshot snapshot;
  final VoidCallback? Function(bool enabled, String action) action;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final hasTracks = snapshot.tracks.isNotEmpty;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _MediaButton(
            icon: Icons.shuffle_rounded,
            tooltip: 'Toggle shuffle',
            onPressed: action(hasTracks, 'toggleShuffle'),
            active: snapshot.isShuffleEnabled,
            dense: dense,
          ),
          _MediaButton(
            icon: Icons.skip_previous_rounded,
            tooltip: 'Previous track',
            onPressed: action(hasTracks, 'previous'),
            large: true,
            dense: dense,
          ),
          _MediaButton(
            icon: snapshot.isPlaying
                ? Icons.pause_rounded
                : snapshot.isPreparing
                ? Icons.hourglass_top_rounded
                : Icons.play_arrow_rounded,
            tooltip: snapshot.isPlaying ? 'Pause' : 'Play',
            onPressed: action(hasTracks && !snapshot.isPreparing, 'playPause'),
            primary: true,
            dense: dense,
          ),
          _MediaButton(
            icon: Icons.skip_next_rounded,
            tooltip: 'Next track',
            onPressed: action(snapshot.tracks.length > 1, 'next'),
            large: true,
            dense: dense,
          ),
          _MediaButton(
            icon: Icons.repeat_rounded,
            tooltip: 'Toggle repeat',
            onPressed: action(hasTracks, 'toggleRepeat'),
            active: snapshot.isRepeatEnabled,
            dense: dense,
          ),
        ],
      ),
    );
  }
}

class _MediaButton extends StatelessWidget {
  const _MediaButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.primary = false,
    this.large = false,
    this.active = false,
    this.dense = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool primary;
  final bool large;
  final bool active;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final width = dense
        ? (primary ? 42.0 : (large ? 38.0 : 34.0))
        : (primary ? 46.0 : (large ? 40.0 : 36.0));
    final height = dense ? (primary ? 42.0 : 34.0) : (primary ? 46.0 : 38.0);
    return SizedBox(
      width: width,
      height: height,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        padding: EdgeInsets.zero,
        icon: Icon(
          icon,
          size: primary ? 25 : 19,
          color: primary || active
              ? AppColors.accentCyan
              : AppColors.secondaryText.withValues(
                  alpha: onPressed == null ? 0.45 : 0.8,
                ),
        ),
        style: IconButton.styleFrom(
          fixedSize: Size(width, height),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          backgroundColor: primary
              ? AppColors.accentCyan.withValues(alpha: 0.16)
              : Colors.transparent,
          disabledBackgroundColor: primary
              ? AppColors.accentCyan.withValues(alpha: 0.1)
              : Colors.transparent,
        ),
      ),
    );
  }
}

class _AudioSpectrum extends StatelessWidget {
  const _AudioSpectrum({
    required this.snapshot,
    required this.spectrum,
    required this.compact,
    required this.onEnable,
  });

  final LocalMp3Snapshot snapshot;
  final ValueListenable<List<double>> spectrum;
  final bool compact;
  final VoidCallback onEnable;

  @override
  Widget build(BuildContext context) {
    final permissionGranted = snapshot.visualizerPermissionGranted;
    final canEnable =
        !permissionGranted && snapshot.status != LocalMp3Status.unsupported;

    return Container(
      padding: EdgeInsets.all(compact ? 6 : 8),
      decoration: BoxDecoration(
        color: AppColors.spectrumSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.accentCyan.withValues(alpha: 0.34)),
        boxShadow: [
          BoxShadow(
            color: AppColors.accentCyan.withValues(alpha: 0.08),
            blurRadius: 10,
          ),
        ],
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            left: compact ? 5 : 8,
            right: compact ? 5 : 8,
            bottom: compact ? 5 : 7,
            child: Container(
              height: 1,
              color: AppColors.accentCyan.withValues(alpha: 0.24),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              compact ? 5 : 8,
              compact ? 3 : 5,
              compact ? 5 : 8,
              compact ? 6 : 8,
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                return ValueListenableBuilder<List<double>>(
                  valueListenable: spectrum,
                  builder: (context, levels, _) {
                    final barHeight = math.max(4.0, constraints.maxHeight);
                    final barCount = levels.isEmpty ? 16 : levels.length;
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (var index = 0; index < barCount; index++) ...[
                          if (index > 0) SizedBox(width: compact ? 2 : 3),
                          Expanded(
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 90),
                                curve: Curves.easeOut,
                                width: double.infinity,
                                height:
                                    ((levels.isEmpty ? 0.025 : levels[index]) *
                                            (barHeight - 3))
                                        .clamp(3.0, barHeight)
                                        .toDouble(),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.bottomCenter,
                                    end: Alignment.topCenter,
                                    colors: [
                                      AppColors.accentLightBlue.withValues(
                                        alpha: levels.isEmpty
                                            ? 0.3
                                            : 0.55 + levels[index] * 0.45,
                                      ),
                                      AppColors.accentCyan.withValues(
                                        alpha: levels.isEmpty
                                            ? 0.24
                                            : 0.4 + levels[index] * 0.6,
                                      ),
                                      AppColors.accentBlue.withValues(
                                        alpha: levels.isEmpty
                                            ? 0.18
                                            : 0.35 + levels[index] * 0.65,
                                      ),
                                    ],
                                    stops: const [0, 0.58, 1],
                                  ),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                );
              },
            ),
          ),
          if (canEnable)
            Positioned(
              top: 2,
              right: 2,
              child: Tooltip(
                message: 'Enable audio spectrum',
                child: IconButton(
                  onPressed: onEnable,
                  constraints: const BoxConstraints.tightFor(
                    width: 28,
                    height: 28,
                  ),
                  padding: EdgeInsets.zero,
                  icon: const Icon(
                    Icons.mic_rounded,
                    size: 13,
                    color: AppColors.secondaryText,
                  ),
                ),
              ),
            ),
          if (snapshot.visualizerError != null)
            Positioned(
              top: 2,
              left: 2,
              child: Tooltip(
                message: snapshot.visualizerError!,
                child: const Icon(
                  Icons.info_outline_rounded,
                  size: 14,
                  color: AppColors.warning,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

String _formatTime(int milliseconds) {
  final seconds = milliseconds ~/ 1000;
  final minutes = seconds ~/ 60;
  final remainingSeconds = seconds % 60;
  return '$minutes:${remainingSeconds.toString().padLeft(2, '0')}';
}
