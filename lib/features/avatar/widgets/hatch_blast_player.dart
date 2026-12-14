part of 'hatch_blast_phase.dart';

final _hatchBlastLog = Logger('HatchBlastPlayer');

/// Frame-by-frame animated WebP. Skia first; dart `image` if iOS yields 1 frame.
class _HatchBlastPlayer extends StatefulWidget {
  const _HatchBlastPlayer({
    required this.size,
    required this.generation,
    required this.onDissipating,
    required this.onLoopComplete,
  });

  final double size;
  final int generation;

  /// Once per loop, when the cloud starts breaking up ([_kDissipateAt]).
  final VoidCallback onDissipating;
  final VoidCallback onLoopComplete;

  @override
  State<_HatchBlastPlayer> createState() => _HatchBlastPlayerState();
}

class _HatchBlastPlayerState extends State<_HatchBlastPlayer> {
  ui.Codec? _codec;
  ui.Image? _frame;
  final List<ui.Image> _decodedFrames = [];
  final List<Duration> _decodedDelays = [];
  Timer? _frameTimer;
  Timer? _stallTimer;
  int _playedFrames = 0;
  bool _loopNotified = false;
  bool _dissipateNotified = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadAndPlay());
  }

  @override
  void didUpdateWidget(covariant _HatchBlastPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.generation != widget.generation) {
      unawaited(_replay());
    }
  }

  @override
  void dispose() {
    _frameTimer?.cancel();
    _stallTimer?.cancel();
    _codec?.dispose();
    if (_decodedFrames.isEmpty) {
      _frame?.dispose();
    }
    for (final image in _decodedFrames) {
      image.dispose();
    }
    _decodedFrames.clear();
    super.dispose();
  }

  Future<void> _loadAndPlay() async {
    try {
      final data = await rootBundle.load(AvatarConstants.hatchBlastAsset);
      if (!mounted) {
        return;
      }
      final bytes = data.buffer.asUint8List();
      final codec = await ui.instantiateImageCodec(bytes);
      if (!mounted) {
        codec.dispose();
        return;
      }
      final skiaFrames = codec.frameCount;
      if (skiaFrames > 1) {
        _codec?.dispose();
        _codec = codec;
        _hatchBlastLog.info('Hatch blast Skia frames=$skiaFrames');
        await _playCodecFrame();
        return;
      }
      codec.dispose();
      _hatchBlastLog.info(
        'Hatch blast Skia frames=$skiaFrames — dart image fallback',
      );
      await _playDecodedWebp(bytes);
    } catch (e, st) {
      _hatchBlastLog.warning('Hatch blast load failed: $e', e, st);
      _notifyLoopComplete();
    }
  }

  Future<void> _replay() async {
    _loopNotified = false;
    _dissipateNotified = false;
    _playedFrames = 0;
    _frameTimer?.cancel();
    _stallTimer?.cancel();
    final codec = _codec;
    if (codec != null && codec.frameCount > 1) {
      await _playCodecFrame();
      return;
    }
    if (_decodedFrames.length > 1) {
      await _playDecodedIndex(0);
      return;
    }
    await _loadAndPlay();
  }

  Future<void> _playCodecFrame() async {
    final codec = _codec;
    if (!mounted || codec == null) {
      return;
    }
    try {
      final info = await codec.getNextFrame();
      if (!mounted) {
        info.image.dispose();
        return;
      }
      _showFrame(info.image);
      _playedFrames += 1;
      _maybeNotifyDissipating(codec.frameCount);
      if (_playedFrames >= codec.frameCount) {
        _notifyLoopComplete();
        return;
      }
      _armStallWatchdog();
      _frameTimer?.cancel();
      _frameTimer = Timer(_frameDelay(info.duration), () {
        unawaited(_playCodecFrame());
      });
    } catch (e, st) {
      _hatchBlastLog.warning('Hatch blast codec frame failed: $e', e, st);
      _notifyLoopComplete();
    }
  }

  Future<void> _playDecodedWebp(Uint8List bytes) async {
    final decoded = img.decodeWebP(bytes);
    if (decoded == null || decoded.numFrames <= 0) {
      _hatchBlastLog.warning('Hatch blast dart WebP decode returned no frames');
      _notifyLoopComplete();
      return;
    }
    for (final image in _decodedFrames) {
      image.dispose();
    }
    _decodedFrames.clear();
    _decodedDelays.clear();
    for (var i = 0; i < decoded.numFrames; i++) {
      final frame = decoded.getFrame(i);
      _decodedFrames.add(await _rgbaToUiImage(frame));
      final ms = frame.frameDuration <= 0 ? 42 : frame.frameDuration;
      _decodedDelays.add(Duration(milliseconds: ms));
    }
    if (!mounted) {
      return;
    }
    _hatchBlastLog.info(
      'Hatch blast dart WebP frames=${_decodedFrames.length}',
    );
    await _playDecodedIndex(0);
  }

  Future<void> _playDecodedIndex(int index) async {
    if (!mounted || _decodedFrames.isEmpty) {
      return;
    }
    _showFrame(_decodedFrames[index]);
    _playedFrames = index + 1;
    _maybeNotifyDissipating(_decodedFrames.length);
    if (_playedFrames >= _decodedFrames.length) {
      _notifyLoopComplete();
      return;
    }
    _armStallWatchdog();
    _frameTimer?.cancel();
    _frameTimer = Timer(_decodedDelays[index], () {
      unawaited(_playDecodedIndex(index + 1));
    });
  }

  void _showFrame(ui.Image image) {
    final previous = _frame;
    setState(() {
      _frame = image;
    });
    if (_decodedFrames.isEmpty &&
        previous != null &&
        !identical(previous, image)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        previous.dispose();
      });
    }
  }

  Duration _frameDelay(Duration raw) {
    if (raw < const Duration(milliseconds: 16)) {
      return const Duration(milliseconds: 42);
    }
    return raw;
  }

  Future<ui.Image> _rgbaToUiImage(img.Image frame) {
    final rgba = frame.numChannels == 4 ? frame : frame.convert(numChannels: 4);
    final pixels = Uint8List.fromList(
      rgba.getBytes(order: img.ChannelOrder.rgba),
    );
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      pixels,
      rgba.width,
      rgba.height,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    return completer.future;
  }

  void _armStallWatchdog() {
    _stallTimer?.cancel();
    _stallTimer = Timer(const Duration(seconds: 4), () {
      _hatchBlastLog.warning('Hatch blast stall watchdog fired');
      _notifyLoopComplete();
    });
  }

  void _maybeNotifyDissipating(int frameCount) {
    if (_dissipateNotified || _playedFrames < frameCount * _kDissipateAt) {
      return;
    }
    _dissipateNotified = true;
    widget.onDissipating();
  }

  void _notifyLoopComplete() {
    if (_loopNotified) {
      return;
    }
    _loopNotified = true;
    // A failed / stalled load still lets the avatar through before reveal.
    if (!_dissipateNotified) {
      _dissipateNotified = true;
      widget.onDissipating();
    }
    _frameTimer?.cancel();
    _stallTimer?.cancel();
    widget.onLoopComplete();
  }

  @override
  Widget build(BuildContext context) {
    final frame = _frame;
    if (frame == null) {
      return SizedBox(width: widget.size, height: widget.size);
    }
    return RawImage(
      image: frame,
      width: widget.size,
      height: widget.size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
    );
  }
}
